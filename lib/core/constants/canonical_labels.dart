/// Canonical disease/pest classes used across the admin labeling loop
/// and the community/outbreak clustering. Keeping these in one place
/// means the on-device classifier, the active-learning labeller, and the
/// outbreak detector all agree on the same `id` for a given condition.
class CanonicalLabel {
  final String id;
  final String nameTh;
  final String nameEn;
  const CanonicalLabel(this.id, this.nameTh, this.nameEn);
}

class CanonicalLabels {
  CanonicalLabels._();

  /// Rice-leaf disease classes — order MUST match the disease classifier head
  /// (assets/models/disease_labels.txt / ml/disease_model CLASSES).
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
  /// (assets/models/pest_labels.txt / ml/pest_model CLASSES).
  static const List<CanonicalLabel> pests = [
    CanonicalLabel(
      'brown_planthopper',
      'เพลี้ยกระโดดสีน้ำตาล',
      'Brown Planthopper',
    ),
    CanonicalLabel('rice_stem_borer', 'หนอนกอข้าว', 'Yellow Stem Borer'),
    CanonicalLabel('rice_leaffolder', 'หนอนม้วนใบ', 'Rice Leaffolder'),
    CanonicalLabel('rice_leafhopper', 'เพลี้ยจักจั่นเขียว', 'Green Rice Leafhopper'),
    CanonicalLabel('rice_gall_midge', 'แมลงบั่ว', 'Rice Gall Midge'),
  ];

  static List<CanonicalLabel> forKind({required bool isPest}) =>
      isPest ? pests : diseases;

  static String nameThFor(String id) {
    for (final l in [...diseases, ...pests]) {
      if (l.id == id) return l.nameTh;
    }
    return id;
  }

  static String nameEnFor(String id) {
    for (final l in [...diseases, ...pests]) {
      if (l.id == id) return l.nameEn;
    }
    return id;
  }
}
