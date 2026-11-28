// ============================================================
// models/review_sample.dart
// ------------------------------------------------------------
// โมเดลภาพที่รอตรวจในวงจร active learning (ReviewSample) — ภาพที่โมเดลบนเครื่องไม่มั่นใจ
// แอดมินยืนยันหรือแก้ป้ายกำกับ แล้วนำไปเป็นข้อมูลฝึกรุ่นถัดไป เก็บใน Firestore review_samples
// (รูปอยู่ใน Storage) มี fromFirestore/toFirestore ใช้ในหน้าคิวตรวจสอบ
// ============================================================

import 'package:cloud_firestore/cloud_firestore.dart';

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

  /// Uid of the farmer who captured the image.
  final String uid;
  final ReportKind kind;

  /// Firebase Storage object path (`review_images/{uid}/{id}.jpg`), or null
  /// when the upload failed — the UI falls back to an icon.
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

  /// Uid of the admin who reviewed it (null until reviewed).
  final String? reviewedBy;

  const ReviewSample({
    required this.id,
    required this.kind,
    required this.aiGuessId,
    required this.aiGuessTh,
    required this.confidence,
    required this.createdAt,
    this.uid = '',
    this.imagePath,
    this.status = ReviewStatus.pending,
    this.correctedLabelId,
    this.reviewedAt,
    this.reviewedBy,
  });

  /// จริงเมื่อเป็นตัวอย่างศัตรูพืช
  bool get isPest => kind == ReportKind.pest;

  /// True when the admin's label disagreed with the model — i.e. the
  /// model would have been wrong. Useful for accuracy stats.
  ///
  /// (ภาษาไทย) จริงเมื่อแอดมินแก้ป้ายต่างจากที่โมเดลทาย ใช้คำนวณความแม่นยำของโมเดล
  bool get wasCorrection =>
      status == ReviewStatus.labeled && correctedLabelId != aiGuessId;

  /// Payload for the farmer's *create*: exact key set the rules accept,
  /// `createdAt` is the server timestamp.
  /// (ภาษาไทย) ข้อมูลสำหรับสร้างเอกสารใหม่ (สถานะ pending)
  Map<String, dynamic> toFirestore() => {
        'uid': uid,
        'kind': kind.name,
        'aiGuessId': aiGuessId,
        'aiGuessTh': aiGuessTh,
        'confidence': confidence,
        'imagePath': imagePath,
        'status': ReviewStatus.pending.name,
        'correctedLabelId': null,
        'createdAt': FieldValue.serverTimestamp(),
        'reviewedAt': null,
        'reviewedBy': null,
      };

  /// อ่านเอกสาร Firestore (ค่าเริ่มต้นสำรองเมื่อฟิลด์ขาด/ไม่รู้จัก)
  factory ReviewSample.fromFirestore(String id, Map<String, dynamic> data) =>
      ReviewSample(
        id: id,
        uid: data['uid'] as String? ?? '',
        kind: ReportKind.values.firstWhere(
          (k) => k.name == data['kind'],
          orElse: () => ReportKind.disease,
        ),
        imagePath: data['imagePath'] as String?,
        aiGuessId: data['aiGuessId'] as String? ?? '',
        aiGuessTh: data['aiGuessTh'] as String? ?? '',
        confidence: (data['confidence'] as num?)?.toDouble() ?? 0,
        status: ReviewStatus.values.firstWhere(
          (s) => s.name == data['status'],
          orElse: () => ReviewStatus.pending,
        ),
        correctedLabelId: data['correctedLabelId'] as String?,
        // A pending server timestamp is null in the local cache; use now.
        createdAt:
            (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        reviewedAt: (data['reviewedAt'] as Timestamp?)?.toDate(),
        reviewedBy: data['reviewedBy'] as String?,
      );
}
