/**
 * Demo seed for RiceSmart: fake farmer accounts, a rice-blast outbreak, a
 * sub-threshold pest watch cluster and a handful of community posts, so
 * every feature can be demonstrated before real users exist.
 *
 * Usage (from functions/):
 *   npm run seed:demo              # dry run: prints what would be written
 *   npm run seed:demo -- --yes     # write to the project
 *   npm run seed:demo -- --undo    # delete everything with demo: true
 *                                  # and the demo Auth accounts
 *
 * Credentials come from Application Default Credentials (gcloud auth
 * application-default login) or GOOGLE_APPLICATION_CREDENTIALS. The project id
 * is taken from GOOGLE_CLOUD_PROJECT / GCLOUD_PROJECT, else from .firebaserc.
 *
 * Every seeded Firestore document carries `demo: true`; demo Auth accounts use
 * the uid prefix `demo-farmer-` and the `@ricesmart.demo` mail domain. The
 * shared password is written to functions/.env.demo-accounts (git-ignored).
 *
 * WARNING: this writes to the real Firebase project. See docs/DEMO_DATA.md.
 */
import * as crypto from "crypto";
import * as fs from "fs";
import * as path from "path";
import * as admin from "firebase-admin";
import ngeohash from "ngeohash";
import { computeCluster, ReportDoc } from "../clustering";
import { cellWithNeighbors, geohashCenter } from "../geo";

// ---------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------

const DAY_MS = 24 * 60 * 60 * 1000;
const HOUR_MS = 60 * 60 * 1000;
const DEMO_DOMAIN = "ricesmart.demo";
const UID_PREFIX = "demo-farmer-";
const ENV_FILE = path.resolve(__dirname, "../../.env.demo-accounts");
const ALERT_ID = "demo_alert_rice_blast";
const ALERT_RADIUS_KM = 5;

const RICE_BLAST = { id: "rice_blast", th: "โรคไหม้ข้าว", kind: "disease" };
const BPH = { id: "brown_planthopper", th: "เพลี้ยกระโดดสีน้ำตาล", kind: "pest" };

interface Farmer {
  n: number;
  displayName: string;
  provinceTh: string;
  /** Approximate paddy location (real rice-growing area). */
  lat: number;
  lon: number;
}

// 5 farmers around อ.กงไกรลาศ จ.สุโขทัย (within ~5 km), 2 in อ.ชุมแสง
// จ.นครสวรรค์, 1 in อ.ศรีประจันต์ จ.สุพรรณบุรี.
const FARMERS: Farmer[] = [
  { n: 1, displayName: "ลุงสมชาย ใจดี", provinceTh: "สุโขทัย", lat: 16.962, lon: 99.975 },
  { n: 2, displayName: "ป้าบุญมี ศรีสุข", provinceTh: "สุโขทัย", lat: 16.948, lon: 99.992 },
  { n: 3, displayName: "ประยูร แก้วมณี", provinceTh: "สุโขทัย", lat: 16.975, lon: 99.998 },
  { n: 4, displayName: "สมหญิง ทองดี", provinceTh: "สุโขทัย", lat: 16.94, lon: 99.968 },
  { n: 5, displayName: "วิเชียร นาคำ", provinceTh: "สุโขทัย", lat: 16.958, lon: 100.01 },
  { n: 6, displayName: "จำลอง พูลสวัสดิ์", provinceTh: "นครสวรรค์", lat: 15.905, lon: 100.318 },
  { n: 7, displayName: "สุนีย์ บัวทอง", provinceTh: "นครสวรรค์", lat: 15.888, lon: 100.3 },
  { n: 8, displayName: "อำนวย เรืองศรี", provinceTh: "สุพรรณบุรี", lat: 14.628, lon: 100.135 },
];

/** [farmer n, days ago, confidence] */
type ReportSpec = [number, number, number];

