// ============================================================
// community_feed_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: บริการฟีดชุมชนของเกษตรกร ได้แก่ โพสต์ของผู้ใช้ ความคิดเห็น ไลก์ และประกาศทางการเรื่องการระบาด
//   เก็บใน Firestore (posts) และรูปใน Storage (post_images/{uid}/{id}.jpg) ทุกคนที่ล็อกอินอ่านได้แบบ realtime
//   ไลก์ = arrayUnion/arrayRemove ของ uid ตัวเองใน likedBy, คอมเมนต์ = arrayUnion ของ map ใน comments
//   ถูกเรียกจากหน้าชุมชนและหน้าแอดมิน (ส่งประกาศการระบาดเป็นโพสต์ทางการ)
// ============================================================

import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:logger/logger.dart';
import 'package:uuid/uuid.dart';

import '../../models/community_post.dart';
import '../utils/image_compress.dart';
import 'image_store.dart';

/// Storage for the social community feed — farmer posts plus official
/// outbreak announcements (Firestore `posts` + Storage `post_images/`).
///
/// The author id is always the signed-in uid, filled in here and never taken
/// from the UI. Ownership/permission checks are enforced by the Firestore
/// rules; mutating methods throw if the write is rejected.
///
/// คลาส service ของฟีดชุมชน (สร้าง อ่าน แก้ไข ลบ โพสต์)
class CommunityFeedService {
  CommunityFeedService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    ImageStore? imageStore,
    Future<Uint8List> Function(String path)? compress,
    Logger? logger,
  })  : _firestoreOverride = firestore,
        _authOverride = auth,
        _imageStore = imageStore,
        _compress = compress ?? compressForUpload,
        _logger = logger ?? Logger();

  final FirebaseFirestore? _firestoreOverride;
  final FirebaseAuth? _authOverride;
  final ImageStore? _imageStore;
  final Future<Uint8List> Function(String path) _compress;
  final Logger _logger;

  /// ตัวสร้าง UUID สำหรับ id ของโพสต์และคอมเมนต์
  static const _uuid = Uuid();

  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  ImageStore get _images => _imageStore ?? FirebaseImageStore();

  CollectionReference<Map<String, dynamic>> get _posts =>
      _db.collection('posts');

  /// Signed-in uid, or null.
  String? get currentUid => _auth.currentUser?.uid;

  String _requireUid() {
    final uid = currentUid;
    if (uid == null) throw StateError('Not signed in');
    return uid;
  }

  static String _clip(String s, int max) =>
      s.length > max ? s.substring(0, max) : s;

  /// Display name, falling back to 'ชาวนา' when blank.
  static String _name(String s) {
    final t = s.trim();
    return _clip(t.isEmpty ? 'ชาวนา' : t, 80);
  }

  /// Compress + upload [localPath] to `post_images/{uid}/{id}.jpg`.
  /// Throws [StateError] when the upload fails so the user is told.
  Future<String> _uploadImage(String uid, String id, String localPath) async {
    final bytes = await _compress(localPath);
    final path = await _images.upload('post_images/$uid/$id.jpg', bytes);
    if (path == null) throw StateError('Image upload failed');
    return path;
  }

  Future<void> _deleteImageQuietly(String? path) async {
    if (path == null) return;
    try {
      await _images.delete(path);
    } catch (e) {
      _logger.w('Post image delete failed ($path)', error: e);
    }
  }

  // ---- Create -------------------------------------------------------------

  /// Create a new post (farmer or, with [isOfficial], an announcement).
  Future<CommunityPost> submit({
    required String authorName,
    required String text,
    String? provinceTh,
    String? localImagePath,
    bool isOfficial = false,
  }) async {
    final uid = _requireUid();
    final id = _uuid.v4();
    final imagePath = localImagePath == null
        ? null
        : await _uploadImage(uid, id, localImagePath);
    final post = CommunityPost(
      id: id,
      authorId: uid,
      authorName: _name(authorName),
      provinceTh: provinceTh == null ? null : _clip(provinceTh, 40),
      text: text.trim(),
      imagePath: imagePath,
      isOfficial: isOfficial,
      createdAt: DateTime.now(),
    );
    await _posts.doc(id).set(post.toFirestore());
    _logger.i('Community post saved (official=$isOfficial)');
    return post;
  }

  /// Post an admin-confirmed outbreak as an official announcement so every
  /// farmer sees it in the feed (called after the admin broadcasts).
  // ประกอบข้อความเตือนการระบาด แล้วโพสต์ในนามเจ้าหน้าที่เป็นประกาศทางการ
  Future<CommunityPost> postAnnouncement({
    required String conditionNameTh,
    required String message,
    String? provinceTh,
  }) {
    final area = provinceTh != null ? ' ($provinceTh)' : '';
    return submit(
      authorName: 'ประกาศจากเจ้าหน้าที่',
      text: '⚠️ เตือนการระบาด: $conditionNameTh$area\n\n$message',
      provinceTh: provinceTh,
      isOfficial: true,
    );
  }

  // ---- Read ---------------------------------------------------------------

  /// Live feed: official posts first, then newest-first (latest 100).
  Stream<List<CommunityPost>> watch() => _posts
      .orderBy('isOfficial', descending: true)
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots()
      .map(
        (s) => s.docs
            .map((d) => CommunityPost.fromFirestore(d.id, d.data()))
            .toList(),
      );

  // ---- Update -------------------------------------------------------------

  /// Set the signed-in user's like on a post. Unconditional arrayUnion /
  /// arrayRemove of the own uid (no pre-read, so rapid taps cannot race).
  Future<void> setLike(String postId, {required bool liked}) async {
    final uid = _requireUid();
    await _posts.doc(postId).update({
      'likedBy':
          liked ? FieldValue.arrayUnion([uid]) : FieldValue.arrayRemove([uid]),
    });
  }

  /// Append a comment (client timestamp; the rules only require a timestamp).
  Future<void> addComment(
    String postId, {
    required String authorName,
    required String text,
  }) async {
    final uid = _requireUid();
    final comment = PostComment(
      id: _uuid.v4(),
      authorId: uid,
      authorName: _name(authorName),
      text: _clip(text.trim(), 500),
      createdAt: DateTime.now(),
    );
    await _posts.doc(postId).update({
      'comments': FieldValue.arrayUnion([
        {...comment.toMap(), 'createdAt': Timestamp.now()},
      ]),
    });
  }

  /// Edit a post's own text/photo (author only, enforced by the rules).
  /// Pass [removeImage] to drop an attached photo, or [localImagePath] to
  /// replace it.
  Future<void> updatePost(
    String id, {
    required String text,
    String? localImagePath,
    bool removeImage = false,
  }) async {
    final uid = _requireUid();
    final ref = _posts.doc(id);
    final oldPath = (await ref.get()).data()?['imagePath'] as String?;
    String? newPath;
    if (!removeImage && localImagePath != null) {
      newPath = await _uploadImage(uid, id, localImagePath);
    }
    await ref.update({
      'text': text.trim(),
      if (removeImage) 'imagePath': null,
      if (newPath != null) 'imagePath': newPath,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (removeImage) await _deleteImageQuietly(oldPath);
  }

  // ---- Delete -------------------------------------------------------------

  /// Delete a post (author, if not official; or admin — enforced by the
  /// rules) and its Storage image (best effort).
  Future<void> delete(String id) async {
    final ref = _posts.doc(id);
    final path = (await ref.get()).data()?['imagePath'] as String?;
    await ref.delete();
    await _deleteImageQuietly(path);
  }
}
