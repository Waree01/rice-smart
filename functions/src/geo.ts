import ngeohash from "ngeohash";

/** The 8 geohash cells surrounding `hash` (same precision). */
export function geohashNeighbors(hash: string): string[] {
  return ngeohash.neighbors(hash);
}

/** `hash` followed by its 8 neighbours (9 cells). */
export function cellWithNeighbors(hash: string): string[] {
  return [hash, ...geohashNeighbors(hash)];
}

export function geohashCenter(hash: string): { lat: number; lng: number } {
  const d = ngeohash.decode(hash);
  return { lat: d.latitude, lng: d.longitude };
}
