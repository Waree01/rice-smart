// ============================================================
// community_feed_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: บริการจัดเก็บฟีดชุมชนของเกษตรกร ได้แก่ โพสต์ของผู้ใช้ ความคิดเห็น ไลก์ และประกาศทางการเรื่องการระบาด
//   ใช้ตาราง community_posts ใน SQLite ผ่าน AppDatabase ครบวงจร CRUD โดยเก็บคอมเมนต์เป็นคอลัมน์ JSON
//   มีการย้ายข้อมูลเก่าจาก SharedPreferences เข้าตารางครั้งเดียว และมีข้อมูลเดโมสำหรับเครื่องใหม่
//   ถูกเรียกจากหน้าชุมชนและหน้าแอดมิน (ส่งประกาศการระบาดเป็นโพสต์ทางการ)
// ============================================================

import 'dart:convert';

import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../models/community_post.dart';
import 'app_database.dart';

/// Storage for the social community feed — farmer posts plus official
/// outbreak announcements.
///
/// Backed by the `community_posts` SQLite table via [AppDatabase], giving
/// full Create/Read/Update/Delete against a real relational table. Each
/// post's comments are kept in a JSON `comments` column since the UI always
/// loads them together with the post. Posts previously saved to
/// SharedPreferences are migrated in once on first run.
///
/// คลาส service ของฟีดชุมชน (สร้าง อ่าน แก้ไข ลบ โพสต์)
class CommunityFeedService {
  CommunityFeedService({AppDatabase? db, Logger? logger})
      : _logger = logger ?? Logger(),
        _appDb = db ?? AppDatabase();

  /// ตัวบันทึก log
  final Logger _logger;

  /// ตัวเปิดฐานข้อมูล SQLite ที่ใช้ร่วมกันทั้งแอป (ฉีดเข้ามาเพื่อให้ทดสอบได้)
  final AppDatabase _appDb;

  /// ตัวสร้าง UUID สำหรับ id ของโพสต์และคอมเมนต์
  static const _uuid = Uuid();

  /// ชื่อตารางโพสต์
  static const _table = AppDatabase.communityPostsTable;

  /// คีย์ SharedPreferences ของที่เก็บแบบเก่า ใช้เพื่อย้ายข้อมูลแล้วลบทิ้ง
  static const _legacyKey = 'community_feed_v1';

  /// ทางเข้าฐานข้อมูลภายในคลาส: เปิดฐานข้อมูลและตรวจ/ย้ายข้อมูลเก่าก่อนใช้งานเสมอ
  Future<Database> get _db async {
    final db = await _appDb.database;
    await _migrateLegacyIfNeeded(db);
    return db;
  }

  // ---- Create -------------------------------------------------------------

