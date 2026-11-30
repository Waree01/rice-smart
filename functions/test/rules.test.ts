import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterAll, beforeAll, describe, it } from "vitest";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from "@firebase/rules-unit-testing";
import {
  arrayRemove,
  arrayUnion,
  deleteDoc,
  doc,
  getDoc,
  serverTimestamp,
  setDoc,
  updateDoc,
} from "firebase/firestore";

let env: RulesTestEnvironment;

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: "ricesmart-rules-test",
    firestore: { rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8") },
  });
});
afterAll(() => env.cleanup());

const day = () => Math.floor(Date.now() / 86400000);
const report = (over: Record<string, unknown> = {}) => ({
  uid: "u1",
  kind: "disease",
  conditionId: "blast",
  conditionNameTh: "โรคไหม้",
  confidence: 0.8,
  geohash5: "w4rxx",
  geohash4: "w4rx",
  provinceTh: null,
  reportedAt: serverTimestamp(),
  ...over,
});

describe("reports", () => {
  const u1 = () => env.authenticatedContext("u1").firestore();
  it("accepts a valid report with today's id", async () => {
    await assertSucceeds(setDoc(doc(u1(), `reports/u1_blast_${day()}`), report()));
  });
  it("accepts yesterday's id", async () => {
    await assertSucceeds(setDoc(doc(u1(), `reports/u1_blast_${day() - 1}`), report()));
  });
  it("rejects old ids, other uid, bad fields", async () => {
    await assertFails(setDoc(doc(u1(), `reports/u1_blast_${day() - 5}`), report()));
    await assertFails(setDoc(doc(u1(), `reports/u2_blast_${day()}`), report({ uid: "u2" })));
    await assertFails(setDoc(doc(u1(), `reports/u1_blast_${day()}`), report({ confidence: 0.3 })));
    await assertFails(setDoc(doc(u1(), `reports/u1_healthy_${day()}`), report({ conditionId: "healthy" })));
    await assertFails(setDoc(doc(u1(), `reports/u1_blast_${day()}`), report({ extra: 1 })));
    await assertFails(setDoc(doc(u1(), `reports/u1_blast_${day()}`), report({ geohash4: "xxxx" })));
  });
  it("is create-only", async () => {
    await env.withSecurityRulesDisabled(async (c) => {
      await setDoc(doc(c.firestore(), "reports/u1_blast_1"), report({ reportedAt: new Date() }));
    });
    await assertFails(updateDoc(doc(u1(), "reports/u1_blast_1"), { confidence: 0.9 }));
    await assertFails(deleteDoc(doc(u1(), "reports/u1_blast_1")));
  });
});

