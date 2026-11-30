// ============================================================
// models/training_sample.dart
// ------------------------------------------------------------
// โมเดลตัวอย่างในชุดข้อมูลฝึกโมเดล (TrainingSample) คู่ (ภาพ, ป้ายกำกับ) ที่ยืนยันแล้ว
// แอดมินเพิ่ม/แก้/ลบได้ เก็บใน Firestore training_samples ใช้ในหน้าชุดข้อมูล และบันทึกแหล่งที่มา (TrainingSource)
// ============================================================

import 'package:cloud_firestore/cloud_firestore.dart';

import 'community_report.dart' show ReportKind;

/// Where a training row came from, so the admin can tell curated data
/// apart from samples that flowed in from the app.
///
/// (ภาษาไทย) แหล่งที่มา: เพิ่มเอง, มาจากคิวตรวจ, หรือมาจากชุมชน
enum TrainingSource { manual, review, community }

/// One labelled example in the dataset used to train the disease/pest
/// classifier. Unlike [ReviewSample] (which is a review *queue* item),
/// a [TrainingSample] is a confirmed (image, label) pair the admin owns
/// and can freely add, edit, or delete — the curated dataset itself.
///
/// (ภาษาไทย) ตัวอย่างฝึกหนึ่งรายการ (immutable) ใช้ CRUD ในหน้าชุดข้อมูลของแอดมิน
class TrainingSample {
  final String id;
  final ReportKind kind;

  /// Canonical class id (see [CanonicalLabels]).
  final String labelId;

  /// Firebase Storage object path of the example image (optional — a row
  /// can be a placeholder before the photo is attached).
  final String? imagePath;

  /// Free-text note (symptom description, collection location, etc.).
  final String? note;

  final TrainingSource source;
  final DateTime createdAt;
  final DateTime updatedAt;

  const TrainingSample({
    required this.id,
    required this.kind,
    required this.labelId,
    required this.createdAt,
    required this.updatedAt,
    this.imagePath,
    this.note,
    this.source = TrainingSource.manual,
  });

  /// จริงเมื่อเป็นตัวอย่างศัตรูพืช
  bool get isPest => kind == ReportKind.pest;

  /// สร้างสำเนาที่แก้ฟิลด์ได้ (id และ createdAt คงเดิม, updatedAt อัปเดตตามที่ส่ง)
  TrainingSample copyWith({
    ReportKind? kind,
    String? labelId,
    String? imagePath,
    String? note,
    TrainingSource? source,
    DateTime? updatedAt,
  }) {
    return TrainingSample(
      id: id,
      kind: kind ?? this.kind,
      labelId: labelId ?? this.labelId,
      imagePath: imagePath ?? this.imagePath,
      note: note ?? this.note,
      source: source ?? this.source,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// อ่านเอกสาร Firestore (ค่าเริ่มต้นสำรองเมื่อฟิลด์ขาด/ไม่รู้จัก)
  factory TrainingSample.fromFirestore(String id, Map<String, dynamic> data) {
    // A pending server timestamp is null in the local cache; use now.
    DateTime ts(Object? v) => (v as Timestamp?)?.toDate() ?? DateTime.now();
    return TrainingSample(
      id: id,
      kind: ReportKind.values.firstWhere(
        (k) => k.name == data['kind'],
        orElse: () => ReportKind.disease,
      ),
      labelId: data['labelId'] as String? ?? '',
      imagePath: data['imagePath'] as String?,
      note: data['note'] as String?,
      source: TrainingSource.values.firstWhere(
        (s) => s.name == data['source'],
        orElse: () => TrainingSource.manual,
      ),
      createdAt: ts(data['createdAt']),
      updatedAt: ts(data['updatedAt']),
    );
  }
}
