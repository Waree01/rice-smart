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
class ProfileRepository {
  ProfileRepository({AppDatabase? db, Logger? logger})
      : _logger = logger ?? Logger(),
        _appDb = db ?? AppDatabase();

  final Logger _logger;
  final AppDatabase _appDb;
  static const _table = AppDatabase.farmerProfileTable;
  static const _legacyKey = 'farmer_profile_v1';

  Future<Database> get _db async {
    final db = await _appDb.database;
    await _migrateLegacyIfNeeded(db);
    return db;
  }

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

  Future<void> clear() async {
    final db = await _db;
    await db.delete(_table);
  }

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

  bool _migrationChecked = false;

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
