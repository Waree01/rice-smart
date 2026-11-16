// ============================================================
// app_database.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: ตัวจัดการฐานข้อมูล SQLite (sqflite) เพียงตัวเดียวของแอป กำหนดชื่อตาราง สคีมา และเวอร์ชัน
//   บริการเก็บข้อมูลอื่น ๆ (ประวัติการวินิจฉัย โพสต์ชุมชน ตัวอย่างฝึกโมเดล โปรไฟล์เกษตรกร) ใช้ไฟล์ฐานข้อมูลร่วมกัน
//   รวมตรรกะสร้างตารางครั้งแรก (onCreate) และการอัปเกรดสคีมาเมื่อเวอร์ชันเปลี่ยน (onUpgrade)
//   อยู่ในชั้น data/service ที่ DiagnosisHistoryService และ CommunityFeedService เรียกใช้
// ============================================================

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';

/// Single owner of the app's on-device SQLite database.
///
/// All real relational tables in RiceSmart live in one file and share one
/// schema version here (earlier stores were SharedPreferences/JSON blobs).
/// Adding a table = add its `CREATE TABLE` in [_createDiagnosisHistory] etc,
/// call it from [_onCreate], and add a matching branch in [_onUpgrade] guarded
/// by the version it was introduced in.
///
/// The opened [Database] is cached statically, so every service that news up
/// an [AppDatabase] shares the same handle instead of reopening the file.
///
/// คลาสเจ้าของฐานข้อมูล: เปิดไฟล์ครั้งเดียวแล้วแชร์ handle ให้ทุก service
class AppDatabase {
  AppDatabase({Logger? logger}) : _logger = logger ?? Logger();

  /// ตัวบันทึก log ของการเปิด/สร้าง/อัปเกรดฐานข้อมูล
  final Logger _logger;

  /// ชื่อไฟล์ฐานข้อมูลบนเครื่อง
  static const _dbName = 'rice_smart.db';

  /// เวอร์ชันสคีมา ต้องเพิ่มค่านี้ทุกครั้งที่เปลี่ยนโครงสร้างตาราง เพื่อให้ onUpgrade ทำงาน
  static const _dbVersion = 2;

  /// Table names — referenced by the per-entity services.
  static const diagnosisHistoryTable = 'diagnosis_history';
  static const communityPostsTable = 'community_posts';
  static const trainingSamplesTable = 'training_samples';
  static const farmerProfileTable = 'farmer_profile';

  /// เก็บ Future ของการเปิดฐานข้อมูลแบบ static เพื่อให้เปิดเพียงครั้งเดียวทั้งแอป (singleton)
  static Future<Database>? _openFuture;

  /// Lazily opens (and creates/upgrades on first launch) the shared database.
  /// Cached across all [AppDatabase] instances.
  Future<Database> get database => _openFuture ??= _open();

  /// หาตำแหน่งโฟลเดอร์ฐานข้อมูลของระบบ แล้วเปิดไฟล์พร้อมผูก callback สร้าง/อัปเกรด
  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    final path = '$dir/$_dbName';
    _logger.i('Opening SQLite database at $path (v$_dbVersion)');
    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// ถูกเรียกเมื่อติดตั้งแอปครั้งแรก: สร้างทุกตารางตามสคีมาล่าสุด
  Future<void> _onCreate(Database db, int version) async {
    await _createDiagnosisHistory(db);
    await _createCommunityPosts(db);
    await _createTrainingSamples(db);
    await _createFarmerProfile(db);
    _logger.i('Created all tables (schema v$version)');
  }

  /// ถูกเรียกเมื่อผู้ใช้อัปเดตแอปจากเวอร์ชันสคีมาเก่า: เพิ่มเฉพาะตารางที่ยังขาด โดยไม่ลบข้อมูลเดิม
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    _logger.i('Database upgrade $oldVersion -> $newVersion');
    // v1 shipped with only diagnosis_history; v2 adds the community, training
    // and profile tables. Create whatever the old schema is missing.
    if (oldVersion < 2) {
      await _createCommunityPosts(db);
      await _createTrainingSamples(db);
      await _createFarmerProfile(db);
    }
  }

  /// สร้างตารางประวัติการวินิจฉัย พร้อมดัชนีตามเวลาตรวจเพื่อให้เรียงใหม่สุดได้เร็ว
  Future<void> _createDiagnosisHistory(Database db) async {
    await db.execute('''
      CREATE TABLE $diagnosisHistoryTable (
        id             TEXT PRIMARY KEY,
        kind           TEXT NOT NULL,
        labelTh        TEXT NOT NULL,
        labelEn        TEXT NOT NULL,
        confidence     REAL NOT NULL,
        recommendation TEXT NOT NULL DEFAULT '',
        imagePath      TEXT,
        severityLabel  TEXT,
        note           TEXT,
        detectedAt     TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_${diagnosisHistoryTable}_detectedAt '
      'ON $diagnosisHistoryTable (detectedAt DESC)',
    );
  }

  /// สร้างตารางโพสต์ของฟีดชุมชน
  Future<void> _createCommunityPosts(Database db) async {
    // `comments` holds a JSON array of comment objects (nested rows the UI
    // always loads together with the post), `isOfficial`/`likedByMe` are
    // 0/1 since SQLite has no boolean type.
    await db.execute('''
      CREATE TABLE $communityPostsTable (
        id          TEXT PRIMARY KEY,
        authorId    TEXT NOT NULL,
        authorName  TEXT NOT NULL,
        provinceTh  TEXT,
        text        TEXT NOT NULL DEFAULT '',
        imagePath   TEXT,
        isOfficial  INTEGER NOT NULL DEFAULT 0,
        createdAt   TEXT NOT NULL,
        likeCount   INTEGER NOT NULL DEFAULT 0,
        likedByMe   INTEGER NOT NULL DEFAULT 0,
        comments    TEXT NOT NULL DEFAULT '[]'
      )
    ''');
  }

  /// สร้างตารางตัวอย่างข้อมูลสำหรับฝึกโมเดล (รูป + ป้ายกำกับ + แหล่งที่มา)
  Future<void> _createTrainingSamples(Database db) async {
    await db.execute('''
      CREATE TABLE $trainingSamplesTable (
        id         TEXT PRIMARY KEY,
        kind       TEXT NOT NULL,
        labelId    TEXT NOT NULL,
        imagePath  TEXT,
        note       TEXT,
        source     TEXT NOT NULL DEFAULT 'manual',
        createdAt  TEXT NOT NULL,
        updatedAt  TEXT NOT NULL
      )
    ''');
  }

  /// สร้างตารางโปรไฟล์เกษตรกร (ชื่อ จังหวัด พิกัด ขนาดนา โมเดล LLM ที่ชอบ ภาษา และบทบาท)
  Future<void> _createFarmerProfile(Database db) async {
    // Holds at most one row (the single farmer profile on this device).
    await db.execute('''
      CREATE TABLE $farmerProfileTable (
        id           TEXT PRIMARY KEY,
        name         TEXT NOT NULL,
        provinceTh   TEXT,
        latitude     REAL,
        longitude    REAL,
        farmSizeRai  REAL,
        preferredLlm TEXT NOT NULL DEFAULT 'typhoon',
        language     TEXT NOT NULL DEFAULT 'th',
        role         TEXT NOT NULL DEFAULT 'user'
      )
    ''');
  }
}