describe("users", () => {
  it("lets owner create as farmer but not admin", async () => {
    const db = env.authenticatedContext("u9", { email: "a@b.c" }).firestore();
    await assertSucceeds(setDoc(doc(db, "users/u9"), { displayName: "A", email: "a@b.c", role: "farmer" }));
    await assertFails(setDoc(doc(db, "users/u9"), { displayName: "A", email: "a@b.c", role: "admin" }));
    await assertFails(setDoc(doc(db, "users/u9"), { displayName: "A", email: "x@y.z", role: "farmer" }));
    await assertFails(setDoc(doc(db, "users/u9"), { displayName: "A", email: "a@b.c", role: "farmer", foo: 1 }));
  });
  it("blocks owner from setting status/labelCount, lets admin set status", async () => {
    const owner = env.authenticatedContext("u8", { email: "o@b.c" }).firestore();
    const admin = env.authenticatedContext("a1", { admin: true }).firestore();
    await assertSucceeds(setDoc(doc(owner, "users/u8"), { displayName: "O", email: "o@b.c", role: "farmer" }));
    await assertFails(setDoc(doc(owner, "users/u8"), { displayName: "O", email: "o@b.c", role: "farmer", status: "active" }));
    await assertFails(updateDoc(doc(owner, "users/u8"), { status: "suspended" }));
    await assertFails(updateDoc(doc(owner, "users/u8"), { labelCount: 99 }));
    await assertFails(updateDoc(doc(owner, "users/u8"), { role: "admin" }));
    await assertSucceeds(updateDoc(doc(owner, "users/u8"), { displayName: "O2" }));
    await assertSucceeds(updateDoc(doc(admin, "users/u8"), { status: "suspended" }));
    await assertFails(updateDoc(doc(admin, "users/u8"), { status: "banned" }));
    // Owner may still edit other fields once the status field exists.
    await assertSucceeds(updateDoc(doc(owner, "users/u8"), { displayName: "O3" }));
  });
  it("keeps seeded demo users editable but blocks clients from setting demo", async () => {
    const owner = env.authenticatedContext("demo-farmer-01", { email: "d@b.c" }).firestore();
    const admin = env.authenticatedContext("a1", { admin: true }).firestore();
    await env.withSecurityRulesDisabled(async (c) => {
      await setDoc(doc(c.firestore(), "users/demo-farmer-01"), { displayName: "D", email: "d@b.c", role: "farmer", demo: true });
    });
    await assertSucceeds(updateDoc(doc(owner, "users/demo-farmer-01"), { displayName: "D2", provinceTh: "สุโขทัย" }));
    await assertSucceeds(updateDoc(doc(admin, "users/demo-farmer-01"), { status: "suspended" }));
    await assertFails(updateDoc(doc(owner, "users/demo-farmer-01"), { demo: false }));
    await assertFails(setDoc(doc(env.authenticatedContext("u7", { email: "e@b.c" }).firestore(), "users/u7"), { displayName: "E", email: "e@b.c", role: "farmer", demo: true }));
  });
});

const adminDb = () => env.authenticatedContext("a1", { admin: true }).firestore();
const farmerDb = (uid = "u1") => env.authenticatedContext(uid).firestore();

describe("review_samples", () => {
  const sample = (id: string, over: Record<string, unknown> = {}) => ({
    uid: "u1",
    kind: "disease",
    aiGuessId: "blast",
    aiGuessTh: "โรคไหม้",
    confidence: 0.6,
    imagePath: `review_images/u1/${id}.jpg`,
    status: "pending",
    correctedLabelId: null,
    createdAt: serverTimestamp(),
    reviewedAt: null,
    reviewedBy: null,
    ...over,
  });
  const seed = async (id: string) => {
    await env.withSecurityRulesDisabled(async (c) => {
      await setDoc(doc(c.firestore(), `review_samples/${id}`), sample(id, { createdAt: new Date() }));
    });
  };

  it("lets a farmer create a valid sample", async () => {
    await assertSucceeds(setDoc(doc(farmerDb(), "review_samples/r1"), sample("r1")));
    await assertSucceeds(setDoc(doc(farmerDb(), "review_samples/r2"), sample("r2", { imagePath: null })));
  });
  it("rejects wrong uid, high confidence and wrong image path", async () => {
    await assertFails(setDoc(doc(farmerDb(), "review_samples/r3"), sample("r3", { uid: "u2" })));
    await assertFails(setDoc(doc(farmerDb(), "review_samples/r4"), sample("r4", { confidence: 0.75 })));
    await assertFails(setDoc(doc(farmerDb(), "review_samples/r5"), sample("r5", { imagePath: "review_images/u2/r5.jpg" })));
  });
  it("denies farmer read and update", async () => {
    await seed("r6");
    await assertFails(getDoc(doc(farmerDb(), "review_samples/r6")));
    await assertFails(updateDoc(doc(farmerDb(), "review_samples/r6"), { status: "labeled", correctedLabelId: "blast", reviewedAt: serverTimestamp(), reviewedBy: "u1" }));
  });
  it("lets admin label and skip, but not change uid", async () => {
    await seed("r7");
    await seed("r8");
    await seed("r9");
    const label = { status: "labeled", correctedLabelId: "brown_spot", reviewedAt: serverTimestamp(), reviewedBy: "a1" };
    await assertSucceeds(getDoc(doc(adminDb(), "review_samples/r7")));
    await assertSucceeds(updateDoc(doc(adminDb(), "review_samples/r7"), label));
    await assertSucceeds(updateDoc(doc(adminDb(), "review_samples/r8"), { status: "skipped", reviewedAt: serverTimestamp(), reviewedBy: "a1" }));
    await assertFails(updateDoc(doc(adminDb(), "review_samples/r9"), { ...label, uid: "u2" }));
    await assertFails(updateDoc(doc(adminDb(), "review_samples/r9"), { ...label, reviewedBy: "someone" }));
    await assertFails(updateDoc(doc(adminDb(), "review_samples/r9"), { ...label, status: "skipped" }));
  });
  it("denies relabeling an already labeled sample", async () => {
    await seed("r10");
    const label = { status: "labeled", correctedLabelId: "brown_spot", reviewedAt: serverTimestamp(), reviewedBy: "a1" };
    await assertSucceeds(updateDoc(doc(adminDb(), "review_samples/r10"), label));
    await assertFails(updateDoc(doc(adminDb(), "review_samples/r10"), { ...label, correctedLabelId: "blast" }));
  });
});