// Rice blast: 13 reports from 5 distinct farmers over the last 7 days.
const BLAST_REPORTS: ReportSpec[] = [
  [1, 6, 0.91], [1, 4, 0.88], [1, 1, 0.93],
  [2, 5, 0.86], [2, 3, 0.9], [2, 0, 0.95],
  [3, 5, 0.82], [3, 2, 0.89],
  [4, 4, 0.84], [4, 1, 0.92],
  [5, 3, 0.87], [5, 2, 0.8], [5, 0, 0.94],
];

// Brown planthopper: 3 reports from only 2 farmers -> "watch", not "hot".
const BPH_REPORTS: ReportSpec[] = [
  [6, 2, 0.78], [6, 0, 0.81],
  [7, 1, 0.72],
];

interface PostSpec {
  id: string;
  author: number;
  daysAgo: number;
  text: string;
  likedBy: number[];
  comments: Array<{ author: number; hoursLater: number; text: string }>;
}

const POSTS: PostSpec[] = [
  {
    id: "demo-post-01",
    author: 1,
    daysAgo: 9,
    text: "ปีนี้น้ำในคลองมาดีกว่าปีก่อน หว่านข้าวหอมมะลิ 105 ไป 12 ไร่ ต้นข้าวแตกกอสวยมากครับ ใครแถวกงไกรลาศเริ่มใส่ปุ๋ยรอบสองแล้วบ้าง",
    likedBy: [2, 3, 5],
    comments: [
      { author: 2, hoursLater: 3, text: "ของป้าใส่ไปเมื่อวานค่ะ สูตร 46-0-0 ผสม 16-20-0 อย่างละครึ่ง" },
    ],
  },
  {
    id: "demo-post-02",
    author: 2,
    daysAgo: 7,
    text: "ใบข้าวเริ่มเหลืองจากปลายใบลงมา แต่โคนต้นยังเขียวอยู่ แบบนี้ขาดปุ๋ยหรือเป็นโรคคะ นาอายุ 45 วันค่ะ",
    likedBy: [1],
    comments: [
      { author: 3, hoursLater: 2, text: "ลองสแกนในแอปดูก่อนครับ ถ้าเหลืองเฉพาะปลายใบส่วนมากขาดไนโตรเจน" },
      { author: 4, hoursLater: 6, text: "ของฉันเป็นแบบนี้เหมือนกัน ใส่ยูเรียแล้วดีขึ้นใน 4-5 วันค่ะ" },
    ],
  },
  {
    id: "demo-post-03",
    author: 6,
    daysAgo: 5,
    text: "เจอเพลี้ยกระโดดสีน้ำตาลตามโคนกอข้าว 3-4 ตัวต่อกอ แถวชุมแสง ยังไม่มากแต่กลัวระบาด ช่วงนี้ควรเฝ้าดูหรือพ่นยาเลยดีครับ",
    likedBy: [7, 1],
    comments: [
      { author: 7, hoursLater: 5, text: "ของพี่ก็เจอค่ะ แอปแนะนำให้ระบายน้ำออกและสำรวจทุก 3 วันก่อน ยังไม่ต้องพ่น" },
    ],
  },
  {
    id: "demo-post-04",
    author: 3,
    daysAgo: 3,
    text: "เตือนเพื่อนบ้านกงไกรลาศครับ ใบข้าวเป็นแผลรูปตาสีเทาตรงกลางขอบน้ำตาล แอปบอกว่าเป็นโรคไหม้ ความมั่นใจ 89% ตอนนี้ลามไปแล้วประมาณ 2 งาน หยุดใส่ยูเรียแล้ว ใครมีวิธีคุมแนะนำด้วยครับ",
    likedBy: [1, 2, 4, 5],
    comments: [
      { author: 4, hoursLater: 1, text: "ของฉันก็เป็นค่ะ อยู่ห่างกันแค่ 2 กิโล น่าจะมาจากหมอกลงหนักช่วงเช้า" },
      { author: 1, hoursLater: 4, text: "ปีก่อนลุงใช้ไตรไซคลาโซลพ่นตอนเริ่มเห็นแผล คุมได้อยู่ครับ อย่าปล่อยให้ถึงคอรวง" },
    ],
  },
  {
    id: "demo-post-05",
    author: 8,
    daysAgo: 2,
    text: "ศรีประจันต์เริ่มเก็บเกี่ยวนาปีแล้วครับ ความชื้นข้าววัดได้ 24% รถเกี่ยวคิวยาวต้องจองล่วงหน้า 3 วัน ใครแถวนี้ต้องการรถเกี่ยวทักมาได้ครับ",
    likedBy: [1, 6],
    comments: [],
  },
  {
    id: "demo-post-06",
    author: 5,
    daysAgo: 1,
    text: "หลังมีประกาศเตือนโรคไหม้ในพื้นที่ ผมเลยลองสแกนใบข้าวทุกวัน วันนี้เจอแผลเล็ก ๆ 2-3 จุด ควรใช้เชื้อราไตรโคเดอร์มาพ่นป้องกันเลยไหมครับ หรือรอดูก่อน",
    likedBy: [3, 2],
    comments: [
      { author: 3, hoursLater: 2, text: "พ่นเลยครับ ช่วงนี้อากาศชื้นโรคลามเร็ว แล้วลดการให้น้ำขังด้วย" },
    ],
  },
];

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

