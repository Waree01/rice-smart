// ============================================================
// models/training_sample.dart
// ------------------------------------------------------------
// โมเดลตัวอย่างในชุดข้อมูลฝึกโมเดล (TrainingSample) คู่ (ภาพ, ป้ายกำกับ) ที่ยืนยันแล้ว
// แอดมินเพิ่ม/แก้/ลบได้ ใช้ในหน้าชุดข้อมูล และบันทึกแหล่งที่มา (TrainingSource)
// ============================================================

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

  /// Local path to the example image (optional — a row can be a
  /// placeholder before the photo is attached).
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

  /// แปลงอ็อบเจกต์เป็น JSON (Map) เพื่อบันทึกลงที่เก็บข้อมูลในเครื่อง
  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'labelId': labelId,
        'imagePath': imagePath,
        'note': note,
        'source': source.name,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  /// สร้างอ็อบเจกต์จาก JSON ที่เคยบันทึกไว้ — ใส่ค่าเริ่มต้นเมื่อฟิลด์ขาดหาย เพื่อรองรับข้อมูลรุ่นเก่า
  factory TrainingSample.fromJson(Map<String, dynamic> json) => TrainingSample(
        id: json['id'] as String,
        kind: ReportKind.values.firstWhere(
          (k) => k.name == json['kind'],
          orElse: () => ReportKind.disease,
        ),
        labelId: json['labelId'] as String,
        imagePath: json['imagePath'] as String?,
        note: json['note'] as String?,
        source: TrainingSource.values.firstWhere(
          (s) => s.name == json['source'],
          orElse: () => TrainingSource.manual,
        ),
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );
}
