import * as admin from "firebase-admin";
import { setGlobalOptions, logger } from "firebase-functions/v2";
import {
  onDocumentCreated,
  onDocumentUpdated,
  onDocumentWritten,
} from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { computeCluster, ReportDoc, WINDOW_DAYS } from "./clustering";
import { cellWithNeighbors } from "./geo";
import { trainingFromReview } from "./training-from-review";

setGlobalOptions({ region: "asia-southeast1" });
admin.initializeApp();
const db = admin.firestore();
const DAY_MS = 24 * 60 * 60 * 1000;

async function recomputeCell(cell: string, conditionId: string, now: Date) {
  const cutoff = admin.firestore.Timestamp.fromMillis(
    now.getTime() - WINDOW_DAYS * DAY_MS,
  );
  const snap = await db
    .collection("reports")
    .where("conditionId", "==", conditionId)
    .where("geohash5", "in", cellWithNeighbors(cell))
    .where("reportedAt", ">=", cutoff)
    .select("uid", "kind", "conditionId", "conditionNameTh", "geohash5", "provinceTh", "reportedAt")
    .get();

  const reports: ReportDoc[] = snap.docs.map((d) => {
    const x = d.data();
    return {
      uid: x.uid,
      kind: x.kind,
      conditionId: x.conditionId,
      conditionNameTh: x.conditionNameTh,
      geohash5: x.geohash5,
      provinceTh: x.provinceTh ?? null,
      reportedAt: (x.reportedAt as admin.firestore.Timestamp).toDate(),
    };
  });

  const ref = db.collection("clusters").doc(`${cell}_${conditionId}`);
  const cluster = computeCluster(reports, cell, now);
  if (!cluster) {
    await ref.delete(); // no-op when the doc does not exist
    return;
  }
  await ref.set(
    {
      ...cluster,
      firstReport: admin.firestore.Timestamp.fromDate(cluster.firstReport),
      lastReport: admin.firestore.Timestamp.fromDate(cluster.lastReport),
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    },
    { merge: true }, // keeps an existing alertId
  );
}

export const onReportWritten = onDocumentWritten("reports/{id}", async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  // Reports are create-only per rules; ignore updates that change nothing relevant.
  if (
    before &&
    after &&
    before.uid === after.uid &&
    before.geohash5 === after.geohash5 &&
    before.conditionId === after.conditionId
  ) {
    return;
  }
  const data = after ?? before;
  if (!data?.geohash5 || !data?.conditionId) return;
  const now = new Date();
  for (const cell of cellWithNeighbors(data.geohash5 as string)) {
    await recomputeCell(cell, data.conditionId as string, now);
  }
});

export const onAlertCreated = onDocumentCreated("alerts/{id}", async (event) => {
  const alert = event.data?.data();
  if (!alert) return;
  const alertId = event.params.id;
  const topics: string[] = Array.isArray(alert.targetGeohash4)
    ? alert.targetGeohash4
    : [];

  for (const cell of topics) {
    try {
      await admin.messaging().send({
        topic: `alerts_${cell}`,
        notification: {
          title: `เตือน${alert.conditionNameTh}ระบาด`,
          body: alert.message,
        },
        data: {
          type: "outbreak_alert",
          alertId,
          conditionId: String(alert.conditionId),
        },
        android: {
          priority: "high",
          notification: { channelId: "outbreak_alerts" },
        },
        apns: { payload: { aps: { sound: "default" } } },
      });
    } catch (e) {
      logger.error(`FCM send failed for topic alerts_${cell}`, e);
    }
  }

  if (alert.geohash5 && alert.conditionId) {
    const ref = db.collection("clusters").doc(`${alert.geohash5}_${alert.conditionId}`);
    const snap = await ref.get();
    if (snap.exists) await ref.update({ alertId });
  }
});

const GRPC_ALREADY_EXISTS = 6;

export const onReviewSampleLabeled = onDocumentUpdated(
  "review_samples/{id}",
  async (event) => {
    const after = event.data?.after.data();
    const training = trainingFromReview(event.data?.before.data(), after);
    if (!training || !after) return;
    const id = event.params.id;
    const now = admin.firestore.FieldValue.serverTimestamp();
    // One atomic batch; create() fails on a duplicate event (idempotent).
    const batch = db.batch();
    batch.create(db.collection("training_samples").doc(id), {
      ...training,
      createdAt: now,
      updatedAt: now,
    });
    if (typeof after.reviewedBy === "string" && after.reviewedBy) {
      batch.set(
        db.collection("users").doc(after.reviewedBy),
        { labelCount: admin.firestore.FieldValue.increment(1) },
        { merge: true },
      );
    }
    try {
      await batch.commit();
    } catch (e) {
      if ((e as { code?: number }).code === GRPC_ALREADY_EXISTS) {
        logger.info(`training_samples/${id} already exists, skipping`);
        return;
      }
      throw e;
    }
    logger.info(`review_samples/${id} labeled -> training_samples/${id}`);
  },
);

export const expireStale = onSchedule(
  { schedule: "every 24 hours", timeZone: "Asia/Bangkok" },
  async () => {
    const now = admin.firestore.Timestamp.now();
    const cutoff = admin.firestore.Timestamp.fromMillis(
      now.toMillis() - WINDOW_DAYS * DAY_MS,
    );

    const expired = await db
      .collection("alerts")
      .where("active", "==", true)
      .where("expiresAt", "<=", now)
      .get();
    await commitInBatches(expired.docs, (b, d) => b.update(d.ref, { active: false }));

    const stale = await db.collection("clusters").where("lastReport", "<", cutoff).get();
    await commitInBatches(stale.docs, (b, d) => b.delete(d.ref));

    logger.info(`expired ${expired.size} alerts, deleted ${stale.size} clusters`);
  },
);

async function commitInBatches(
  docs: admin.firestore.QueryDocumentSnapshot[],
  apply: (b: admin.firestore.WriteBatch, d: admin.firestore.QueryDocumentSnapshot) => void,
) {
  for (let i = 0; i < docs.length; i += 400) {
    const batch = db.batch();
    docs.slice(i, i + 400).forEach((d) => apply(batch, d));
    await batch.commit();
  }
}

export const setAdminRole = onCall(async (request) => {
  if (!request.auth?.token.admin) {
    throw new HttpsError("permission-denied", "Admin only.");
  }
  const { uid, admin: makeAdmin } = request.data ?? {};
  if (typeof uid !== "string" || !uid || typeof makeAdmin !== "boolean") {
    throw new HttpsError("invalid-argument", "Expected {uid: string, admin: boolean}.");
  }
  if (uid === request.auth.uid && !makeAdmin) {
    throw new HttpsError("failed-precondition", "Admins cannot demote themselves.");
  }
  const user = await admin.auth().getUser(uid);
  await admin
    .auth()
    .setCustomUserClaims(uid, { ...(user.customClaims ?? {}), admin: makeAdmin });
  if (!makeAdmin) await admin.auth().revokeRefreshTokens(uid);
  await db
    .collection("users")
    .doc(uid)
    .set({ role: makeAdmin ? "admin" : "farmer" }, { merge: true });
  return { uid, admin: makeAdmin };
});