const uidOf = (n: number) => `${UID_PREFIX}${String(n).padStart(2, "0")}`;
const emailOf = (n: number) => `demo.farmer${n}@${DEMO_DOMAIN}`;
const farmer = (n: number): Farmer => {
  const f = FARMERS.find((x) => x.n === n);
  if (!f) throw new Error(`No demo farmer #${n}`);
  return f;
};

/** `daysAgo` days before `now`, at a plausible Thai morning hour (UTC+7). */
function morningOf(now: Date, daysAgo: number, hour = 8, minute = 0): Date {
  const d = new Date(now.getTime() - daysAgo * DAY_MS);
  // 08:00 ICT = 01:00 UTC
  d.setUTCHours(hour - 7, minute, 0, 0);
  return d;
}

const utcDay = (d: Date) => Math.floor(d.getTime() / DAY_MS);

function resolveProjectId(): string | undefined {
  const fromEnv = process.env.GOOGLE_CLOUD_PROJECT ?? process.env.GCLOUD_PROJECT;
  if (fromEnv) return fromEnv;
  const rc = path.resolve(__dirname, "../../../.firebaserc");
  if (!fs.existsSync(rc)) return undefined;
  const parsed = JSON.parse(fs.readFileSync(rc, "utf8")) as {
    projects?: Record<string, string>;
  };
  return parsed.projects?.default;
}

/** Reuse the password from a previous run so the documented login still works. */
function loadOrCreatePassword(): { password: string; reused: boolean } {
  if (fs.existsSync(ENV_FILE)) {
    const m = /^DEMO_PASSWORD=(.+)$/m.exec(fs.readFileSync(ENV_FILE, "utf8"));
    if (m?.[1]) return { password: m[1].trim(), reused: true };
  }
  // 16 chars from an unambiguous alphabet; satisfies Firebase's 6+ minimum.
  const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789";
  const bytes = crypto.randomBytes(16);
  let password = "";
  for (const b of bytes) password += alphabet[b % alphabet.length];
  return { password, reused: false };
}

function writeEnvFile(password: string) {
  const lines = [
    "# Demo accounts seeded by functions/src/scripts/seed-demo.ts (git-ignored).",
    "# Never commit this file. Delete it after the demo or run --undo.",
    `DEMO_PASSWORD=${password}`,
    ...FARMERS.map((f) => `# ${emailOf(f.n)}  ${f.displayName}  (${f.provinceTh})`),
    "",
  ];
  fs.writeFileSync(ENV_FILE, lines.join("\n"), { mode: 0o600 });
}

