/// A single pest identified by the on-device classifier.
class PestDetection {
  /// Canonical class id, e.g. "brown_planthopper" (matches pest_labels.txt
  /// and the KnowledgeBase / CanonicalLabels id).
  final String id;

  /// English common name, e.g. "Brown Planthopper".
  final String nameEn;

  /// Thai label, e.g. "เพลี้ยกระโดดสีน้ำตาล".
  final String nameTh;

  /// Model confidence in [0.0, 1.0].
  final double confidence;

  /// Normalized bounding box [left, top, right, bottom] in [0.0, 1.0]
  /// image coordinates. The model is a classifier, so this is the whole frame
  /// — kept for UI/data compatibility.
  final List<double> bbox;

  const PestDetection({
    required this.id,
    required this.nameEn,
    required this.nameTh,
    required this.confidence,
    required this.bbox,
  });
}

/// Aggregated result from one pest inference run.
class PestResult {
  final List<PestDetection> detections;
  final String? imagePath;
  final DateTime detectedAt;

  /// Top-line recommendation (Thai) built from the primary detection.
  final String recommendation;

  const PestResult({
    required this.detections,
    required this.recommendation,
    required this.detectedAt,
    this.imagePath,
  });

  PestDetection? get primary => detections.isEmpty ? null : detections.first;

  bool get isEmpty => detections.isEmpty;
}
