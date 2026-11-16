// ============================================================
// models/review_sample.dart
// ------------------------------------------------------------
// โมเดลภาพที่รอตรวจในวงจร active learning (ReviewSample) — ภาพที่โมเดลบนเครื่องไม่มั่นใจ
// แอดมินยืนยันหรือแก้ป้ายกำกับ แล้วนำไปเป็นข้อมูลฝึกรุ่นถัดไป ใช้ในหน้าคิวตรวจสอบ
// ============================================================

import 'community_report.dart' show ReportKind;

/// One image awaiting human review in the active-learning loop.
///
/// Samples land here when the on-device classifier is *unsure* (low
/// confidence). An admin then confirms or corrects the label, and the
/// corrected pair becomes training data for the next model revision.
///
/// (ภาษาไทย) สถานะการตรวจ: รอตรวจ, ติดป้ายแล้ว, ข้าม
enum ReviewStatus { pending, labeled, skipped }

/// (ภาษาไทย) ตัวอย่างภาพหนึ่งรายการในคิวตรวจ พร้อมคำทำนายของโมเดลและป้ายที่แอดมินแก้
class ReviewSample {
  final String id;
  final ReportKind kind;

  /// Local path to the captured image (may be missing on a fresh device
  /// or for seeded demo rows — the UI falls back to an icon).
  final String? imagePath;

  /// What the model guessed, and how sure it was (0..1).
  final String aiGuessId;
  final String aiGuessTh;
  final double confidence;

  final ReviewStatus status;

  /// Canonical label id chosen by the admin (null until reviewed).
  final String? correctedLabelId;

  final DateTime createdAt;
  final DateTime? reviewedAt;

  const ReviewSample({
    required this.id,
    required this.kind,
    required this.aiGuessId,
    required this.aiGuessTh,
    required this.confidence,
    required this.createdAt,
    this.imagePath,
    this.status = ReviewStatus.pending,
    this.correctedLabelId,
    this.reviewedAt,
  });

  /// จริงเมื่อเป็นตัวอย่างศัตรูพืช
  bool get isPest => kind == ReportKind.pest;

  /// True when the admin's label disagreed with the model — i.e. the
  /// model would have been wrong. Useful for accuracy stats.
  ///
  /// (ภาษาไทย) จริงเมื่อแอดมินแก้ป้ายต่างจากที่โมเดลทาย ใช้คำนวณความแม่นยำของโมเดล
  bool get wasCorrection =>
      status == ReviewStatus.labeled && correctedLabelId != aiGuessId;

  /// สำเนาที่เปลี่ยนได้เฉพาะสถานะ ป้ายที่แก้ และเวลาตรวจ
  ReviewSample copyWith({
    ReviewStatus? status,
    String? correctedLabelId,
    DateTime? reviewedAt,
  }) {
    return ReviewSample(
      id: id,
      kind: kind,
      imagePath: imagePath,
      aiGuessId: aiGuessId,
      aiGuessTh: aiGuessTh,
      confidence: confidence,
      createdAt: createdAt,
      status: status ?? this.status,
      correctedLabelId: correctedLabelId ?? this.correctedLabelId,
      reviewedAt: reviewedAt ?? this.reviewedAt,
    );
  }

  /// แปลงอ็อบเจกต์เป็น JSON (Map) เพื่อบันทึกลงที่เก็บข้อมูลในเครื่อง
  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'imagePath': imagePath,
        'aiGuessId': aiGuessId,
        'aiGuessTh': aiGuessTh,
        'confidence': confidence,
        'status': status.name,
        'correctedLabelId': correctedLabelId,
        'createdAt': createdAt.toIso8601String(),
        'reviewedAt': reviewedAt?.toIso8601String(),
      };

  /// สร้างอ็อบเจกต์จาก JSON ที่เคยบันทึกไว้ — ใส่ค่าเริ่มต้นเมื่อฟิลด์ขาดหาย เพื่อรองรับข้อมูลรุ่นเก่า
  factory ReviewSample.fromJson(Map<String, dynamic> json) => ReviewSample(
        id: json['id'] as String,
        kind: ReportKind.values.firstWhere(
          (k) => k.name == json['kind'],
          orElse: () => ReportKind.disease,
        ),
        imagePath: json['imagePath'] as String?,
        aiGuessId: json['aiGuessId'] as String,
        aiGuessTh: json['aiGuessTh'] as String,
        confidence: (json['confidence'] as num).toDouble(),
        status: ReviewStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => ReviewStatus.pending,
        ),
        correctedLabelId: json['correctedLabelId'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
        reviewedAt: json['reviewedAt'] == null
            ? null
            : DateTime.parse(json['reviewedAt'] as String),
      );
}
