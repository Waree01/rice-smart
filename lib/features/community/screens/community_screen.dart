// ============================================================
// community_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าฟีด "ชุมชนชาวนา" แบบโซเชียล: ดูโพสต์ ไลก์ คอมเมนต์ แก้ไข/ลบโพสต์ของตัวเอง
// ข้อมูลมาจาก feedPostsProvider (community_providers.dart) ซึ่งเป็น stream จาก Firestore
// ปุ่มโพสต์จะนำทางด้วย go_router ไปหน้า create_post_screen.dart
// โพสต์ "ทางการ" คือประกาศจากผู้ดูแลระบบ (เช่น เตือนการระบาดที่ตรวจสอบแล้ว)
// ============================================================

import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rice_smart/core/utils/image_picker_compat.dart';
import 'package:intl/intl.dart';
import 'package:logger/logger.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/community_post.dart';
import '../../../shared/widgets/storage_image.dart';
import '../../profile/providers/profile_providers.dart';
import '../providers/community_providers.dart';

/// Community feed — farmers post freely (text + photo), like and comment,
/// Facebook-style. Disease surveillance no longer lives here; it flows to
/// the admin for verification and comes back as official announcements.
/// หน้าจอหลักของชุมชน: รายการโพสต์แบบเลื่อน + ปุ่มลอยสำหรับสร้างโพสต์ + ดึงลงเพื่อรีเฟรช
class CommunityScreen extends ConsumerWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // watch ฟีด: ได้ AsyncValue จึงจัดการสถานะ data / loading / error ด้วย .when ด้านล่าง
    final posts = ref.watch(feedPostsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('ชุมชนชาวนา'),
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'รีเฟรช',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(feedPostsProvider),
          ),
        ],
      ),
      // ปุ่มลอย "โพสต์" ไปหน้าสร้างโพสต์
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.edit),
        label: const Text('โพสต์'),
        onPressed: () => context.push('/community/new'),
      ),
      // รายการโพสต์ ดึงลงเพื่อรีเฟรชได้ (invalidate = โหลดใหม่จากฐานข้อมูล)
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(feedPostsProvider),
        child: posts.when(
          data: (list) => list.isEmpty
              ? const _Empty()
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                  itemCount: list.length,
                  itemBuilder: (_, i) => _PostCard(post: list[i]),
                ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Text(
              'โหลดฟีดไม่สำเร็จ: $e',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
        ),
      ),
    );
  }
}

/// การ์ดโพสต์ใบเดียว: หัวผู้เขียน เนื้อหา รูป และปุ่มไลก์/คอมเมนต์
/// โพสต์ทางการจะใช้กรอบและสีแดงเพื่อให้เด่น
class _PostCard extends ConsumerWidget {
  final CommunityPost post;
  const _PostCard({required this.post});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // เจ้าของโพสต์ = ผู้ใช้ที่ล็อกอินอยู่ และไม่ใช่โพสต์ทางการ (มีสิทธิ์แก้ไข/ลบเฉพาะของตัวเอง)
    final official = post.isOfficial;
    // เทียบกับ uid ของบัญชีที่ล็อกอิน (ไม่ใช่ id โปรไฟล์ในเครื่อง)
    final myUid = ref.watch(currentUidProvider);
    final liked = post.isLikedBy(myUid);
    final isOwner = !official && myUid != null && myUid == post.authorId;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: official ? AppColors.redBorder : AppColors.border,
          width: official ? 1.2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // แถวผู้เขียน: ไอคอน ชื่อ จังหวัด·เวลา ป้าย "ทางการ" และเมนูของเจ้าของโพสต์
            // Author row
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: official ? AppColors.redFill : AppColors.greenFill,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(
                    official ? Icons.campaign : Icons.person,
                    color: official ? AppColors.redInk : AppColors.greenInk,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.authorName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        [
                          if (post.provinceTh != null) post.provinceTh!,
                          _relativeTime(post.createdAt),
                        ].join(' · '),
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (official)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.redFill,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'ทางการ',
                      style: TextStyle(
                        color: AppColors.redInk,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                if (isOwner) _PostMenu(post: post),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              post.text,
              style: const TextStyle(
                height: 1.4,
                color: AppColors.textPrimary,
              ),
            ),
            if (post.imagePath != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: StorageImage(
                  path: post.imagePath,
                  version: post.updatedAt ?? post.createdAt,
                  width: double.infinity,
                  height: 200,
                  placeholder: Container(
                    height: 200,
                    color: AppColors.surfaceMuted,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.broken_image,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ),
            ],
            const Divider(height: 22),
            // แถวปุ่มโต้ตอบ: ไลก์ (สลับสถานะแล้วโหลดฟีดใหม่) และเปิดแผ่นคอมเมนต์
            // Actions
            Row(
              children: [
                _ActionButton(
                  icon: liked ? Icons.favorite : Icons.favorite_border,
                  color: liked ? AppColors.error : AppColors.textSecondary,
                  label: '${post.likeCount}',
                  onTap: () async {
                    try {
                      await ref
                          .read(communityFeedServiceProvider)
                          .setLike(post.id, liked: !liked);
                    } on FirebaseException catch (e) {
                      // permission-denied = the like state already matched
                      if (e.code == 'permission-denied') return;
                      if (!context.mounted) return;
                      _showFailure(context);
                    } catch (_) {
                      if (!context.mounted) return;
                      _showFailure(context);
                    }
                  },
                ),
                const SizedBox(width: 20),
                _ActionButton(
                  icon: Icons.mode_comment_outlined,
                  color: AppColors.textSecondary,
                  label: '${post.comments.length}',
                  onTap: () => _openComments(context, ref),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// เปิด bottom sheet แสดงคอมเมนต์ของโพสต์นี้
  void _openComments(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => _CommentSheet(post: post),
    );
  }
}

/// Owner-only actions on a post: Edit (Update) and Delete against the
/// Firestore-backed community feed.
/// เมนู 3 จุดสำหรับเจ้าของโพสต์เท่านั้น: แก้ไข (Update) และลบ (Delete)
class _PostMenu extends ConsumerWidget {
  final CommunityPost post;
  const _PostMenu({required this.post});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, color: AppColors.textMuted, size: 20),
      tooltip: 'ตัวเลือก',
      onSelected: (value) {
        if (value == 'edit') _edit(context, ref);
        if (value == 'delete') _confirmDelete(context, ref);
      },
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: 'edit',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.edit_outlined, size: 20),
            title: Text('แก้ไข'),
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading:
                Icon(Icons.delete_outline, size: 20, color: AppColors.error),
            title: Text('ลบ', style: TextStyle(color: AppColors.error)),
          ),
        ),
      ],
    );
  }

  /// เปิดกล่องโต้ตอบแก้ไขโพสต์
  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _EditPostDialog(post: post),
    );
  }

  /// ถามยืนยันก่อนลบโพสต์ ถ้ายืนยันจึงลบออกจาก Firestore (ฟีดอัปเดตเองผ่าน stream)
  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ลบโพสต์นี้?'),
        content: const Text('โพสต์นี้จะถูกลบออกจากชุมชนอย่างถาวร'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('ลบ'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(communityFeedServiceProvider).delete(post.id);
    } catch (_) {
      if (!context.mounted) return;
      _showFailure(context);
    }
  }
}

