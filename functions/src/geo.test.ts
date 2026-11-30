import { describe, expect, it } from "vitest";
import { geohashCenter, geohashNeighbors } from "./geo";

describe("geo", () => {
  it("returns 8 distinct neighbours excluding the cell", () => {
    const n = geohashNeighbors("w4rq3");
    expect(n).toHaveLength(8);
    expect(new Set(n).size).toBe(8);
    expect(n).not.toContain("w4rq3");
  });

  it("decodes a cell centre near Bangkok", () => {
    const c = geohashCenter("w4rqn"); // ~13.7N 100.5E
    expect(c.lat).toBeGreaterThan(13);
    expect(c.lat).toBeLessThan(15);
    expect(c.lng).toBeGreaterThan(100);
    expect(c.lng).toBeLessThan(101);
  });
});
