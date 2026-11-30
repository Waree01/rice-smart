import { geohashCenter } from "./geo";

export const WINDOW_DAYS = 14;
const DAY_MS = 24 * 60 * 60 * 1000;

export interface ReportDoc {
  uid: string;
  kind: string;
  conditionId: string;
  conditionNameTh: string;
  geohash5: string;
  provinceTh?: string | null;
  reportedAt: Date;
}

export interface ClusterDoc {
  conditionId: string;
  conditionNameTh: string;
  kind: string;
  geohash5: string;
  centerLat: number;
  centerLng: number;
  provinceTh: string | null;
  cellCount: number;
  reportCount: number;
  firstReport: Date;
  lastReport: Date;
  level: "watch" | "hot";
}

/**
 * Pure cluster computation for `cell`. `reports` must already be limited to
 * one condition and to the cell + its neighbours; the 14-day window is
 * re-applied here as a safety net. Returns null when fewer than 2 distinct
 * users reported, or when `cell` is not the anchor cell of the outbreak.
 */
export function computeCluster(
  reports: ReportDoc[],
  cell: string,
  now: Date,
): ClusterDoc | null {
  const cutoff = now.getTime() - WINDOW_DAYS * DAY_MS;
  const recent = reports.filter((r) => r.reportedAt.getTime() >= cutoff);
  const reportCount = new Set(recent.map((r) => r.uid)).size;
  if (reportCount < 2) return null;

  const inCell = recent.filter((r) => r.geohash5 === cell);
  const cellCount = new Set(inCell.map((r) => r.uid)).size;

  // Anchor rule: only one cell per outbreak owns the cluster doc. The anchor
  // is the cell with the most distinct uids (ties: smallest geohash).
  if (cellCount < 1 || anchorCell(recent) !== cell) return null;

  // Metadata comes from the cell itself when possible, else any report.
  const basis = inCell.length > 0 ? inCell : recent;
  const times = recent.map((r) => r.reportedAt.getTime());
  const { lat, lng } = geohashCenter(cell);

  return {
    conditionId: basis[0].conditionId,
    conditionNameTh: basis[0].conditionNameTh,
    kind: basis[0].kind,
    geohash5: cell,
    centerLat: lat,
    centerLng: lng,
    provinceTh: mode(basis.map((r) => r.provinceTh)),
    cellCount,
    reportCount,
    firstReport: new Date(Math.min(...times)),
    lastReport: new Date(Math.max(...times)),
    level: reportCount >= 3 ? "hot" : "watch",
  };
}

function anchorCell(reports: ReportDoc[]): string | null {
  const uidsByCell = new Map<string, Set<string>>();
  for (const r of reports) {
    if (!uidsByCell.has(r.geohash5)) uidsByCell.set(r.geohash5, new Set());
    uidsByCell.get(r.geohash5)!.add(r.uid);
  }
  let best: string | null = null;
  let bestCount = 0;
  for (const [c, uids] of uidsByCell) {
    if (uids.size > bestCount || (uids.size === bestCount && best !== null && c < best)) {
      best = c;
      bestCount = uids.size;
    }
  }
  return best;
}

function mode(values: Array<string | null | undefined>): string | null {
  const counts = new Map<string, number>();
  for (const v of values) {
    if (!v) continue;
    counts.set(v, (counts.get(v) ?? 0) + 1);
  }
  let best: string | null = null;
  let bestCount = 0;
  for (const [v, c] of counts) {
    if (c > bestCount) {
      best = v;
      bestCount = c;
    }
  }
  return best;
}
