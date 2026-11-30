// ============================================================
// models/diagnosis_record.dart
// ------------------------------------------------------------
// โมเดลประวัติการวินิจฉัยที่ผู้ใช้บันทึกไว้ดูย้อนหลัง (DiagnosisRecord) เก็บผลตรวจโรค/ศัตรูพืช
// ทุกครั้งไม่ว่าความมั่นใจเท่าใด พร้อมโน้ตที่แก้ไขได้ ใช้ในหน้าประวัติการวินิจฉัย
// ============================================================

import 'community_report.dart' show ReportKind;

/// One saved diagnosis result the farmer can revisit later.
///
/// Written after every successful disease/pest inference so the user has
/// a personal history of what they scanned, when, and what the model
/// found — regardless of confidence (unlike the review queue, which only
/// keeps the low-confidence samples for the admin labelling loop).
///
/// (ภาษาไทย) ผลวินิจฉัยหนึ่งครั้งที่บันทึกในประวัติของเกษตรกร
class DiagnosisRecord {
  final String id;
  final ReportKind kind;

  /// Localized Thai name, e.g. "โรคไหม้" / "เพลี้ยกระโดดสีน้ำตาล".
  final String labelTh;

  /// English common name, e.g. "Rice Blast".
  final String labelEn;

  /// Model confidence in [0.0, 1.0].
  final double confidence;

  /// Care/treatment recommendation shown to the farmer.
  final String recommendation;

  /// Local path to the captured image (may be missing on some devices —
  /// the UI falls back to an icon).
  final String? imagePath;

  /// Thai severity band for disease results, null for pests.
  final String? severityLabel;

  /// Free-text note the farmer can add or edit after the scan (e.g. plot
  /// location, action taken). Editable — this is what the Update path
  /// changes. Null/empty when the farmer hasn't written anything.
  final String? note;

  final DateTime detectedAt;

  const DiagnosisRecord({
    required this.id,
    required this.kind,
    required this.labelTh,
    required this.labelEn,
    required this.confidence,
    required this.recommendation,
    required this.detectedAt,
    this.imagePath,
    this.severityLabel,
    this.note,
  });

  /// จริงเมื่อเป็นผลการตรวจศัตรูพืช (ไม่ใช่โรค)
  bool get isPest => kind == ReportKind.pest;

  /// Returns a copy with the given fields replaced. Used by the Update
  /// path when the farmer edits a saved record.
  DiagnosisRecord copyWith({
    String? labelTh,
    String? note,
  }) =>
      DiagnosisRecord(
        id: id,
        kind: kind,
        labelTh: labelTh ?? this.labelTh,
        labelEn: labelEn,
        confidence: confidence,
        recommendation: recommendation,
        detectedAt: detectedAt,
        imagePath: imagePath,
        severityLabel: severityLabel,
        note: note ?? this.note,
      );

  /// แปลงอ็อบเจกต์เป็น JSON (Map) เพื่อบันทึกลงที่เก็บข้อมูลในเครื่อง
  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'labelTh': labelTh,
        'labelEn': labelEn,
        'confidence': confidence,
        'recommendation': recommendation,
        'imagePath': imagePath,
        'severityLabel': severityLabel,
        'note': note,
        'detectedAt': detectedAt.toIso8601String(),
      };

  /// สร้างอ็อบเจกต์จาก JSON ที่เคยบันทึกไว้ — ใส่ค่าเริ่มต้นเมื่อฟิลด์ขาดหาย เพื่อรองรับข้อมูลรุ่นเก่า
  factory DiagnosisRecord.fromJson(Map<String, dynamic> json) =>
      DiagnosisRecord(
        id: json['id'] as String,
        kind: ReportKind.values.firstWhere(
          (k) => k.name == json['kind'],
          orElse: () => ReportKind.disease,
        ),
        labelTh: json['labelTh'] as String,
        labelEn: json['labelEn'] as String,
        confidence: (json['confidence'] as num).toDouble(),
        recommendation: json['recommendation'] as String? ?? '',
        imagePath: json['imagePath'] as String?,
        severityLabel: json['severityLabel'] as String?,
        note: json['note'] as String?,
        detectedAt: DateTime.parse(json['detectedAt'] as String),
      );
}
