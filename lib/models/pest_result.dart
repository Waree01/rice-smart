// ============================================================
// models/pest_result.dart
// ------------------------------------------------------------
// โมเดลผลลัพธ์การระบุศัตรูพืช: PestDetection (ศัตรูพืชหนึ่งตัวที่ตรวจพบ) และ PestResult
// (ผลรวมของการวิเคราะห์หนึ่งครั้ง) ใช้ในหน้าระบุศัตรูพืช
// ============================================================

/// A single pest identified by the on-device classifier.
///
/// (ภาษาไทย) ศัตรูพืชหนึ่งรายการที่โมเดลจำแนกได้ พร้อมความมั่นใจและกรอบตำแหน่ง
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

/// Outcome class of a pest inference.
///
/// (ภาษาไทย) identified = ระบุได้, uncertain = ไม่แน่ใจ, outOfScope = ไม่ใช่แมลงศัตรูข้าว
enum PestResultStatus { identified, uncertain, outOfScope }

/// Aggregated result from one pest inference run.
///
/// (ภาษาไทย) ผลรวมของการวิเคราะห์ภาพหนึ่งครั้ง — รายการที่ตรวจพบ คำแนะนำ และเวลา
class PestResult {
  final List<PestDetection> detections;
  final String? imagePath;
  final DateTime detectedAt;

  /// Top-line recommendation (Thai) built from the primary detection.
  final String recommendation;

  /// Identified / uncertain / out of scope. (สถานะผลลัพธ์)
  final PestResultStatus status;

  const PestResult({
    required this.detections,
    required this.recommendation,
    required this.detectedAt,
    this.imagePath,
    this.status = PestResultStatus.identified,
  });

  /// True when the photo was judged not to be a rice pest.
  bool get isOutOfScope => status == PestResultStatus.outOfScope;

  /// True when the model could not commit to a pest.
  bool get isUncertain => status == PestResultStatus.uncertain;

  /// ผลลำดับแรก (ความมั่นใจสูงสุด) หรือ null ถ้าไม่พบอะไร
  PestDetection? get primary => detections.isEmpty ? null : detections.first;

  /// จริงเมื่อไม่พบศัตรูพืชเลย
  bool get isEmpty => detections.isEmpty;
}
