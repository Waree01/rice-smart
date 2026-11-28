// ============================================================
// create_post_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าจอสร้างโพสต์ใหม่ในชุมชนชาวนา (ข้อความ + รูปภาพแบบไม่บังคับ)
// เลือกรูปจากแกลเลอรีหรือกล้องด้วย image_picker แล้วบันทึกผ่าน CommunityFeedService
// ฟีดใน community_screen.dart เป็น stream จาก Firestore จึงแสดงโพสต์ใหม่เองโดยไม่ต้อง invalidate
// ============================================================

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rice_smart/core/utils/image_picker_compat.dart';

import '../../../core/theme/app_colors.dart';
import '../../profile/providers/profile_providers.dart';
import '../providers/community_providers.dart';

/// Compose a new community post — free text plus an optional photo.
/// ใช้ ConsumerStatefulWidget เพราะต้องเก็บ state ของช่องข้อความ/รูป และอ่าน Riverpod provider
class CreatePostScreen extends ConsumerStatefulWidget {
  const CreatePostScreen({super.key});

  @override
  ConsumerState<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends ConsumerState<CreatePostScreen> {
  /// ตัวควบคุมช่องพิมพ์ข้อความโพสต์
  final _controller = TextEditingController();

  /// พาธไฟล์รูปที่เลือกไว้ (null = ยังไม่แนบรูป)
  String? _imagePath;

  /// true ขณะกำลังบันทึกโพสต์ ใช้ปิดปุ่มกันกดซ้ำและโชว์ตัวหมุน
  bool _posting = false;

  /// คืนทรัพยากรของ TextEditingController
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// เลือกรูปจากแหล่งที่ระบุ (แกลเลอรี/กล้อง) โดยย่อรูปกว้างไม่เกิน 1280px และบีบอัดคุณภาพ 85%
  /// (ก่อนอัปโหลดจะถูกย่อ/บีบอัดเป็น JPEG อีกครั้ง)
  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await pickImageCompat(
        source: source,
        maxWidth: 1280,
        imageQuality: 85,
      );
      if (file == null) return;
      setState(() => _imagePath = file.path);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('เลือกรูปไม่สำเร็จ ลองใหม่อีกครั้ง')),
      );
    }
  }

  /// บันทึกโพสต์: ต้องมีข้อความหรือรูปอย่างน้อยหนึ่งอย่าง
  /// ดึงชื่อ/จังหวัดผู้เขียนจากโปรไฟล์ (ถ้ายังไม่มีใช้ค่าเริ่มต้น 'ชาวนา') แล้วปิดหน้าจอเมื่อเสร็จ
  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty && _imagePath == null) return;
    setState(() => _posting = true);
    final profile = ref.read(profileControllerProvider);
    try {
      // authorId ใส่โดย service จาก uid ของบัญชีที่ล็อกอิน
      await ref.read(communityFeedServiceProvider).submit(
            authorName: profile?.name ?? 'ชาวนา',
            provinceTh: profile?.provinceTh,
            text: text,
            localImagePath: _imagePath,
          );
    } catch (_) {
      if (!mounted) return;
      setState(() => _posting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('โพสต์ไม่สำเร็จ กรุณาลองใหม่')),
      );
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // โพสต์ได้เมื่อมีข้อความหรือรูปอย่างน้อยหนึ่งอย่าง
    final canPost = _controller.text.trim().isNotEmpty || _imagePath != null;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('สร้างโพสต์'),
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        // ปุ่ม "โพสต์" บน AppBar (ปิดเมื่อยังไม่มีเนื้อหา หรือกำลังโพสต์อยู่)
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: canPost && !_posting ? _submit : null,
              child: _posting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'โพสต์',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
            ),
          ),
        ],
      ),
      // เนื้อหาหน้าจอ: ช่องพิมพ์ -> รูปตัวอย่าง -> ปุ่มเลือกรูป
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ช่องพิมพ์ข้อความโพสต์ — setState ทุกครั้งที่พิมพ์เพื่ออัปเดตสถานะปุ่มโพสต์
          TextField(
            controller: _controller,
            maxLength: 1000,
            maxLines: 6,
            minLines: 4,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'แชร์เรื่องราว เคล็ดลับ หรือคำถามกับชาวนาคนอื่น...',
            ),
          ),
          const SizedBox(height: 16),
          // แสดงรูปตัวอย่างพร้อมปุ่มกากบาทมุมขวาบนสำหรับลบรูปที่แนบ
          if (_imagePath != null)
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(
                    File(_imagePath!),
                    width: double.infinity,
                    height: 220,
                    fit: BoxFit.cover,
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => setState(() => _imagePath = null),
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 12),
          // ปุ่มเลือกรูป 2 แบบ: จากแกลเลอรี และถ่ายรูปใหม่
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('แกลเลอรี'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickImage(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('ถ่ายรูป'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
