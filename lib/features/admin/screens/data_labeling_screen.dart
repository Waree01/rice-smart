// ============================================================
// data_labeling_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าติดป้ายข้อมูลแบบ active learning: ไล่ดูภาพที่ AI ไม่มั่นใจทีละภาพ แล้วแอดมินยืนยันหรือแก้ป้ายที่ถูกต้อง
// บันทึกผ่าน ReviewQueueService (ผ่าน admin_providers.dart) คู่ (ภาพ, ป้าย) ที่ได้จะไปเป็นข้อมูลเทรนรอบถัดไป
// เปิดมาจากหน้าคิวรอตรวจสอบ (review_queue_screen.dart) หรือเมนูในแดชบอร์ด
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/canonical_labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/review_sample.dart';
import '../../../shared/widgets/storage_image.dart';
import '../providers/admin_providers.dart';

/// Active-learning labeller (mockup screen 9).
///
/// Walks the admin through each pending low-confidence sample. Confirming
/// or correcting the label feeds the corrected (image, label) pair back
/// as training data for the next model revision.
/// เป็น StatefulWidget เพราะต้องจำตำแหน่งภาพปัจจุบัน/ป้ายที่เลือกระหว่างไล่คิว
class DataLabelingScreen extends ConsumerStatefulWidget {
  const DataLabelingScreen({super.key});

  @override
  ConsumerState<DataLabelingScreen> createState() => _DataLabelingScreenState();
}

/// state ของหน้าติดป้าย: โหลดคิวครั้งเดียวแล้วไล่ด้วย [_index]
class _DataLabelingScreenState extends ConsumerState<DataLabelingScreen> {
  /// คิวตัวอย่างที่รอติดป้าย (snapshot ตอนเปิดหน้า)
  List<ReviewSample> _queue = [];

  /// ตำแหน่งภาพที่กำลังดูอยู่ในคิว
  int _index = 0;

  /// จำนวนภาพทั้งหมดตอนเริ่ม ใช้แสดง "ลำดับ/ทั้งหมด" และข้อความตอนจบ
  int _total = 0;

  /// id ป้ายที่แอดมินเลือกอยู่ (เริ่มต้น = ที่ AI ทาย เพื่อให้กดยืนยันได้เร็ว)
  String? _selected;

  /// true ระหว่างโหลดคิวครั้งแรก
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// ดึงคิวที่รอตรวจจาก service แล้วรีเซ็ตตัวนับ/ป้ายเริ่มต้น
  Future<void> _load() async {
    final queue =
        await ref.read(reviewQueueServiceProvider).watchPending().first;
    // กันเรียก setState หลังหน้าถูกปิดไปแล้วระหว่างรอ await
    if (!mounted) return;
    setState(() {
      _queue = queue;
      _total = queue.length;
      _index = 0;
      _loading = false;
      _selected = queue.isEmpty ? null : queue.first.aiGuessId;
    });
  }

  /// ตัวอย่างปัจจุบัน หรือ null เมื่อไล่ครบคิวแล้ว
  ReviewSample? get _current => _index < _queue.length ? _queue[_index] : null;

  /// ไปภาพถัดไป และตั้งป้ายเริ่มต้นเป็นที่ AI ทายของภาพนั้น
  void _advance() {
    setState(() {
      _index++;
      _selected = _current?.aiGuessId;
    });
  }

  /// กดยืนยัน -> บันทึกป้ายที่เลือกผ่าน ReviewQueueService แล้วรีเฟรชข้อมูลแอดมิน
  Future<void> _confirm() async {
    final sample = _current;
    // ต้องมีทั้งภาพและป้ายที่เลือก ถึงจะบันทึกได้
    if (sample == null || _selected == null) return;
    try {
      await ref.read(reviewQueueServiceProvider).label(sample.id, _selected!);
    } catch (_) {
      _showError();
      return;
    }
    _advance();
  }

  /// กดข้าม -> ทำเครื่องหมายข้ามภาพนี้ (ไม่ติดป้าย) แล้วไปภาพถัดไป
  Future<void> _skip() async {
    final sample = _current;
    if (sample == null) return;
    try {
      await ref.read(reviewQueueServiceProvider).skip(sample.id);
    } catch (_) {
      _showError();
      return;
    }
    _advance();
  }

