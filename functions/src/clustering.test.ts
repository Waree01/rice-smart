import { describe, expect, it } from "vitest";
import { computeCluster, ReportDoc } from "./clustering";
import { geohashNeighbors } from "./geo";

const now = new Date("2026-06-15T00:00:00Z");
const cell = "w4rqn";
const [neighbour] = geohashNeighbors(cell);
const daysAgo = (d: number) => new Date(now.getTime() - d * 86400000);

function report(uid: string, geohash5 = cell, ageDays = 1): ReportDoc {
  return {
    uid,
    kind: "disease",
    conditionId: "blast",
    conditionNameTh: "โรคไหม้",
    geohash5,
    provinceTh: "สุพรรณบุรี",
    reportedAt: daysAgo(ageDays),
  };
}

describe("computeCluster", () => {
  it("is hot with 3 distinct uids in one cell", () => {
    const c = computeCluster([report("a"), report("b"), report("c")], cell, now);
    expect(c?.level).toBe("hot");
    expect(c?.cellCount).toBe(3);
    expect(c?.reportCount).toBe(3);
    expect(c?.provinceTh).toBe("สุพรรณบุรี");
  });

  it("returns null when one uid reports 3 times", () => {
    expect(computeCluster([report("a"), report("a"), report("a")], cell, now)).toBeNull();
  });

  it("is watch when 2 uids are split across neighbouring cells", () => {
    const reports = [report("a"), report("b", neighbour)];
    const smaller = cell < neighbour ? cell : neighbour;
    const larger = cell < neighbour ? neighbour : cell;
    const c = computeCluster(reports, smaller, now);
    expect(c?.level).toBe("watch");
    expect(c?.cellCount).toBe(1);
    expect(c?.reportCount).toBe(2);
    expect(computeCluster(reports, larger, now)).toBeNull();
  });

  it("gives only the anchor cell a cluster for 3 uids in one cell", () => {
    const reports = [report("a"), report("b"), report("c")];
    expect(computeCluster(reports, cell, now)?.reportCount).toBe(3);
    for (const n of geohashNeighbors(cell)) {
      expect(computeCluster(reports, n, now)).toBeNull();
    }
  });

  it("picks the cell with most uids as anchor", () => {
    const reports = [report("a"), report("b"), report("c", neighbour)];
    const a = computeCluster(reports, cell, now);
    expect(a?.reportCount).toBe(3);
    expect(a?.cellCount).toBe(2);
    expect(computeCluster(reports, neighbour, now)).toBeNull();
  });

  it("ignores reports older than 14 days", () => {
    const c = computeCluster([report("a"), report("b"), report("c", cell, 15)], cell, now);
    expect(c?.level).toBe("watch");
    expect(c?.reportCount).toBe(2);
  });
});
