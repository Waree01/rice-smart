// ============================================================
// dataset_edit_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: ฟอร์มเพิ่ม/แก้ไขตัวอย่างข้อมูลเทรน 1 รายการ (รูป, ชนิดโรค/ศัตรูพืช, ป้ายคลาส, บันทึกเพิ่มเติม)
// เปิดจาก dataset_screen.dart: ถ้าไม่มี existing = เพิ่มใหม่, มี existing = แก้ไข/ลบ
// บันทึกผ่าน TrainingDataService (admin_providers.dart) ลง Firestore + Storage (รายการอัปเดตเองผ่าน stream)
// ============================================================

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rice_smart/core/utils/image_picker_compat.dart';

import '../../../core/constants/canonical_labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/community_report.dart' show ReportKind;
import '../../../models/training_sample.dart';
import '../../../shared/widgets/storage_image.dart';
import '../providers/admin_providers.dart';

/// Add / edit one training example (admin). Opened from the dataset
/// screen; a null [existing] means "add new".
/// เป็น StatefulWidget เพราะมีค่าฟอร์มที่แก้ไขได้ (ชนิด, ป้าย, รูป, โน้ต, สถานะกำลังบันทึก)
class DatasetEditScreen extends ConsumerStatefulWidget {
  /// ตัวอย่างที่กำลังแก้ไข; null แปลว่าโหมดเพิ่มใหม่
  final TrainingSample? existing;
  const DatasetEditScreen({super.key, this.existing});

  @override
  ConsumerState<DatasetEditScreen> createState() => _DatasetEditScreenState();
}

/// state ของฟอร์ม: เก็บค่าที่ผู้ใช้กรอกไว้จนกว่าจะกดบันทึก
class _DatasetEditScreenState extends ConsumerState<DatasetEditScreen> {
  /// ชนิดข้อมูล: โรคข้าว หรือ ศัตรูพืช (กำหนดว่าจะแสดงป้ายชุดไหน)
  late ReportKind _kind;

  /// id ของป้ายคลาสที่เลือก (null = ยังไม่เลือก จึงยังบันทึกไม่ได้)
  String? _labelId;

  /// path ไฟล์รูปที่เพิ่งเลือกในเครื่อง (ยังไม่อัปโหลด)
  String? _imagePath;

  /// path ของรูปเดิมใน Storage (โหมดแก้ไข)
  String? _remoteImage;

  /// ตัวควบคุมช่องบันทึกเพิ่มเติม ต้อง dispose ตอนปิดหน้า
  late final TextEditingController _note;

  /// true ระหว่างบันทึก/ใช้ปิดปุ่มกันกดซ้ำ
  bool _saving = false;

  /// true เมื่อเป็นโหมดแก้ไข
  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    // โหมดแก้ไข: ใส่ค่าเดิมลงฟอร์ม; โหมดเพิ่ม: ใช้ค่าเริ่มต้น (โรคข้าว, ไม่มีป้าย)
    final e = widget.existing;
    _kind = e?.kind ?? ReportKind.disease;
    _labelId = e?.labelId;
    _remoteImage = e?.imagePath;
    _note = TextEditingController(text: e?.note ?? '');
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// เลือกรูปจากกล้องหรือคลังภาพ (ย่อความกว้างไม่เกิน 1280 px เพื่อประหยัดพื้นที่)
  Future<void> _pickImage(ImageSource source) async {
    final picked = await pickImageCompat(source: source, maxWidth: 1280);
    if (picked != null && mounted) {
      setState(() => _imagePath = picked.path);
    }
  }

  /// กดบันทึก -> เพิ่มหรืออัปเดตผ่าน TrainingDataService แล้วรีเฟรชและปิดหน้า
  Future<void> _save() async {
    // ต้องเลือกป้ายก่อนเสมอ (ปุ่มบันทึกก็ปิดไว้ถ้ายังไม่เลือก)
    if (_labelId == null) return;
    setState(() => _saving = true);
    final service = ref.read(trainingDataServiceProvider);
    // โน้ตว่างให้เก็บเป็น null ไม่ใช่สตริงว่าง
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();
    // แก้ไขแถวเดิมตาม id / หรือเพิ่มแถวใหม่
    try {
      if (_isEdit) {
        await service.update(
          widget.existing!.id,
          kind: _kind,
          labelId: _labelId,
          localImagePath: _imagePath,
          note: note,
        );
      } else {
        await service.add(
          kind: _kind,
          labelId: _labelId!,
          localImagePath: _imagePath,
          note: note,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('บันทึกไม่สำเร็จ กรุณาลองใหม่')),
      );
      return;
    }
    // รูปถูกเขียนทับที่ path เดิม: ล้างแคช URL เพื่อให้โหลดรูปใหม่
    if (_isEdit && _imagePath != null) {
      ref.invalidate(
        storageUrlProvider('training_images/${widget.existing!.id}.jpg'),
      );
    }
    if (mounted) context.pop();
  }