// Haversine + geohash4 coverage, mirroring lib/core/utils/geo.dart so the
// seeded alert targets the same FCM topics the app's broadcast would.
const EARTH_KM = 6371.0088;
const rad = (deg: number) => (deg * Math.PI) / 180;
function haversineKm(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const dLat = rad(lat2 - lat1);
  const dLon = rad(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) ** 2 + Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(dLon / 2) ** 2;
  return 2 * EARTH_KM * Math.asin(Math.min(1, Math.sqrt(a)));
}
const clamp = (v: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, v));
function coverageGeohash4(lat: number, lon: number, radiusKm: number): string[] {
  const cell = ngeohash.encode(lat, lon, 4);
  const out = [cell];
  for (const n of ngeohash.neighbors(cell)) {
    const [minLat, minLon, maxLat, maxLon] = ngeohash.decode_bbox(n);
    const nearest = haversineKm(lat, lon, clamp(lat, minLat, maxLat), clamp(lon, minLon, maxLon));
    if (nearest <= radiusKm) out.push(n);
  }
  return out;
}

// ---------------------------------------------------------------------------
// Plan (pure): everything the seed will write, computed before any I/O
// ---------------------------------------------------------------------------

interface Plan {
  users: Array<{ uid: string; email: string; data: Record<string, unknown> }>;
  reports: Array<{ id: string; data: Record<string, unknown>; doc: ReportDoc }>;
  clusters: Array<{ id: string; data: Record<string, unknown> }>;
  alert: { id: string; data: Record<string, unknown> } | null;
  posts: Array<{ id: string; data: Record<string, unknown> }>;
}