describe("training_samples", () => {
  const training = (over: Record<string, unknown> = {}) => ({
    kind: "pest",
    labelId: "brown_planthopper",
    imagePath: null,
    note: null,
    source: "manual",
    createdAt: new Date(),
    updatedAt: serverTimestamp(),
    ...over,
  });
  it("lets admin create, update and delete", async () => {
    const a = adminDb();
    const created = new Date();
    await assertSucceeds(setDoc(doc(a, "training_samples/t1"), training({ createdAt: created })));
    await assertSucceeds(getDoc(doc(a, "training_samples/t1")));
    await assertSucceeds(setDoc(doc(a, "training_samples/t1"), training({ createdAt: created, note: "n" })));
    await assertFails(setDoc(doc(a, "training_samples/t1"), training({ createdAt: new Date(0) })));
    await assertFails(setDoc(doc(a, "training_samples/t2"), training({ source: "other" })));
    await assertSucceeds(deleteDoc(doc(a, "training_samples/t1")));
  });
  it("denies farmers everything", async () => {
    const f = farmerDb();
    await assertFails(setDoc(doc(f, "training_samples/t3"), training()));
    await assertFails(getDoc(doc(f, "training_samples/t3")));
    await assertFails(deleteDoc(doc(f, "training_samples/t3")));
  });
});

