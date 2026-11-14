import 'community_report.dart' show ReportKind;

/// Where a training row came from, so the admin can tell curated data
/// apart from samples that flowed in from the app.
enum TrainingSource { manual, review, community }

/// One labelled example in the dataset used to train the disease/pest
/// classifier. Unlike [ReviewSample] (which is a review *queue* item),
/// a [TrainingSample] is a confirmed (image, label) pair the admin owns
/// and can freely add, edit, or delete — the curated dataset itself.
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

  bool get isPest => kind == ReportKind.pest;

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