  /// Create a new post (farmer or, with [isOfficial], an announcement).
  ///
  /// บันทึกโพสต์ใหม่ลงตาราง (replace หาก id ซ้ำ)
  Future<CommunityPost> submit({
    required String authorId,
    required String authorName,
    required String text,
    String? provinceTh,
    String? imagePath,
    bool isOfficial = false,
  }) async {
    final post = CommunityPost(
      id: _uuid.v4(),
      authorId: authorId,
      authorName: authorName,
      provinceTh: provinceTh,
      text: text.trim(),
      imagePath: imagePath,
      isOfficial: isOfficial,
      createdAt: DateTime.now(),
    );
    final db = await _db;
    await db.insert(
      _table,
      _toRow(post),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _logger.i('Community post saved by $authorName (official=$isOfficial)');
    return post;
  }

  /// Post an admin-confirmed outbreak as an official announcement so every
  /// farmer sees it in the feed (called after the admin broadcasts).
  // ประกอบข้อความเตือนการระบาด แล้วโพสต์ในนามระบบ (authorId = system) เป็นประกาศทางการ
  Future<CommunityPost> postAnnouncement({
    required String conditionNameTh,
    required String message,
    String? provinceTh,
  }) {
    final area = provinceTh != null ? ' ($provinceTh)' : '';
    return submit(
      authorId: 'system',
      authorName: 'ประกาศจากเจ้าหน้าที่',
      text: '⚠️ เตือนการระบาด: $conditionNameTh$area\n\n$message',
      provinceTh: provinceTh,
      isOfficial: true,
    );
  }

  // ---- Read ---------------------------------------------------------------

  /// Every post, official ones first then newest-first by time.
  // ประกาศทางการขึ้นก่อน แล้วค่อยเรียงตามเวลาใหม่สุด
  Future<List<CommunityPost>> all() async {
    final db = await _db;
    final rows = await db.query(
      _table,
      orderBy: 'isOfficial DESC, createdAt DESC',
    );
    return rows.map(_fromRow).toList();
  }

  // ---- Update -------------------------------------------------------------

  /// Toggle the current device's like on a post.
  ///
  /// สลับสถานะไลก์ของเครื่องนี้ และปรับจำนวนไลก์ (กันค่าติดลบด้วย clamp)
  Future<void> toggleLike(String id) async {
    final post = await _byId(id);
    if (post == null) return;
    final liked = !post.likedByMe;
    final updated = post.copyWith(
      likedByMe: liked,
      likeCount: (post.likeCount + (liked ? 1 : -1)).clamp(0, 1 << 30),
    );
    await _update(updated);
  }

  /// Add a comment to a post.
  ///
  /// ต่อท้ายคอมเมนต์ใหม่ในรายการของโพสต์แล้วบันทึกกลับ
  Future<void> addComment(
    String postId, {
    required String authorName,
    required String text,
  }) async {
    final post = await _byId(postId);
    if (post == null) return;
    final comment = PostComment(
      id: _uuid.v4(),
      authorName: authorName,
      text: text.trim(),
      createdAt: DateTime.now(),
    );
    await _update(post.copyWith(comments: [...post.comments, comment]));
  }

  /// Edit a post's own text/photo (ownership is enforced by the caller/UI,
  /// same as [delete]). Pass [removeImage] to drop an attached photo.
  // สร้างโพสต์ใหม่จากของเดิมโดยเปลี่ยนเฉพาะข้อความ/รูป (ไม่แตะไลก์และคอมเมนต์)
  Future<void> updatePost(
    String id, {
    required String text,
    String? imagePath,
    bool removeImage = false,
  }) async {
    final post = await _byId(id);
    if (post == null) return;
    final updated = CommunityPost(
      id: post.id,
      authorId: post.authorId,
      authorName: post.authorName,
      provinceTh: post.provinceTh,
      text: text.trim(),
      imagePath: removeImage ? null : (imagePath ?? post.imagePath),
      isOfficial: post.isOfficial,
      createdAt: post.createdAt,
      likeCount: post.likeCount,
      likedByMe: post.likedByMe,
      comments: post.comments,
    );
    await _update(updated);
  }

  // ---- Delete -------------------------------------------------------------

  /// Delete a post (farmers can only remove their own; official
  /// announcements are protected — enforced by the caller/UI).
  Future<void> delete(String id) async {
    final db = await _db;
    await db.delete(_table, where: 'id = ?', whereArgs: [id]);
  }

  /// ลบโพสต์ทั้งหมดในตาราง
  Future<void> clear() async {
    final db = await _db;
    await db.delete(_table);
  }

  // ---- Seed ---------------------------------------------------------------

  /// Seed a couple of demo posts so a fresh device's feed isn't empty.
  /// No-op if any post already exists.
  // นับจำนวนโพสต์ ถ้ามีอยู่แล้วไม่ต้องเพิ่มข้อมูลเดโม
  Future<void> seedDemoIfEmpty() async {
    final db = await _db;
    final count = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM $_table'),
        ) ??
        0;
    if (count > 0) return;
    final now = DateTime.now();
    final posts = <CommunityPost>[
      CommunityPost(
        id: _uuid.v4(),
        authorId: 'demo_1',
        authorName: 'ลุงสมชาย',
        provinceTh: 'สุพรรณบุรี',
        text: 'นาแปลงนี้ใช้พันธุ์ กข41 ปีนี้ต้นกล้าแข็งแรงดีมากครับ '
            'ใครมีเคล็ดลับช่วงแตกกอแชร์กันได้นะ',
        createdAt: now.subtract(const Duration(hours: 3)),
        likeCount: 5,
        comments: [
          PostComment(
            id: _uuid.v4(),
            authorName: 'ป้านิด',
            text: 'ของป้าก็ใช้พันธุ์นี้ ได้ผลดีค่ะ',
            createdAt: now.subtract(const Duration(hours: 2)),
          ),
        ],
      ),
      CommunityPost(
        id: _uuid.v4(),
        authorId: 'demo_2',
        authorName: 'น้องเอ',
        provinceTh: 'พิจิตร',
        text: 'ช่วงนี้ฝนตกบ่อย ระวังโรคไหม้ข้าวกันด้วยนะครับ '
            'ใครเจอใบมีจุดสีเทาๆ ลองถ่ายรูปเข้าแอปตรวจดูได้',
        createdAt: now.subtract(const Duration(hours: 8)),
        likeCount: 12,
      ),
    ];
    // ใส่ทุกโพสต์ในรอบเดียวด้วย batch เพื่อประสิทธิภาพและความสอดคล้อง
    final batch = db.batch();
    for (final p in posts) {
      batch.insert(_table, _toRow(p));
    }
    await batch.commit(noResult: true);
    _logger.i('Seeded ${posts.length} demo community posts');
  }