  /// แจ้งเตือนเมื่อบันทึกไม่สำเร็จ (เช่น ไม่มีสิทธิ์/ไม่มีอินเทอร์เน็ต)
  void _showError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('บันทึกไม่สำเร็จ กรุณาลองใหม่')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sample = _current;
    return Scaffold(
      appBar: AppBar(
        // ส่วนหัว: ปุ่มย้อนกลับแดชบอร์ด + ตัวนับ "ลำดับ/ทั้งหมด"
        title: const Text('ติดป้ายข้อมูล'),
        backgroundColor: AppColors.adminPrimary,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin'),
        ),
        actions: [
          if (sample != null)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  '${_index + 1}/$_total',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
        ],
      ),
      // เนื้อหา: กำลังโหลด / ครบทุกภาพแล้ว (_Done) / กำลังติดป้าย (_LabelingBody)
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : sample == null
              ? _Done(labeled: _total)
              : _LabelingBody(
                  sample: sample,
                  selected: _selected,
                  onSelect: (id) => setState(() => _selected = id),
                  onSkip: _skip,
                  onConfirm: _confirm,
                ),
    );
  }
}

/// เนื้อหาหลักตอนติดป้าย: ภาพ, สิ่งที่ AI ทาย, ตัวเลือกป้าย, ปุ่มข้าม/ยืนยัน
/// เป็น StatelessWidget รับค่า/callback จากหน้าแม่ทั้งหมด
class _LabelingBody extends StatelessWidget {
  final ReviewSample sample;
  final String? selected;
  final ValueChanged<String> onSelect;
  final VoidCallback onSkip;
  final VoidCallback onConfirm;

  const _LabelingBody({
    required this.sample,
    required this.selected,
    required this.onSelect,
    required this.onSkip,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    // ตัวเลือกป้าย: ใช้รายชื่อคลาสมาตรฐานตามชนิด (โรค หรือ ศัตรูพืช) ให้ตรงกับที่โมเดลรู้จัก
    final labels = CanonicalLabels.forKind(isPest: sample.isPest);
    final path = sample.imagePath;
    // ถ้าไม่มีภาพ (อัปโหลดไม่สำเร็จ) จะแสดงกล่องสีเข้มพร้อมไอคอนแทน
    final placeholder = Container(
      height: 200,
      width: double.infinity,
      color: const Color(0xFF173404),
      alignment: Alignment.center,
      child: Icon(
        sample.isPest ? Icons.bug_report : Icons.local_florist,
        size: 56,
        color: const Color(0xFFC0DD97),
      ),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ส่วนภาพตัวอย่าง
            // Image / dark placeholder
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: path == null
                  ? placeholder
                  : StorageImage(
                      path: path,
                      height: 200,
                      width: double.infinity,
                      placeholder: placeholder,
                    ),
            ),
            const SizedBox(height: 16),
            // แสดงสิ่งที่ AI ทายพร้อมความมั่นใจ (%)
            // AI guess line
            RichText(
              text: TextSpan(
                style: DefaultTextStyle.of(context).style,
                children: [
                  const TextSpan(text: 'AI ทาย: '),
                  TextSpan(
                    text:
                        '${sample.aiGuessTh} (${(sample.confidence * 100).round()}%)',
                    style: const TextStyle(
                      color: AppColors.redInk,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // ส่วนเลือกป้ายที่ถูกต้อง: chip ทุกคลาส กดเลือกได้ครั้งละหนึ่ง
            // Label section header
            const Text(
              'ป้ายที่ถูกต้อง',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final l in labels)
                  _LabelChip(
                    label: l.nameTh,
                    selected: selected == l.id,
                    onTap: () => onSelect(l.id),
                  ),
              ],
            ),
            // แถวปุ่มล่าง: ข้าม (ไม่ติดป้าย) / ยืนยัน (ปิดใช้งานถ้ายังไม่เลือกป้าย)
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onSkip,
                    icon: const Icon(Icons.close),
                    label: const Text('ข้าม'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: selected == null ? null : onConfirm,
                    icon: const Icon(Icons.check),
                    label: const Text('ยืนยัน'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// chip ป้ายหนึ่งตัว: สีเขียวเต็มเมื่อถูกเลือก ขอบเทาเมื่อไม่ถูกเลือก
class _LabelChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _LabelChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.borderStrong,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : AppColors.textPrimary,
            fontWeight: selected ? FontWeight.w500 : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}

/// หน้าจอตอนไม่เหลือภาพให้ติดป้าย (labeled = 0 คือคิวว่างตั้งแต่แรก) พร้อมปุ่มกลับแดชบอร์ด
class _Done extends StatelessWidget {
  final int labeled;
  const _Done({required this.labeled});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.task_alt, size: 72, color: AppColors.primary),
            const SizedBox(height: 16),
            Text(
              labeled == 0 ? 'ไม่มีภาพรอติดป้าย' : 'ติดป้ายครบทุกภาพแล้ว 🎉',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'ข้อมูลที่ติดป้ายจะใช้ฝึกโมเดลรุ่นถัดไป',
              style: TextStyle(color: AppColors.textMuted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => context.go('/admin'),
              child: const Text('กลับแดชบอร์ด'),
            ),
          ],
        ),
      ),
    );
  }
}
