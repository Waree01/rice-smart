// ============================================================
// core/constants/canonical_labels.dart
// ------------------------------------------------------------
// ตารางป้ายกำกับมาตรฐาน (id, ชื่อไทย, ชื่ออังกฤษ) ของโรคข้าวและศัตรูพืช
// เป็นแหล่งอ้างอิงกลางที่ตัวจำแนกบนเครื่อง ระบบติดป้ายของแอดมิน และการจัดกลุ่มการระบาด
// ใช้ร่วมกัน เพื่อให้ id ของแต่ละโรค/ศัตรูพืชตรงกันทั้งระบบ
// ============================================================

/// Canonical disease/pest classes used across the admin labeling loop
/// and the community/outbreak clustering. Keeping these in one place
/// means the on-device classifier, the active-learning labeller, and the
/// outbreak detector all agree on the same `id` for a given condition.
///
/// ป้ายกำกับหนึ่งรายการ: id ภายใน (เช่น rice_blast) พร้อมชื่อไทยและอังกฤษสำหรับแสดงผล
class CanonicalLabel {
  final String id;
  final String nameTh;
  final String nameEn;
  const CanonicalLabel(this.id, this.nameTh, this.nameEn);
}

/// คลังป้ายกำกับมาตรฐานทั้งหมด แยกเป็นกลุ่มโรคและกลุ่มศัตรูพืช
/// และมีฟังก์ชันช่วยค้นชื่อจาก id
class CanonicalLabels {
  CanonicalLabels._();

  /// Rice-leaf disease classes — order MUST match the disease classifier head
  /// (assets/models/disease_labels.txt / ml/disease_model CLASSES).
  ///
  /// Note: the label files may additionally end with an `other` class
  /// ("not a rice leaf / pest"). That class is consumed only by `OodGate`
  /// (lib/core/ml/ood_gate.dart), never by these tables.
  /// (ไฟล์ label อาจมีคลาส `other` ต่อท้าย ใช้เฉพาะใน OodGate ไม่อยู่ในตารางนี้)
  static const List<CanonicalLabel> diseases = [
    CanonicalLabel('rice_blast', 'โรคไหม้ข้าว', 'Rice Blast'),
    CanonicalLabel('brown_spot', 'ใบจุดสีน้ำตาล', 'Brown Spot'),
    CanonicalLabel(
      'bacterial_leaf_blight',
      'ขอบใบแห้ง',
      'Bacterial Leaf Blight',
    ),
    CanonicalLabel('tungro', 'โรคใบสีส้ม', 'Tungro'),
    CanonicalLabel('healthy', 'ปกติ', 'Healthy'),
  ];

  /// Pest classes — order MUST match the pest classifier head
  /// (assets/models/pest_labels.txt / ml/pest_model CLASSES). The optional
  /// trailing `other` class is likewise handled by `OodGate` only.
  static const List<CanonicalLabel> pests = [
    CanonicalLabel(
      'brown_planthopper',
      'เพลี้ยกระโดดสีน้ำตาล',
      'Brown Planthopper',
    ),
    CanonicalLabel('rice_stem_borer', 'หนอนกอข้าว', 'Yellow Stem Borer'),
    CanonicalLabel('rice_leaffolder', 'หนอนม้วนใบ', 'Rice Leaffolder'),
    CanonicalLabel(
      'rice_leafhopper',
      'เพลี้ยจักจั่นเขียว',
      'Green Rice Leafhopper',
    ),
    CanonicalLabel('rice_gall_midge', 'แมลงบั่ว', 'Rice Gall Midge'),
  ];

  /// เลือกรายการป้ายตามประเภท: ศัตรูพืช (isPest = true) หรือโรค
  static List<CanonicalLabel> forKind({required bool isPest}) =>
      isPest ? pests : diseases;

  /// ค้นชื่อภาษาไทยจาก id — ถ้าไม่พบจะคืน id เดิมกลับไป เพื่อไม่ให้ UI ว่างเปล่า
  static String nameThFor(String id) {
    for (final l in [...diseases, ...pests]) {
      if (l.id == id) return l.nameTh;
    }
    return id;
  }

  /// ค้นชื่อภาษาอังกฤษจาก id — ถ้าไม่พบจะคืน id เดิม
  static String nameEnFor(String id) {
    for (final l in [...diseases, ...pests]) {
      if (l.id == id) return l.nameEn;
    }
    return id;
  }
}
