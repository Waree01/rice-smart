import 'dart:convert';

import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../models/community_report.dart' show ReportKind;
import '../../models/training_sample.dart';
import 'app_database.dart';

/// Admin-owned store for the classifier's **training dataset**.
///
/// Backs the "จัดการชุดข้อมูลเทรน" admin screen: admins can add, edit,
/// and delete labelled (image, class) examples. Backed by the
/// `training_samples` SQLite table via [AppDatabase] — full CRUD against a
/// real relational table. Rows previously kept in SharedPreferences are
/// migrated in once on first run.
class TrainingDataService {
  TrainingDataService({AppDatabase? db, Logger? logger})
      : _logger = logger ?? Logger(),
        _appDb = db ?? AppDatabase();

  final Logger _logger;
  final AppDatabase _appDb;
  static const _uuid = Uuid();
  static const _table = AppDatabase.trainingSamplesTable;
  static const _legacyKey = 'training_dataset_v1';

  Future<Database> get _db async {
    final db = await _appDb.database;
    await _migrateLegacyIfNeeded(db);
    return db;
  }

  // ---- Read ---------------------------------------------------------------

  /// Every example, newest first.
  Future<List<TrainingSample>> all() async {
    final db = await _db;
    final rows = await db.query(_table, orderBy: 'updatedAt DESC');
    return rows.map(_fromRow).toList();
  }

  // ---- Create -------------------------------------------------------------

  /// Add a new labelled example.
  Future<TrainingSample> add({
    required ReportKind kind,
    required String labelId,
    String? imagePath,
    String? note,
    TrainingSource source = TrainingSource.manual,
  }) async {
    final now = DateTime.now();
    final sample = TrainingSample(
      id: _uuid.v4(),
      kind: kind,
      labelId: labelId,
      imagePath: imagePath,
      note: note,
      source: source,
      createdAt: now,
      updatedAt: now,
    );
    final db = await _db;
    await db.insert(
      _table,
      _toRow(sample),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _logger.i('Training sample added ($labelId)');
    return sample;
  }

  // ---- Update -------------------------------------------------------------

  /// Overwrite an existing example (edit label, image, or note).
  Future<void> update(
    String id, {
    ReportKind? kind,
    String? labelId,
    String? imagePath,
    String? note,
  }) async {
    final db = await _db;
    final values = <String, Object?>{
      if (kind != null) 'kind': kind.name,
      if (labelId != null) 'labelId': labelId,
      if (imagePath != null) 'imagePath': imagePath,
      if (note != null) 'note': note,
      'updatedAt': DateTime.now().toIso8601String(),
    };
    await db.update(_table, values, where: 'id = ?', whereArgs: [id]);
    _logger.i('Training sample updated ($id)');
  }

  // ---- Delete -------------------------------------------------------------

  /// Remove an example from the dataset.
  Future<void> delete(String id) async {
    final db = await _db;
    await db.delete(_table, where: 'id = ?', whereArgs: [id]);
    _logger.i('Training sample deleted ($id)');
  }

  Future<void> clear() async {
    final db = await _db;
    await db.delete(_table);
  }

  // ---- Aggregate ----------------------------------------------------------

  /// How many examples exist per class id — powers the per-class balance
  /// summary so the admin can see which classes need more data.
  Future<Map<String, int>> countsByLabel() async {
    final db = await _db;
    final rows = await db.rawQuery(
      'SELECT labelId, COUNT(*) AS n FROM $_table GROUP BY labelId',
    );
    return {
      for (final r in rows) r['labelId'] as String: (r['n'] as int),
    };
  }

  /// Seed a few demo rows on a fresh device so the screen isn't empty in
  /// a thesis demo. No-op once the dataset has anything in it.
  Future<void> seedIfEmpty(List<TrainingSample> samples) async {
    final db = await _db;
    final count = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM $_table'),
        ) ??
        0;
    if (count > 0) return;
    final batch = db.batch();
    for (final s in samples) {
      batch.insert(_table, _toRow(s));
    }
    await batch.commit(noResult: true);
    _logger.i('Seeded ${samples.length} demo training samples');
  }

  // ---- Row <-> model mapping ----------------------------------------------

  Map<String, Object?> _toRow(TrainingSample s) => {
        'id': s.id,
        'kind': s.kind.name,
        'labelId': s.labelId,
        'imagePath': s.imagePath,
        'note': s.note,
        'source': s.source.name,
        'createdAt': s.createdAt.toIso8601String(),
        'updatedAt': s.updatedAt.toIso8601String(),
      };

  TrainingSample _fromRow(Map<String, Object?> row) => TrainingSample(
        id: row['id'] as String,
        kind: ReportKind.values.firstWhere(
          (k) => k.name == row['kind'],
          orElse: () => ReportKind.disease,
        ),
        labelId: row['labelId'] as String,
        imagePath: row['imagePath'] as String?,
        note: row['note'] as String?,
        source: TrainingSource.values.firstWhere(
          (s) => s.name == row['source'],
          orElse: () => TrainingSource.manual,
        ),
        createdAt: DateTime.parse(row['createdAt'] as String),
        updatedAt: DateTime.parse(row['updatedAt'] as String),
      );

  // ---- One-time migration from the old JSON store -------------------------

  bool _migrationChecked = false;

  Future<void> _migrateLegacyIfNeeded(Database db) async {
    if (_migrationChecked) return;
    _migrationChecked = true;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_legacyKey);
    if (raw == null) return;
    try {
      final list = (json.decode(raw) as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(TrainingSample.fromJson)
          .toList();
      final batch = db.batch();
      for (final s in list) {
        batch.insert(
          _table,
          _toRow(s),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
      await prefs.remove(_legacyKey);
      _logger.i('Migrated ${list.length} training sample(s) from prefs');
    } catch (e) {
      _logger.w('Training dataset migration failed; skipping', error: e);
    }
  }
}