function buildPlan(now: Date, adminUid: string): Plan {
  const ts = (d: Date) => admin.firestore.Timestamp.fromDate(d);

  const users = FARMERS.map((f) => {
    const geohash5 = ngeohash.encode(f.lat, f.lon, 5);
    return {
      uid: uidOf(f.n),
      email: emailOf(f.n),
      data: {
        displayName: f.displayName,
        email: emailOf(f.n),
        role: "farmer",
        provinceTh: f.provinceTh,
        geohash5,
        geohash4: geohash5.slice(0, 4),
        createdAt: ts(morningOf(now, 30 + f.n, 10)),
        updatedAt: ts(morningOf(now, 30 + f.n, 10)),
        demo: true,
      },
    };
  });

  const reports: Plan["reports"] = [];
  const addReports = (specs: ReportSpec[], cond: typeof RICE_BLAST) => {
    for (const [n, daysAgo, confidence] of specs) {
      const f = farmer(n);
      const uid = uidOf(n);
      // Vary the hour a little so the timeline looks organic.
      const reportedAt = morningOf(now, daysAgo, 7 + (n % 4), (n * 13) % 60);
      const geohash5 = ngeohash.encode(f.lat, f.lon, 5);
      const doc: ReportDoc = {
        uid,
        kind: cond.kind,
        conditionId: cond.id,
        conditionNameTh: cond.th,
        geohash5,
        provinceTh: f.provinceTh,
        reportedAt,
      };
      reports.push({
        id: `${uid}_${cond.id}_${utcDay(reportedAt)}`,
        doc,
        data: {
          uid,
          kind: cond.kind,
          conditionId: cond.id,
          conditionNameTh: cond.th,
          confidence,
          geohash5,
          geohash4: geohash5.slice(0, 4),
          provinceTh: f.provinceTh,
          reportedAt: ts(reportedAt),
          demo: true,
        },
      });
    }
  };
  addReports(BLAST_REPORTS, RICE_BLAST);
  addReports(BPH_REPORTS, BPH);

  // Clusters: same pure function the Cloud Function uses, so the seeded doc
  // equals what onReportWritten computes (it then merges over it).
  const clusters: Plan["clusters"] = [];
  for (const cond of [RICE_BLAST, BPH]) {
    const docs = reports.filter((r) => r.doc.conditionId === cond.id).map((r) => r.doc);
    const cells = new Set(docs.map((d) => d.geohash5));
    for (const cell of cells) {
      const nearby = new Set(cellWithNeighbors(cell));
      const cluster = computeCluster(docs.filter((d) => nearby.has(d.geohash5)), cell, now);
      if (!cluster) continue;
      clusters.push({
        id: `${cell}_${cond.id}`,
        data: {
          ...cluster,
          firstReport: ts(cluster.firstReport),
          lastReport: ts(cluster.lastReport),
          updatedAt: ts(now),
          demo: true,
        },
      });
    }
  }

  // Alert for the hot rice-blast cluster, as if the admin had broadcast it.
  const hot = clusters.find((c) => c.data.conditionId === RICE_BLAST.id && c.data.level === "hot");
  let alert: Plan["alert"] = null;
  if (hot) {
    const cell = hot.data.geohash5 as string;
    const { lat, lng } = geohashCenter(cell);
    const broadcastAt = morningOf(now, 1, 16, 30);
    alert = {
      id: ALERT_ID,
      data: {
        conditionId: RICE_BLAST.id,
        conditionNameTh: RICE_BLAST.th,
        kind: RICE_BLAST.kind,
        areaLabel: "อ.กงไกรลาศ จ.สุโขทัย",
        provinceTh: "สุโขทัย",
        geohash5: cell,
        centerLat: lat,
        centerLng: lng,
        radiusKm: ALERT_RADIUS_KM,
        targetGeohash4: coverageGeohash4(lat, lng, ALERT_RADIUS_KM),
        pointCount: hot.data.reportCount,
        message:
          "พบโรคไหม้ข้าวระบาดในรัศมี 5 กม. รอบ อ.กงไกรลาศ โปรดสำรวจแปลงนาทุก 2-3 วัน " +
          "งดใส่ปุ๋ยไนโตรเจนชั่วคราว ระบายน้ำไม่ให้ขังนาน และพ่นสารป้องกันเชื้อราเมื่อพบแผลรูปตาบนใบ",
        broadcastAt: ts(broadcastAt),
        expiresAt: ts(new Date(broadcastAt.getTime() + 14 * DAY_MS)),
        active: true,
        createdBy: adminUid,
        demo: true,
      },
    };
  }

  const posts = POSTS.map((p) => {
    const author = farmer(p.author);
    const createdAt = morningOf(now, p.daysAgo, 9 + (p.author % 5), (p.author * 7) % 60);
    return {
      id: p.id,
      data: {
        authorId: uidOf(p.author),
        authorName: author.displayName,
        provinceTh: author.provinceTh,
        text: p.text,
        imagePath: null,
        isOfficial: false,
        createdAt: ts(createdAt),
        updatedAt: null,
        likedBy: p.likedBy.map(uidOf),
        comments: p.comments.map((c, i) => ({
          id: `${p.id}-c${i + 1}`,
          authorId: uidOf(c.author),
          authorName: farmer(c.author).displayName,
          text: c.text,
          createdAt: ts(new Date(createdAt.getTime() + c.hoursLater * HOUR_MS)),
        })),
        demo: true,
      },
    };
  });

  return { users, reports, clusters, alert, posts };
}

function printPlan(plan: Plan, projectId: string, passwordReused: boolean) {
  console.log(`Project: ${projectId}`);
  console.log("");
  console.log(`Auth accounts: ${plan.users.length} (emailVerified=true, uid prefix ${UID_PREFIX})`);
  for (const u of plan.users) {
    console.log(`  ${u.uid}  ${u.email}  ${u.data.displayName}  ${u.data.provinceTh}  ${u.data.geohash5}`);
  }
  console.log(`  password: ${passwordReused ? "reused from" : "new, written to"} ${path.relative(process.cwd(), ENV_FILE)}`);
  console.log("");
  console.log(`users/      ${plan.users.length} docs`);
  console.log(`reports/    ${plan.reports.length} docs`);
  for (const cond of [RICE_BLAST, BPH]) {
    const rs = plan.reports.filter((r) => r.doc.conditionId === cond.id);
    const uids = new Set(rs.map((r) => r.doc.uid)).size;
    const days = rs.map((r) => utcDay(r.doc.reportedAt));
    console.log(
      `  ${cond.id}: ${rs.length} reports, ${uids} farmers, ` +
        `${Math.max(...days) - Math.min(...days) + 1} day span, ` +
        `cells ${[...new Set(rs.map((r) => r.doc.geohash5))].join(",")}`,
    );
  }
  console.log(`clusters/   ${plan.clusters.length} docs`);
  for (const c of plan.clusters) {
    console.log(
      `  ${c.id}: level=${c.data.level} reportCount=${c.data.reportCount} ` +
        `cellCount=${c.data.cellCount} province=${c.data.provinceTh}`,
    );
  }
  console.log(`alerts/     ${plan.alert ? 1 : 0} doc${plan.alert ? ` (${plan.alert.id}, topics ${(plan.alert.data.targetGeohash4 as string[]).join(",")})` : ""}`);
  console.log(`posts/      ${plan.posts.length} docs`);
  console.log("");
  console.log("Every document carries demo: true. Undo with: npm run seed:demo -- --undo");
}

