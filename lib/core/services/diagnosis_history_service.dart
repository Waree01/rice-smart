// ============================================================
// diagnosis_history_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: บริการเก็บประวัติการวินิจฉัยโรค/ศัตรูข้าวของเกษตรกรบนเครื่อง เพื่อให้เปิดดูย้อนหลังและแก้ไขบันทึกได้
//   ใช้ตาราง diagnosis_history ใน SQLite ผ่าน AppDatabase รองรับ CRUD ครบ
//   ทุกครั้งที่โมเดล TFLite ตรวจเจอผลสำเร็จ หน้าสแกนจะเรียก add() เพื่อบันทึก
//   มีการย้ายประวัติเก่าจาก SharedPreferences เข้าตารางครั้งเดียว เพื่อไม่ให้ข้อมูลผู้ใช้สูญหาย
// ============================================================

import 'dart:convert';

import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../models/community_report.dart' show ReportKind;
import '../../models/diagnosis_record.dart';
import 'app_database.dart';

/// Local store for the farmer's own diagnosis history.
///
/// Backed by a real SQLite table (`diagnosis_history`) via [AppDatabase],
/// giving proper Create/Read/Update/Delete against a relational table.
/// Every successful disease/pest inference is inserted here so the user
/// can revisit — and now edit — past scans.
///
/// History originally saved to SharedPreferences (JSON) is migrated into
/// the table once on first run so nothing is lost.
///
/// คลาส service ของประวัติการวินิจฉัย (เพิ่ม อ่าน แก้ไข ลบ)
class DiagnosisHistoryService {
  DiagnosisHistoryService({AppDatabase? db, Logger? logger})
      : _logger = logger ?? Logger(),
        _appDb = db ?? AppDatabase();

  /// ตัวบันทึก log
  final Logger _logger;

  /// ตัวเปิดฐานข้อมูล SQLite ที่ใช้ร่วมกัน (ฉีดเข้ามาเพื่อให้ทดสอบได้)
  final AppDatabase _appDb;

  /// ตัวสร้าง UUID สำหรับ id ของบันทึก
  static const _uuid = Uuid();

  /// ชื่อตารางประวัติการวินิจฉัย
  static const _table = AppDatabase.diagnosisHistoryTable;

  /// Old SharedPreferences key, kept only so we can migrate + clear it.
  static const _legacyKey = 'diagnosis_history_v1';

  /// ทางเข้าฐานข้อมูลภายในคลาส: เปิดและย้ายข้อมูลเก่า (ถ้ามี) ก่อนใช้งานเสมอ
  Future<Database> get _db async {
    final db = await _appDb.database;
    await _migrateLegacyIfNeeded(db);
    return db;
  }

  // ---- Create -------------------------------------------------------------

