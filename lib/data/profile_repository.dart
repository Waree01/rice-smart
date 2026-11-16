// ============================================================
// data/profile_repository.dart
// ------------------------------------------------------------
// Repository สำหรับบันทึก/อ่าน/ลบโปรไฟล์เกษตรกร (FarmerProfile) ในตาราง SQLite
// ผ่าน AppDatabase โดยมีเพียงแถวเดียว และย้ายข้อมูลเก่าจาก SharedPreferences เข้ามาให้อัตโนมัติ
// เป็นชั้นข้อมูล (data layer) ที่ provider/หน้าจอโปรไฟล์เรียกใช้
// ============================================================

import 'dart:convert';

import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../core/services/app_database.dart';
import '../models/farmer_profile.dart';

/// Persistence for a single [FarmerProfile].
///
/// Backed by the `farmer_profile` SQLite table via [AppDatabase]. The table
/// holds at most one row — [save] upserts it, [load] reads it, [clear]
/// deletes it (create/read/update/delete over the one profile record). A
/// profile previously stored in SharedPreferences is migrated in on first
/// load.
///
/// (ภาษาไทย) ตัวกลางจัดการข้อมูลโปรไฟล์ในฐานข้อมูล แยก SQL ออกจาก UI
class ProfileRepository {
  /// รับ AppDatabase และ Logger ได้เพื่อสะดวกต่อการทดสอบ (ถ้าไม่ส่งจะสร้างค่าเริ่มต้นเอง)
  ProfileRepository({AppDatabase? db, Logger? logger})
      : _logger = logger ?? Logger(),
        _appDb = db ?? AppDatabase();

  final Logger _logger;
  final AppDatabase _appDb;

  /// ชื่อตาราง และคีย์เก่าใน SharedPreferences ที่ใช้ตอนย้ายข้อมูล
  static const _table = AppDatabase.farmerProfileTable;
  static const _legacyKey = 'farmer_profile_v1';

  /// คืนฐานข้อมูลที่พร้อมใช้ และตรวจ/ย้ายข้อมูลเก่าก่อน (ทำเพียงครั้งเดียว)
  Future<Database> get _db async {
    final db = await _appDb.database;
    await _migrateLegacyIfNeeded(db);
    return db;
  }

  /// โหลดโปรไฟล์ — อ่านแถวแรกของตาราง; ไม่มีข้อมูลคืน null
  Future<FarmerProfile?> load() async {
    final db = await _db;
    final rows = await db.query(_table, limit: 1);
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  /// Insert or update the single profile row.
  Future<void> save(FarmerProfile profile) async {
    final db = await _db;
    await db.insert(
      _table,
      _toRow(profile),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// ลบโปรไฟล์ทั้งหมด (เช่น ตอนออกจากระบบ)
  Future<void> clear() async {
    final db = await _db;
    await db.delete(_table);
  }

  /// แปลง FarmerProfile เป็นแถวของตาราง (Map คอลัมน์ -> ค่า)
  Map<String, Object?> _toRow(FarmerProfile p) => {
        'id': p.id,
        'name': p.name,
        'provinceTh': p.provinceTh,
        'latitude': p.latitude,
        'longitude': p.longitude,
        'farmSizeRai': p.farmSizeRai,
        'preferredLlm': p.preferredLlm,
        'language': p.language,
        'role': p.role,
      };

  /// แปลงแถวจากตารางกลับเป็น FarmerProfile พร้อมค่าเริ่มต้นเมื่อคอลัมน์เป็น null
  FarmerProfile _fromRow(Map<String, Object?> row) => FarmerProfile(
        id: row['id'] as String,
        name: row['name'] as String,
        provinceTh: row['provinceTh'] as String?,
        latitude: (row['latitude'] as num?)?.toDouble(),
        longitude: (row['longitude'] as num?)?.toDouble(),
        farmSizeRai: (row['farmSizeRai'] as num?)?.toDouble(),
        preferredLlm: (row['preferredLlm'] as String?) ?? 'typhoon',
        language: (row['language'] as String?) ?? 'th',
        role: (row['role'] as String?) ?? 'user',
      );

  /// ธงกันตรวจการย้ายข้อมูลซ้ำ
  bool _migrationChecked = false;

  /// ย้ายโปรไฟล์ที่เคยเก็บใน SharedPreferences (เวอร์ชันเก่า) ลง SQLite แล้วลบของเก่าทิ้ง
  /// ถ้าพังจะแค่บันทึก log และข้ามไป ไม่ให้แอปล่ม
  Future<void> _migrateLegacyIfNeeded(Database db) async {
    if (_migrationChecked) return;
    _migrationChecked = true;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_legacyKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final profile =
          FarmerProfile.fromJson(json.decode(raw) as Map<String, dynamic>);
      await db.insert(
        _table,
        _toRow(profile),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await prefs.remove(_legacyKey);
      _logger.i('Migrated farmer profile from prefs');
    } catch (e) {
      _logger.w('Profile migration failed; skipping', error: e);
    }
  }
}