  /// ลบตัวอย่าง: ถามยืนยันก่อน ถ้ายืนยันจึงลบผ่าน service แล้วปิดหน้า
  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ลบข้อมูลนี้?'),
        content: const Text('ตัวอย่างนี้จะถูกลบออกจากชุดข้อมูลเทรน'),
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
      await ref.read(trainingDataServiceProvider).delete(widget.existing!.id);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ลบไม่สำเร็จ กรุณาลองใหม่')),
      );
      return;
    }
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    // ป้ายที่เลือกได้ขึ้นกับชนิดที่เลือกอยู่ (โรค/ศัตรูพืช)
    final labels = CanonicalLabels.forKind(isPest: _kind == ReportKind.pest);
    final hasImage = _imagePath != null || _remoteImage != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'แก้ไขข้อมูล' : 'เพิ่มข้อมูล'),
        backgroundColor: AppColors.adminPrimary,
        foregroundColor: Colors.white,
        actions: [
          if (_isEdit)
            IconButton(
              tooltip: 'ลบ',
              icon: const Icon(Icons.delete_outline),
              onPressed: _saving ? null : _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ส่วนรูป: แตะเพื่อเลือกรูป (มีรูปแล้วจะมีปุ่ม "เปลี่ยนรูป" เพิ่ม)
          // Image picker
          GestureDetector(
            onTap: _saving ? null : _showImageSourceSheet,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: hasImage
                  ? (_imagePath != null
                      ? Image.file(
                          File(_imagePath!),
                          height: 200,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        )
                      : StorageImage(
                          path: _remoteImage,
                          version: widget.existing?.updatedAt,
                          height: 200,
                          width: double.infinity,
                        ))
                  : Container(
                      height: 200,
                      width: double.infinity,
                      color: AppColors.surfaceMuted,
                      alignment: Alignment.center,
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_a_photo_outlined,
                            size: 40,
                            color: AppColors.textMuted,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'แตะเพื่อเพิ่มรูป',
                            style: TextStyle(color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          if (hasImage)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _saving ? null : _showImageSourceSheet,
                icon: const Icon(Icons.edit, size: 16),
                label: const Text('เปลี่ยนรูป'),
              ),
            ),
          const SizedBox(height: 16),

          // สลับชนิด โรคข้าว / ศัตรูพืช — เปลี่ยนชนิดแล้วต้องล้างป้ายเดิม เพราะชุดป้ายต่างกัน
          // Kind toggle
          const _FieldLabel('ประเภท'),
          const SizedBox(height: 8),
          SegmentedButton<ReportKind>(
            segments: const [
              ButtonSegment(
                value: ReportKind.disease,
                label: Text('โรคข้าว'),
                icon: Icon(Icons.local_florist_outlined),
              ),
              ButtonSegment(
                value: ReportKind.pest,
                label: Text('ศัตรูพืช'),
                icon: Icon(Icons.bug_report_outlined),
              ),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() {
              _kind = s.first;
              _labelId = null; // labels differ per kind
            }),
          ),
          const SizedBox(height: 20),

          // เลือกป้ายกำกับ (คลาส) ที่ถูกต้องของภาพนี้
          // Label chips
          const _FieldLabel('ป้ายกำกับ (class)'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final l in labels)
                ChoiceChip(
                  label: Text(l.nameTh),
                  selected: _labelId == l.id,
                  onSelected: (_) => setState(() => _labelId = l.id),
                ),
            ],
          ),
          const SizedBox(height: 20),

          // ช่องบันทึกเพิ่มเติม (ไม่บังคับ)
          // Note
          const _FieldLabel('บันทึกเพิ่มเติม (ไม่บังคับ)'),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'เช่น อาการที่พบ, สถานที่เก็บตัวอย่าง',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 28),

          // ปุ่มบันทึก: ปิดใช้งานถ้ายังไม่เลือกป้ายหรือกำลังบันทึก และแสดงวงโหลดระหว่างบันทึก
          ElevatedButton.icon(
            onPressed: (_labelId == null || _saving) ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(_isEdit ? 'บันทึกการแก้ไข' : 'บันทึกข้อมูล'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.adminPrimary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ],
      ),
    );
  }

  /// เปิด bottom sheet ให้เลือกว่าจะถ่ายรูปใหม่หรือเลือกจากคลังภาพ
  void _showImageSourceSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('ถ่ายรูป'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('เลือกจากคลังภาพ'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// ป้ายหัวข้อของแต่ละช่องในฟอร์ม
class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      ),
    );
  }
}