  /// Insert a diagnosis and return the saved record.
  // สร้างบันทึกด้วย id ใหม่ แล้วเขียนลงตาราง (replace หาก id ซ้ำ)
  Future<DiagnosisRecord> add({
    required ReportKind kind,
    required String labelTh,
    required String labelEn,
    required double confidence,
    required String recommendation,
    required DateTime detectedAt,
    String? imagePath,
    String? severityLabel,
    String? note,
  }) async {
    final record = DiagnosisRecord(
      id: _uuid.v4(),
      kind: kind,
      labelTh: labelTh,
      labelEn: labelEn,
      confidence: confidence,
      recommendation: recommendation,
      imagePath: imagePath,
      severityLabel: severityLabel,
      note: note,
      detectedAt: detectedAt,
    );
    final db = await _db;
    await db.insert(
      _table,
      _toRow(record),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _logger.i('Diagnosis saved to history ($labelEn)');
    return record;
  }

  // ---- Read ---------------------------------------------------------------

  /// Every saved diagnosis, newest first.
  Future<List<DiagnosisRecord>> all() async {
    final db = await _db;
    final rows = await db.query(_table, orderBy: 'detectedAt DESC');
    return rows.map(_fromRow).toList();
  }

  /// One record by id, or null if it's gone.
  Future<DiagnosisRecord?> getById(String id) async {
    final db = await _db;
    final rows = await db.query(
      _table,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  // ---- Update -------------------------------------------------------------

  /// Edit the farmer-facing fields of a saved record (its note and/or the
  /// Thai label when correcting a misread). Returns the number of rows
  /// changed (0 if the id no longer exists).
  // รวบรวมเฉพาะฟิลด์ที่ส่งมา ถ้าไม่มีอะไรให้แก้ก็ไม่ต้องเรียกฐานข้อมูล
  Future<int> update(
    String id, {
    String? labelTh,
    String? note,
  }) async {
    final db = await _db;
    final values = <String, Object?>{
      if (labelTh != null) 'labelTh': labelTh,
      if (note != null) 'note': note,
    };
    if (values.isEmpty) return 0;
    final changed = await db.update(
      _table,
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    _logger.i('Diagnosis history updated ($id) — $changed row(s)');
    return changed;
  }

  // ---- Delete -------------------------------------------------------------

  /// Remove one record by id.
  Future<void> delete(String id) async {
    final db = await _db;
    await db.delete(_table, where: 'id = ?', whereArgs: [id]);
    _logger.i('Diagnosis history deleted ($id)');
  }

  /// Wipe the whole history.
  // ลบทุกแถวในตาราง (ไม่ลบตัวตาราง)
  Future<void> clear() async {
    final db = await _db;
    await db.delete(_table);
  }

  // ---- Row <-> model mapping ----------------------------------------------

  /// แปลงโมเดลเป็นแถว SQLite: enum เก็บเป็นชื่อ, เวลาเป็น ISO-8601
  Map<String, Object?> _toRow(DiagnosisRecord r) => {
        'id': r.id,
        'kind': r.kind.name,
        'labelTh': r.labelTh,
        'labelEn': r.labelEn,
        'confidence': r.confidence,
        'recommendation': r.recommendation,
        'imagePath': r.imagePath,
        'severityLabel': r.severityLabel,
        'note': r.note,
        'detectedAt': r.detectedAt.toIso8601String(),
      };

  /// แปลงแถวกลับเป็นโมเดล ถ้า kind ในฐานข้อมูลไม่รู้จักจะถือเป็นโรค (disease) เป็นค่าเริ่มต้น
  DiagnosisRecord _fromRow(Map<String, Object?> row) => DiagnosisRecord(
        id: row['id'] as String,
        kind: ReportKind.values.firstWhere(
          (k) => k.name == row['kind'],
          orElse: () => ReportKind.disease,
        ),
        labelTh: row['labelTh'] as String,
        labelEn: row['labelEn'] as String,
        confidence: (row['confidence'] as num).toDouble(),
        recommendation: (row['recommendation'] as String?) ?? '',
        imagePath: row['imagePath'] as String?,
        severityLabel: row['severityLabel'] as String?,
        note: row['note'] as String?,
        detectedAt: DateTime.parse(row['detectedAt'] as String),
      );

  // ---- One-time migration from the old JSON store -------------------------

  /// กันไม่ให้ตรวจ/ย้ายข้อมูลเก่าซ้ำในอายุของ service นี้
  bool _migrationChecked = false;

  /// ย้ายประวัติจาก SharedPreferences เข้า SQLite (ignore ถ้า id ซ้ำ) แล้วลบคีย์เก่า ถ้าพังจะข้ามโดยไม่ทำให้แอปล้ม
  Future<void> _migrateLegacyIfNeeded(Database db) async {
    if (_migrationChecked) return;
    _migrationChecked = true;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_legacyKey);
    if (raw == null) return;
    try {
      final list = (json.decode(raw) as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(DiagnosisRecord.fromJson)
          .toList();
      final batch = db.batch();
      for (final r in list) {
        batch.insert(
          _table,
          _toRow(r),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
      await prefs.remove(_legacyKey);
      _logger.i('Migrated ${list.length} record(s) from SharedPreferences');
    } catch (e) {
      _logger.w(
        'Legacy diagnosis history migration failed; skipping',
        error: e,
      );
    }
  }
}