describe("posts", () => {
  const post = (id: string, over: Record<string, unknown> = {}) => ({
    authorId: "u1",
    authorName: "สมชาย",
    provinceTh: null,
    text: "สวัสดี",
    imagePath: null,
    isOfficial: false,
    createdAt: serverTimestamp(),
    updatedAt: null,
    likedBy: [],
    comments: [],
    ...over,
  });
  const comment = (over: Record<string, unknown> = {}) => ({
    id: "c1",
    authorId: "u2",
    authorName: "สมหญิง",
    text: "ดีมาก",
    createdAt: new Date("2026-01-01T00:00:00Z"),
    ...over,
  });
  const seed = async (id: string, over: Record<string, unknown> = {}) => {
    await env.withSecurityRulesDisabled(async (c) => {
      await setDoc(doc(c.firestore(), `posts/${id}`), post(id, { createdAt: new Date(), ...over }));
    });
  };

  it("lets a signed-in user create a post, but not an official one", async () => {
    await assertSucceeds(setDoc(doc(farmerDb(), "posts/p1"), post("p1")));
    await assertSucceeds(setDoc(doc(farmerDb(), "posts/p2"), post("p2", { text: "", imagePath: "post_images/u1/p2.jpg" })));
    await assertFails(setDoc(doc(farmerDb(), "posts/p3"), post("p3", { text: "" })));
    await assertFails(setDoc(doc(farmerDb(), "posts/p4"), post("p4", { authorId: "u2" })));
    await assertFails(setDoc(doc(farmerDb(), "posts/p5"), post("p5", { isOfficial: true })));
    await assertSucceeds(setDoc(doc(adminDb(), "posts/p6"), post("p6", { authorId: "a1", isOfficial: true })));
    await assertFails(setDoc(doc(farmerDb(), "posts/p7"), post("p7", { likedBy: ["u1"] })));
  });
  it("denies create by a suspended user", async () => {
    await env.withSecurityRulesDisabled(async (c) => {
      await setDoc(doc(c.firestore(), "users/s1"), { displayName: "S", role: "farmer", status: "suspended" });
    });
    await assertFails(setDoc(doc(farmerDb("s1"), "posts/ps"), post("ps", { authorId: "s1" })));
  });
  it("allows reading when signed in only", async () => {
    await seed("p8");
    await assertSucceeds(getDoc(doc(farmerDb("u2"), "posts/p8")));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), "posts/p8")));
  });
  it("handles like toggles", async () => {
    await seed("p9");
    const f = farmerDb("u2");
    await assertSucceeds(updateDoc(doc(f, "posts/p9"), { likedBy: arrayUnion("u2") }));
    await assertSucceeds(updateDoc(doc(f, "posts/p9"), { likedBy: arrayRemove("u2") }));
    await assertFails(updateDoc(doc(f, "posts/p9"), { likedBy: arrayUnion("u3") }));
    await assertFails(updateDoc(doc(f, "posts/p9"), { likedBy: ["u2", "u3"] }));
  });
  it("handles comment appends", async () => {
    await seed("p10", { comments: [comment({ id: "c0", authorId: "u3" })] });
    const f = farmerDb("u2");
    const old = comment({ id: "c0", authorId: "u3" });
    await assertFails(updateDoc(doc(f, "posts/p10"), { comments: [old, comment({ authorId: "u9" })] }));
    await assertFails(updateDoc(doc(f, "posts/p10"), { comments: [comment({ id: "x", text: "rewritten" }), comment()] }));
    await assertFails(updateDoc(doc(f, "posts/p10"), { comments: [old, comment(), comment({ id: "c2" })] }));
    await assertFails(updateDoc(doc(f, "posts/p10"), { comments: [old, comment({ text: "" })] }));
    await assertSucceeds(updateDoc(doc(f, "posts/p10"), { comments: [old, comment()] }));
  });
  it("lets only the author edit text", async () => {
    await seed("p11");
    await assertSucceeds(updateDoc(doc(farmerDb(), "posts/p11"), { text: "แก้ไข", updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(farmerDb("u2"), "posts/p11"), { text: "hack", updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(farmerDb(), "posts/p11"), { text: "x", imagePath: "post_images/u2/p11.jpg", updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(farmerDb(), "posts/p11"), { isOfficial: true }));
  });
  it("restricts deletes", async () => {
    await seed("p12");
    await seed("p13", { authorId: "a1", isOfficial: true });
    await seed("p14", { authorId: "u1", isOfficial: true });
    await assertFails(deleteDoc(doc(farmerDb("u2"), "posts/p12")));
    await assertFails(deleteDoc(doc(farmerDb("u1"), "posts/p14")));
    await assertFails(deleteDoc(doc(farmerDb("u2"), "posts/p13")));
    await assertSucceeds(deleteDoc(doc(farmerDb("u1"), "posts/p12")));
    await assertSucceeds(deleteDoc(doc(adminDb(), "posts/p13")));
  });
});

describe("alerts", () => {
  const alert = {
    radiusKm: 5, targetGeohash4: ["w4rx"], message: "m", areaLabel: "a",
    conditionNameTh: "n", conditionId: "blast", geohash5: "w4rxx",
    active: true, expiresAt: new Date(), pointCount: 3,
  };
  it("admin can create and deactivate; farmer cannot", async () => {
    const admin = env.authenticatedContext("a1", { admin: true }).firestore();
    const farmer = env.authenticatedContext("u1").firestore();
    await assertSucceeds(setDoc(doc(admin, "alerts/x1"), alert));
    await assertFails(setDoc(doc(farmer, "alerts/x2"), alert));
    await assertFails(setDoc(doc(admin, "alerts/x3"), { ...alert, targetGeohash4: [] }));
    await assertSucceeds(updateDoc(doc(admin, "alerts/x1"), { active: false }));
    await assertFails(updateDoc(doc(admin, "alerts/x1"), { message: "changed" }));
  });
});
