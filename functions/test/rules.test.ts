import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterAll, beforeAll, describe, it } from "vitest";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from "@firebase/rules-unit-testing";
import { doc, serverTimestamp, setDoc, updateDoc, deleteDoc } from "firebase/firestore";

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
