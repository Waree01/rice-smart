// ============================================================
// models/community_post.dart
// ------------------------------------------------------------
// โมเดลโพสต์ในฟีดชุมชน (CommunityPost) และความคิดเห็น (PostComment) แบบโซเชียล
// มีข้อความ รูป ไลก์ คอมเมนต์ และโพสต์ประกาศทางการ ต่างจาก CommunityReport
// ที่เป็นรายงานโรค/ศัตรูพืชแบบไม่ระบุตัวตน เก็บใน Firestore posts (รูปอยู่ใน Storage) ใช้ในหน้าชุมชน
// ============================================================

import 'package:cloud_firestore/cloud_firestore.dart';

/// A post in the community feed — a farmer (or admin) sharing something
/// with everyone, Facebook-style: free text, an optional photo, likes and
/// comments.
///
/// This is distinct from [CommunityReport], which is the anonymized
/// disease/pest surveillance signal that flows to admins. Posts here are
/// public, authored, and social.
///
/// (ภาษาไทย) โพสต์หนึ่งรายการในฟีดชุมชน (immutable)
class CommunityPost {
  final String id;

  /// Firebase uid of the author (filled in by the service).
  // ข้อมูลผู้เขียน: uid และชื่อที่แสดง
  final String authorId;
  final String authorName;
  final String? provinceTh;

  final String text;

  /// Firebase Storage object path (`post_images/{uid}/{id}.jpg`) of the
  /// attached photo, or null for a text-only post.
  final String? imagePath;

  /// Official announcements (e.g. an admin-confirmed outbreak) render with
  /// a distinct, pinned-looking style and cannot be deleted by farmers.
  final bool isOfficial;

  final DateTime createdAt;
  final DateTime? updatedAt;

  /// Uids that liked this post.
  final List<String> likedBy;

  /// รายการความคิดเห็นใต้โพสต์
  final List<PostComment> comments;

  const CommunityPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.text,
    required this.createdAt,
    this.provinceTh,
    this.imagePath,
    this.isOfficial = false,
    this.updatedAt,
    this.likedBy = const [],
    this.comments = const [],
  });

  /// จำนวนไลก์ = จำนวน uid ใน likedBy
  int get likeCount => likedBy.length;

  /// จริงเมื่อ [uid] กดไลก์โพสต์นี้
  bool isLikedBy(String? uid) => uid != null && likedBy.contains(uid);

  /// Payload for *create*: exact key set the rules accept; `createdAt` is the
  /// server timestamp and likes/comments start empty.
  /// (ภาษาไทย) ข้อมูลสำหรับสร้างโพสต์ใหม่
  Map<String, dynamic> toFirestore() => {
        'authorId': authorId,
        'authorName': authorName,
        'provinceTh': provinceTh,
        'text': text,
        'imagePath': imagePath,
        'isOfficial': isOfficial,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': null,
        'likedBy': <String>[],
        'comments': <Map<String, dynamic>>[],
      };

  /// อ่านเอกสาร Firestore — ใส่ค่าเริ่มต้นเมื่อขาด (เช่น ชื่อ "ชาวนา")
  factory CommunityPost.fromFirestore(String id, Map<String, dynamic> data) =>
      CommunityPost(
        id: id,
        authorId: data['authorId'] as String? ?? 'unknown',
        authorName: data['authorName'] as String? ?? 'ชาวนา',
        provinceTh: data['provinceTh'] as String?,
        text: data['text'] as String? ?? '',
        imagePath: data['imagePath'] as String?,
        isOfficial: data['isOfficial'] as bool? ?? false,
        // A pending server timestamp is null in the local cache; use now.
        createdAt:
            (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
        likedBy: (data['likedBy'] as List<dynamic>? ?? const []).cast<String>(),
        comments: (data['comments'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>()
            .map(PostComment.fromMap)
            .toList(),
      );
}

/// A single comment under a [CommunityPost].
///
/// (ภาษาไทย) ความคิดเห็นหนึ่งรายการ
class PostComment {
  final String id;
  final String authorId;
  final String authorName;
  final String text;
  final DateTime createdAt;

  const PostComment({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.text,
    required this.createdAt,
  });

  /// Map appended to the post's `comments` array (arrayUnion).
  Map<String, dynamic> toMap() => {
        'id': id,
        'authorId': authorId,
        'authorName': authorName,
        'text': text,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  /// สร้างความคิดเห็นจาก map ในอาร์เรย์ comments
  factory PostComment.fromMap(Map<String, dynamic> m) => PostComment(
        id: m['id'] as String? ?? '',
        authorId: m['authorId'] as String? ?? '',
        authorName: m['authorName'] as String? ?? 'ชาวนา',
        text: m['text'] as String? ?? '',
        createdAt: (m['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      );
}