  // ---- Internals ----------------------------------------------------------

  /// ค้นหาโพสต์ตาม id คืน null ถ้าไม่พบ
  Future<CommunityPost?> _byId(String id) async {
    final db = await _db;
    final rows =
        await db.query(_table, where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  /// เขียนโพสต์ที่แก้แล้วทับแถวเดิมตาม id
  Future<void> _update(CommunityPost post) async {
    final db = await _db;
    await db
        .update(_table, _toRow(post), where: 'id = ?', whereArgs: [post.id]);
  }

  /// แปลงโมเดลเป็นแถวของ SQLite: boolean เป็น 0/1, เวลาเป็น ISO-8601, คอมเมนต์เป็น JSON
  Map<String, Object?> _toRow(CommunityPost p) => {
        'id': p.id,
        'authorId': p.authorId,
        'authorName': p.authorName,
        'provinceTh': p.provinceTh,
        'text': p.text,
        'imagePath': p.imagePath,
        'isOfficial': p.isOfficial ? 1 : 0,
        'createdAt': p.createdAt.toIso8601String(),
        'likeCount': p.likeCount,
        'likedByMe': p.likedByMe ? 1 : 0,
        'comments': json.encode(p.comments.map((c) => c.toJson()).toList()),
      };

  /// แปลงแถวจากฐานข้อมูลกลับเป็นโมเดล (ตรงข้ามกับ _toRow)
  CommunityPost _fromRow(Map<String, Object?> row) {
    final commentsRaw = (row['comments'] as String?) ?? '[]';
    final comments = (json.decode(commentsRaw) as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(PostComment.fromJson)
        .toList();
    return CommunityPost(
      id: row['id'] as String,
      authorId: row['authorId'] as String,
      authorName: row['authorName'] as String,
      provinceTh: row['provinceTh'] as String?,
      text: (row['text'] as String?) ?? '',
      imagePath: row['imagePath'] as String?,
      isOfficial: (row['isOfficial'] as int? ?? 0) == 1,
      createdAt: DateTime.parse(row['createdAt'] as String),
      likeCount: (row['likeCount'] as int? ?? 0),
      likedByMe: (row['likedByMe'] as int? ?? 0) == 1,
      comments: comments,
    );
  }

  // ---- One-time migration from the old JSON store -------------------------

  /// กันไม่ให้ตรวจ/ย้ายข้อมูลเก่าซ้ำในอายุของ service นี้
  bool _migrationChecked = false;

  /// ย้ายโพสต์จาก SharedPreferences (รูปแบบเก่า) เข้าตาราง SQLite แล้วลบคีย์เก่า ถ้าพังจะข้ามโดยไม่ทำให้แอปล้ม
  Future<void> _migrateLegacyIfNeeded(Database db) async {
    if (_migrationChecked) return;
    _migrationChecked = true;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_legacyKey);
    if (raw == null) return;
    try {
      final list = (json.decode(raw) as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(CommunityPost.fromJson)
          .toList();
      final batch = db.batch();
      for (final p in list) {
        batch.insert(
          _table,
          _toRow(p),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
      await prefs.remove(_legacyKey);
      _logger.i('Migrated ${list.length} community post(s) from prefs');
    } catch (e) {
      _logger.w('Community feed migration failed; skipping', error: e);
    }
  }
}
