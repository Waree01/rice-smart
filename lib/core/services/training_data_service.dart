// ============================================================
// training_data_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: บริการจัดการ "ชุดข้อมูลสำหรับฝึกโมเดล" (training dataset) ที่แอดมินดูแล
// รองรับ CRUD ของตัวอย่าง (รูปภาพ + ป้ายกำกับคลาสโรค/ศัตรูข้าว) บนตาราง SQLite ผ่าน AppDatabase
// รวมถึงสรุปจำนวนตัวอย่างต่อคลาส และย้ายข้อมูลเก่าจาก SharedPreferences เข้าตารางครั้งเดียว
// ใช้กับหน้าจอแอดมิน "จัดการชุดข้อมูลเทรน" และรับข้อมูลที่ผ่านการติดป้ายจากคิวตรวจทาน
// ============================================================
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
/// บริการข้อมูลฝึกโมเดลบน SQLite (เพิ่ม/แก้ไข/ลบ/นับตามคลาส/ใส่ข้อมูลตัวอย่าง)
class TrainingDataService {
  TrainingDataService({AppDatabase? db, Logger? logger})
      : _logger = logger ?? Logger(),
        _appDb = db ?? AppDatabase();

  final Logger _logger;

  /// ตัวจัดการฐานข้อมูล SQLite ของแอป
  final AppDatabase _appDb;
  static const _uuid = Uuid();

  /// ชื่อตารางที่เก็บตัวอย่างฝึกโมเดล
  static const _table = AppDatabase.trainingSamplesTable;

  /// คีย์ใน SharedPreferences ที่เคยเก็บข้อมูลรุ่นเก่า ใช้ตอนย้ายข้อมูล
  static const _legacyKey = 'training_dataset_v1';

  /// ขอฐานข้อมูลที่พร้อมใช้ โดยตรวจ/ย้ายข้อมูลรุ่นเก่าก่อนทุกครั้ง (ทำจริงครั้งเดียว)
  Future<Database> get _db async {
    final db = await _appDb.database;
    await _migrateLegacyIfNeeded(db);
    return db;
  }

  // ---- Read ---------------------------------------------------------------

  /// Every example, newest first.
  /// (เรียงตามเวลาแก้ไขล่าสุด)
  Future<List<TrainingSample>> all() async {
    final db = await _db;
    final rows = await db.query(_table, orderBy: 'updatedAt DESC');
    return rows.map(_fromRow).toList();
  }

  // ---- Create -------------------------------------------------------------

  /// Add a new labelled example.
  /// (สร้าง id ใหม่ด้วย UUID และตั้งเวลาสร้าง/แก้ไขเป็นปัจจุบัน)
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
  /// (อัปเดตเฉพาะฟิลด์ที่ส่งมา และเปลี่ยนเวลาแก้ไขเสมอ)
  Future<void> update(
    String id, {
    ReportKind? kind,
    String? labelId,
    String? imagePath,
    String? note,
  }) async {
    final db = await _db;
    // รวบรวมเฉพาะคอลัมน์ที่ต้องการแก้ไข (ฟิลด์ที่เป็น null จะไม่ถูกแตะ)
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
  /// (ลบแถวตาม id)
  Future<void> delete(String id) async {
    final db = await _db;
    await db.delete(_table, where: 'id = ?', whereArgs: [id]);
    _logger.i('Training sample deleted ($id)');
  }

  /// ลบตัวอย่างทั้งหมดในตาราง
  Future<void> clear() async {
    final db = await _db;
    await db.delete(_table);
  }

  // ---- Aggregate ----------------------------------------------------------

  /// How many examples exist per class id — powers the per-class balance
  /// summary so the admin can see which classes need more data.
  /// (ใช้ SQL GROUP BY นับจำนวนต่อ labelId)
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
  /// (ใช้ batch insert เพื่อเขียนหลายแถวในครั้งเดียว)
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

  /// แปลงโมเดล [TrainingSample] เป็นแถวของตาราง (enum เก็บเป็นชื่อ, เวลาเก็บเป็น ISO-8601)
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

  /// แปลงแถวจากตารางกลับเป็นโมเดล โดยมีค่าเริ่มต้นสำรองถ้าชื่อ enum ไม่รู้จัก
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

  /// ธงกันไม่ให้ตรวจการย้ายข้อมูลซ้ำในอายุของอินสแตนซ์นี้
  bool _migrationChecked = false;

  /// ย้ายข้อมูลที่เคยเก็บเป็น JSON ใน SharedPreferences เข้าตาราง SQLite แล้วลบคีย์เก่า
  /// ถ้าล้มเหลวจะข้ามไปโดยไม่ทำให้แอปล่ม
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