// ---------------------------------------------------------------------------
// Seed
// ---------------------------------------------------------------------------

async function findAdminUid(db: admin.firestore.Firestore): Promise<string> {
  const snap = await db.collection("users").where("role", "==", "admin").limit(1).get();
  return snap.empty ? "demo-seed" : snap.docs[0].id;
}

async function upsertAuthUser(uid: string, email: string, displayName: string, password: string) {
  const props = { email, displayName, password, emailVerified: true, disabled: false };
  try {
    await admin.auth().createUser({ uid, ...props });
    return "created";
  } catch (e) {
    const code = (e as { code?: string }).code;
    if (code !== "auth/uid-already-exists" && code !== "auth/email-already-exists") throw e;
    // Re-run: a previous seed left the account; make sure it matches the plan.
    const existing = await admin.auth().getUserByEmail(email).catch(() => null);
    if (existing && existing.uid !== uid) {
      throw new Error(`${email} belongs to uid ${existing.uid}, expected ${uid}; run --undo first.`);
    }
    await admin.auth().updateUser(uid, props);
    return "updated";
  }
}

async function seed(db: admin.firestore.Firestore, plan: Plan, password: string) {
  for (const u of plan.users) {
    const what = await upsertAuthUser(u.uid, u.email, u.data.displayName as string, password);
    console.log(`auth ${what}: ${u.email}`);
  }
  writeEnvFile(password);
  console.log(`wrote ${path.relative(process.cwd(), ENV_FILE)}`);

  const batch = db.batch();
  for (const u of plan.users) batch.set(db.collection("users").doc(u.uid), u.data);
  for (const p of plan.posts) batch.set(db.collection("posts").doc(p.id), p.data);
  for (const r of plan.reports) batch.set(db.collection("reports").doc(r.id), r.data);
  // merge: keeps an alertId / updatedAt onReportWritten may already have set.
  for (const c of plan.clusters) batch.set(db.collection("clusters").doc(c.id), c.data, { merge: true });
  await batch.commit();
  console.log(
    `firestore: ${plan.users.length} users, ${plan.posts.length} posts, ` +
      `${plan.reports.length} reports, ${plan.clusters.length} clusters written`,
  );

  if (plan.alert) {
    const ref = db.collection("alerts").doc(plan.alert.id);
    await ref.set(plan.alert.data);
    const cell = plan.alert.data.geohash5 as string;
    await db
      .collection("clusters")
      .doc(`${cell}_${RICE_BLAST.id}`)
      .set({ alertId: plan.alert.id }, { merge: true });
    console.log(`firestore: alert ${plan.alert.id} written (onAlertCreated will push to its topics)`);
  }
  console.log("");
  console.log("Done. onReportWritten recomputes the clusters within a minute; the seeded");
  console.log("cluster docs already match, so the admin map works immediately.");
}

// ---------------------------------------------------------------------------
// Undo
// ---------------------------------------------------------------------------

