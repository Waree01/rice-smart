/** Subset of a review_samples doc the training decision depends on. */
export interface ReviewDoc {
  kind?: unknown;
  status?: unknown;
  correctedLabelId?: unknown;
  imagePath?: unknown;
  reviewedBy?: unknown;
}

/** Fields of the training_samples doc; the caller adds createdAt/updatedAt. */
export interface TrainingDoc {
  kind: "disease" | "pest";
  labelId: string;
  imagePath: string | null;
  note: null;
  source: "review";
}

/**
 * Returns the training sample to create when a review sample goes from
 * `pending` to `labeled`, or null for every other transition (skips,
 * edits of already-labeled docs, malformed data).
 */
export function trainingFromReview(
  before: ReviewDoc | undefined,
  after: ReviewDoc | undefined,
): TrainingDoc | null {
  if (!before || !after) return null;
  if (before.status !== "pending" || after.status !== "labeled") return null;
  if (after.kind !== "disease" && after.kind !== "pest") return null;
  const labelId = after.correctedLabelId;
  if (typeof labelId !== "string" || labelId.length === 0) return null;
  return {
    kind: after.kind,
    labelId,
    imagePath: typeof after.imagePath === "string" ? after.imagePath : null,
    note: null,
    source: "review",
  };
}
