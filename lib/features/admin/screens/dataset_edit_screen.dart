import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/canonical_labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/community_report.dart' show ReportKind;
import '../../../models/training_sample.dart';
import '../providers/admin_providers.dart';

/// Add / edit one training example (admin). Opened from the dataset
/// screen; a null [existing] means "add new".
class DatasetEditScreen extends ConsumerStatefulWidget {
  final TrainingSample? existing;
  const DatasetEditScreen({super.key, this.existing});

  @override
  ConsumerState<DatasetEditScreen> createState() => _DatasetEditScreenState();
}

class _DatasetEditScreenState extends ConsumerState<DatasetEditScreen> {
  late ReportKind _kind;
  String? _labelId;
  String? _imagePath;
  late final TextEditingController _note;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _kind = e?.kind ?? ReportKind.disease;
    _labelId = e?.labelId;
    _imagePath = e?.imagePath;
    _note = TextEditingController(text: e?.note ?? '');
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked =
        await ImagePicker().pickImage(source: source, maxWidth: 1280);
    if (picked != null && mounted) {
      setState(() => _imagePath = picked.path);
    }
  }

  Future<void> _save() async {
    if (_labelId == null) return;
    setState(() => _saving = true);
    final service = ref.read(trainingDataServiceProvider);
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();
    if (_isEdit) {
      await service.update(
        widget.existing!.id,
        kind: _kind,
        labelId: _labelId,
        imagePath: _imagePath,
        note: note,
      );
    } else {
      await service.add(
        kind: _kind,
        labelId: _labelId!,
        imagePath: _imagePath,
        note: note,
      );
    }
    refreshAdmin(ref);
    if (mounted) context.pop();
  }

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
    await ref.read(trainingDataServiceProvider).delete(widget.existing!.id);
    refreshAdmin(ref);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final labels = CanonicalLabels.forKind(isPest: _kind == ReportKind.pest);
    final hasImage = _imagePath != null && File(_imagePath!).existsSync();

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
          // Image picker
          GestureDetector(
            onTap: _saving ? null : _showImageSourceSheet,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: hasImage
                  ? Image.file(
                      File(_imagePath!),
                      height: 200,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    )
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