async function deleteWhereDemo(db: admin.firestore.Firestore, collection: string): Promise<number> {
  const snap = await db.collection(collection).where("demo", "==", true).get();
  for (let i = 0; i < snap.docs.length; i += 400) {
    const batch = db.batch();
    snap.docs.slice(i, i + 400).forEach((d) => batch.delete(d.ref));
    await batch.commit();
  }
  return snap.size;
}

async function undo(db: admin.firestore.Firestore, dryRun: boolean) {
  const demoUids: string[] = [];
  let pageToken: string | undefined;
  do {
    const page = await admin.auth().listUsers(1000, pageToken);
    for (const u of page.users) {
      if (u.uid.startsWith(UID_PREFIX) || u.email?.endsWith(`@${DEMO_DOMAIN}`)) demoUids.push(u.uid);
    }
    pageToken = page.pageToken;
  } while (pageToken);

  const collections = ["alerts", "clusters", "reports", "posts", "users"];
  const counts: Record<string, number> = {};
  for (const c of collections) {
    counts[c] = (await db.collection(c).where("demo", "==", true).count().get()).data().count;
  }
  console.log(`Auth accounts to delete: ${demoUids.length}`);
  for (const c of collections) console.log(`${c}/ docs with demo == true: ${counts[c]}`);
  if (dryRun) {
    console.log("");
    console.log("Dry run. Re-run with --undo --yes to delete.");
    return;
  }

  for (const c of collections) {
    const n = await deleteWhereDemo(db, c);
    console.log(`deleted ${n} from ${c}/`);
  }
  // users/{uid} without the flag (e.g. edited by hand) still go with the account.
  const leftover = db.batch();
  demoUids.forEach((uid) => leftover.delete(db.collection("users").doc(uid)));
  await leftover.commit();

  for (let i = 0; i < demoUids.length; i += 1000) {
    const res = await admin.auth().deleteUsers(demoUids.slice(i, i + 1000));
    console.log(`deleted ${res.successCount} auth accounts${res.failureCount ? `, ${res.failureCount} failed` : ""}`);
    for (const err of res.errors) console.error(`  ${demoUids[err.index]}: ${err.error.message}`);
  }
  if (fs.existsSync(ENV_FILE)) {
    fs.unlinkSync(ENV_FILE);
    console.log(`removed ${path.relative(process.cwd(), ENV_FILE)}`);
  }
  console.log("");
  console.log("Done. onReportWritten removes any cluster the function re-creates while the");
  console.log("reports were being deleted; allow a minute before checking the console.");
}

// ---------------------------------------------------------------------------
// Main
// ---------------------------------------------------------------------------

async function main() {
  const args = process.argv.slice(2);
  const yes = args.includes("--yes");
  const isUndo = args.includes("--undo");
  const unknown = args.filter((a) => !["--yes", "--undo"].includes(a));
  if (unknown.length) {
    console.error(`Unknown argument(s): ${unknown.join(" ")}`);
    console.error("Usage: seed-demo.ts [--undo] [--yes]");
    process.exit(1);
  }

  const projectId = resolveProjectId();
  if (!projectId) {
    console.error("Cannot determine the project id. Set GOOGLE_CLOUD_PROJECT or add a default alias to .firebaserc.");
    process.exit(1);
  }
  // User ADC (gcloud login) needs a quota project for identitytoolkit.
  process.env.GOOGLE_CLOUD_QUOTA_PROJECT ??= projectId;
  admin.initializeApp({ projectId });
  const db = admin.firestore();

  if (isUndo) {
    console.log(`Project: ${projectId}`);
    await undo(db, !yes);
    return;
  }

  const now = new Date();
  const adminUid = await findAdminUid(db);
  const plan = buildPlan(now, adminUid);
  const { password, reused } = loadOrCreatePassword();
  printPlan(plan, projectId, reused);
  if (!yes) {
    console.log("");
    console.log("Dry run: nothing written. This is a REAL Firebase project; re-run with --yes to seed.");
    return;
  }
  console.log("");
  await seed(db, plan, password);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