/// Dialog to edit a post's text and photo.
class _EditPostDialog extends ConsumerStatefulWidget {
  final CommunityPost post;
  const _EditPostDialog({required this.post});

  @override
  ConsumerState<_EditPostDialog> createState() => _EditPostDialogState();
}

class _EditPostDialogState extends ConsumerState<_EditPostDialog> {
  /// เริ่มต้นช่องพิมพ์ด้วยข้อความเดิมของโพสต์
  late final _controller = TextEditingController(text: widget.post.text);

  /// พาธรูปเดิมใน Storage (ตั้งเป็น null เพื่อลบรูปออก)
  late String? _remoteImage = widget.post.imagePath;

  /// พาธไฟล์รูปใหม่ที่เพิ่งเลือกในเครื่อง (ยังไม่อัปโหลด)
  String? _localImage;

  /// true ขณะกำลังบันทึกการแก้ไข
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// เลือกรูปใหม่เพื่อแทนรูปเดิม (ย่อรูปกว้างไม่เกิน 1280px, คุณภาพ 85%)
  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await pickImageCompat(
        source: source,
        maxWidth: 1280,
        imageQuality: 85,
      );
      if (file == null) return;
      setState(() => _localImage = file.path);
    } catch (e) {
      Logger().w('Pick image failed', error: e);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('เลือกรูปไม่สำเร็จ ลองใหม่อีกครั้ง')),
      );
    }
  }

  /// true เมื่อโพสต์ยังมีรูป (ทั้งรูปเดิมหรือรูปใหม่)
  bool get _hasImage => _localImage != null || _remoteImage != null;

  /// บันทึกการแก้ไขผ่าน updatePost — ถ้าไม่มีรูปเหลือ จะสั่งลบรูปเดิมด้วย removeImage
  Future<void> _save() async {
    final text = _controller.text.trim();
    if (text.isEmpty && !_hasImage) return;
    setState(() => _saving = true);
    try {
      await ref.read(communityFeedServiceProvider).updatePost(
            widget.post.id,
            text: text,
            localImagePath: _localImage,
            removeImage: !_hasImage,
          );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showFailure(context);
      return;
    }
    if (_localImage != null) {
      // overwritten at the same path: drop the cached URL
      ref.invalidate(
        storageUrlProvider(
          'post_images/${widget.post.authorId}/${widget.post.id}.jpg',
        ),
      );
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // บันทึกได้เมื่อมีข้อความหรือรูปอย่างน้อยหนึ่งอย่าง
    final canSave = _controller.text.trim().isNotEmpty || _hasImage;
    return AlertDialog(
      title: const Text('แก้ไขโพสต์'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              maxLength: 1000,
              maxLines: 5,
              minLines: 3,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'แก้ไขข้อความโพสต์...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            if (_hasImage)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: _localImage != null
                        ? Image.file(
                            File(_localImage!),
                            width: double.infinity,
                            height: 160,
                            fit: BoxFit.cover,
                          )
                        : StorageImage(
                            path: _remoteImage,
                            version:
                                widget.post.updatedAt ?? widget.post.createdAt,
                            width: double.infinity,
                            height: 160,
                            placeholder: Container(
                              height: 160,
                              color: AppColors.surfaceMuted,
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.broken_image,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: Colors.black54,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () => setState(() {
                          _localImage = null;
                          _remoteImage = null;
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('แกลเลอรี'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: const Text('ถ่ายรูป'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('ยกเลิก'),
        ),
        TextButton(
          onPressed: canSave && !_saving ? _save : null,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('บันทึก'),
        ),
      ],
    );
  }
}

/// ปุ่มโต้ตอบขนาดเล็ก (ไอคอน + ตัวเลข) ใช้กับปุ่มไลก์และคอมเมนต์
class _ActionButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  const _ActionButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: color)),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet showing a post's comments and an input to add one.
class _CommentSheet extends ConsumerStatefulWidget {
  final CommunityPost post;
  const _CommentSheet({required this.post});

  @override
  ConsumerState<_CommentSheet> createState() => _CommentSheetState();
}

/// State ของแผ่นคอมเมนต์: เก็บช่องพิมพ์และสถานะกำลังส่ง
class _CommentSheetState extends ConsumerState<_CommentSheet> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// ส่งคอมเมนต์ใหม่ (กันส่งซ้ำด้วย _sending) ฟีดอัปเดตเองผ่าน stream
  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final profile = ref.read(profileControllerProvider);
    try {
      await ref.read(communityFeedServiceProvider).addComment(
            widget.post.id,
            authorName: profile?.name ?? 'ชาวนา',
            text: text,
          );
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      _showFailure(context);
      return;
    }
    if (!mounted) return;
    _controller.clear();
    setState(() => _sending = false);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final comments = widget.post.comments;
    // เว้นที่ด้านล่างเท่าความสูงคีย์บอร์ด เพื่อไม่ให้ช่องพิมพ์ถูกบัง
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      // แผ่นที่ลากขยาย/ย่อได้ ประกอบด้วย: แถบจับ -> หัวข้อ -> รายการคอมเมนต์ -> ช่องเขียนคอมเมนต์
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        builder: (context, scrollController) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'ความคิดเห็น (${comments.length})',
              style: const TextStyle(
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
              ),
            ),
            const Divider(),
            Expanded(
              child: comments.isEmpty
                  ? const Center(
                      child: Text(
                        'ยังไม่มีความคิดเห็น มาเป็นคนแรกสิ',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: comments.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final c = comments[i];
                        return ListTile(
                          dense: true,
                          leading: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: AppColors.greenFill,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(
                              Icons.person,
                              size: 16,
                              color: AppColors.greenInk,
                            ),
                          ),
                          title: Text(
                            c.authorName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          subtitle: Text(c.text),
                          trailing: Text(
                            _relativeTime(c.createdAt),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        );
                      },
                    ),
            ),
            // ช่องเขียนความคิดเห็น + ปุ่มส่ง
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        maxLength: 500,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: 'เขียนความคิดเห็น...',
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: _sending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send, color: AppColors.primary),
                      onPressed: _send,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// แสดงเมื่อยังไม่มีโพสต์ในชุมชนเลย (อยู่ใน ListView เพื่อให้ดึงรีเฟรชได้)
class _Empty extends StatelessWidget {
  const _Empty();
  @override
  Widget build(BuildContext context) {
    return ListView(
      children: const [
        SizedBox(height: 120),
        Icon(Icons.groups_outlined, size: 64, color: AppColors.textMuted),
        SizedBox(height: 12),
        Center(
          child: Text(
            'ยังไม่มีโพสต์ในชุมชน\nกดปุ่ม "โพสต์" เพื่อแชร์เรื่องราวของคุณ',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted),
          ),
        ),
      ],
    );
  }
}

/// แจ้งเตือนเมื่อทำรายการไม่สำเร็จ (ไม่มีสิทธิ์/ไม่มีอินเทอร์เน็ต/ถูกระงับ)
void _showFailure(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('ทำรายการไม่สำเร็จ กรุณาลองใหม่')),
  );
}

/// แปลงเวลาเป็นข้อความสัมพันธ์ เช่น "เมื่อสักครู่", "5 นาทีที่แล้ว"
/// ถ้าเกิน 7 วันจะแสดงเป็นวันที่แบบไทย
String _relativeTime(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'เมื่อสักครู่';
  if (d.inMinutes < 60) return '${d.inMinutes} นาทีที่แล้ว';
  if (d.inHours < 24) return '${d.inHours} ชม.ที่แล้ว';
  if (d.inDays < 7) return '${d.inDays} วันที่แล้ว';
  return DateFormat('d MMM', 'th').format(t);
}
