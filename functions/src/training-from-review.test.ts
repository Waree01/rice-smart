import { describe, expect, it } from "vitest";
import { trainingFromReview } from "./training-from-review";

const pending = { kind: "disease", status: "pending", correctedLabelId: null, imagePath: "review_images/u1/a.jpg" };
const labeled = { ...pending, status: "labeled", correctedLabelId: "blast", reviewedBy: "a1" };

describe("trainingFromReview", () => {
  it("builds a training doc on pending -> labeled", () => {
    expect(trainingFromReview(pending, labeled)).toEqual({
      kind: "disease",
      labelId: "blast",
      imagePath: "review_images/u1/a.jpg",
      note: null,
      source: "review",
    });
  });
  it("keeps a null image path", () => {
    const r = trainingFromReview({ ...pending, imagePath: null }, { ...labeled, imagePath: null });
    expect(r?.imagePath).toBeNull();
  });
  it("ignores skips", () => {
    expect(trainingFromReview(pending, { ...pending, status: "skipped" })).toBeNull();
  });
  it("ignores updates of already labeled docs", () => {
    expect(trainingFromReview(labeled, { ...labeled, correctedLabelId: "other" })).toBeNull();
  });
  it("ignores a missing label, bad kind or missing docs", () => {
    expect(trainingFromReview(pending, { ...labeled, correctedLabelId: null })).toBeNull();
    expect(trainingFromReview(pending, { ...labeled, correctedLabelId: "" })).toBeNull();
    expect(trainingFromReview(pending, { ...labeled, kind: "weather" })).toBeNull();
    expect(trainingFromReview(undefined, labeled)).toBeNull();
    expect(trainingFromReview(pending, undefined)).toBeNull();
  });
});
