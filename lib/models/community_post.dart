// ============================================================
// models/community_post.dart
// ------------------------------------------------------------
// โมเดลโพสต์ในฟีดชุมชน (CommunityPost) และความคิดเห็น (PostComment) แบบโซเชียล
// มีข้อความ รูป ไลก์ คอมเมนต์ และโพสต์ประกาศทางการ ต่างจาก CommunityReport
// ที่เป็นรายงานโรค/ศัตรูพืชแบบไม่ระบุตัวตน ใช้ในหน้าชุมชน
// ============================================================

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

  /// Author identity. For farmer posts this is their [FarmerProfile];
  /// official outbreak announcements use the admin/system identity.
  // ข้อมูลผู้เขียน: id และชื่อที่แสดง
  final String authorId;
  final String authorName;
  final String? provinceTh;

  final String text;

  /// Local file path of an attached photo, or null for a text-only post.
  final String? imagePath;

  /// Official announcements (e.g. an admin-confirmed outbreak) render with
  /// a distinct, pinned-looking style and cannot be deleted by farmers.
  final bool isOfficial;

  final DateTime createdAt;

  final int likeCount;

  /// Whether the current device has liked this post (stored locally so the
  /// heart stays filled across restarts in the demo).
  final bool likedByMe;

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
    this.likeCount = 0,
    this.likedByMe = false,
    this.comments = const [],
  });

  /// สำเนาที่เปลี่ยนได้เฉพาะจำนวนไลก์ สถานะกดไลก์ และคอมเมนต์ (ใช้ตอนกดไลก์/คอมเมนต์)
  CommunityPost copyWith({
    int? likeCount,
    bool? likedByMe,
    List<PostComment>? comments,
  }) =>
      CommunityPost(
        id: id,
        authorId: authorId,
        authorName: authorName,
        provinceTh: provinceTh,
        text: text,
        imagePath: imagePath,
        isOfficial: isOfficial,
        createdAt: createdAt,
        likeCount: likeCount ?? this.likeCount,
        likedByMe: likedByMe ?? this.likedByMe,
        comments: comments ?? this.comments,
      );

  /// แปลงโพสต์เป็น JSON รวมคอมเมนต์ที่ซ้อนอยู่
  Map<String, dynamic> toJson() => {
        'id': id,
        'authorId': authorId,
        'authorName': authorName,
        'provinceTh': provinceTh,
        'text': text,
        'imagePath': imagePath,
        'isOfficial': isOfficial,
        'createdAt': createdAt.toIso8601String(),
        'likeCount': likeCount,
        'likedByMe': likedByMe,
        'comments': comments.map((c) => c.toJson()).toList(),
      };

  /// สร้างโพสต์จาก JSON — ใส่ค่าเริ่มต้นเมื่อขาด (เช่น ชื่อ "ชาวนา") และแปลงคอมเมนต์ซ้อนด้วย PostComment.fromJson
  factory CommunityPost.fromJson(Map<String, dynamic> json) => CommunityPost(
        id: json['id'] as String,
        authorId: json['authorId'] as String? ?? 'unknown',
        authorName: json['authorName'] as String? ?? 'ชาวนา',
        provinceTh: json['provinceTh'] as String?,
        text: json['text'] as String? ?? '',
        imagePath: json['imagePath'] as String?,
        isOfficial: json['isOfficial'] as bool? ?? false,
        createdAt: DateTime.parse(json['createdAt'] as String),
        likeCount: (json['likeCount'] as num?)?.toInt() ?? 0,
        likedByMe: json['likedByMe'] as bool? ?? false,
        comments: (json['comments'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>()
            .map(PostComment.fromJson)
            .toList(),
      );
}

/// A single comment under a [CommunityPost].
///
/// (ภาษาไทย) ความคิดเห็นหนึ่งรายการ
class PostComment {
  final String id;
  final String authorName;
  final String text;
  final DateTime createdAt;

  const PostComment({
    required this.id,
    required this.authorName,
    required this.text,
    required this.createdAt,
  });

  /// แปลงความคิดเห็นเป็น JSON
  Map<String, dynamic> toJson() => {
        'id': id,
        'authorName': authorName,
        'text': text,
        'createdAt': createdAt.toIso8601String(),
      };

  /// สร้างความคิดเห็นจาก JSON
  factory PostComment.fromJson(Map<String, dynamic> json) => PostComment(
        id: json['id'] as String,
        authorName: json['authorName'] as String? ?? 'ชาวนา',
        text: json['text'] as String? ?? '',
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}
