// ============================================================
// diagnosis_history_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าประวัติการวินิจฉัยส่วนตัว แสดงผลสแกนโรค/ศัตรูพืชที่เคยทำ (ใหม่สุดก่อน) อ่านจาก
//             diagnosisHistoryProvider (history_providers.dart) ซึ่งเก็บข้อมูลในเครื่อง รองรับการล้างทั้งหมด
//             แก้ไขชื่อ/บันทึกส่วนตัว และลบรายการเดี่ยว โดยทุกครั้งที่แก้ข้อมูลจะ invalidate provider เพื่อรีเฟรช
// ============================================================
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/diagnosis_record.dart';
import '../providers/history_providers.dart';

/// Personal diagnosis history — every disease/pest scan the farmer has
/// run, newest first. Read from [diagnosisHistoryProvider].
///
/// ใช้ ConsumerWidget เพื่อ watch provider ประวัติ และแสดงตามสถานะ loading/error/data
class DiagnosisHistoryScreen extends ConsumerWidget {
  const DiagnosisHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // ติดตามรายการประวัติ (เปลี่ยนเมื่อ invalidate)
    final history = ref.watch(diagnosisHistoryProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('ประวัติการวินิจฉัย'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        actions: [
          // ปุ่มล้างประวัติ แสดงเฉพาะเมื่อมีรายการอยู่
          if (history.valueOrNull?.isNotEmpty ?? false)
            IconButton(
              tooltip: 'ล้างประวัติ',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () => _confirmClear(context, ref),
            ),
        ],
      ),
      // แสดงผลตามสถานะ: กำลังโหลด / ผิดพลาด / มีข้อมูล
      body: history.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('โหลดประวัติไม่สำเร็จ: $e')),
        data: (records) {
          // ไม่มีประวัติ -> หน้าว่างพร้อมปุ่มเริ่มวินิจฉัย ไม่งั้นแสดงเป็นลิสต์การ์ด
          if (records.isEmpty) return const _EmptyHistory();
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: records.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, i) => _HistoryCard(record: records[i]),
          );
        },
      ),
    );
  }

  /// ถามยืนยันก่อนล้างประวัติทั้งหมด ถ้าผู้ใช้ยืนยันจึงลบแล้วรีเฟรชรายการ
  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    // กล่องยืนยัน คืนค่า true เมื่อกดล้าง
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ล้างประวัติ?'),
        content: const Text('ประวัติการวินิจฉัยทั้งหมดจะถูกลบออกจากเครื่อง'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('ล้างประวัติ'),
          ),
        ],
      ),
    );
    // ผู้ใช้ยกเลิก -> ไม่ทำอะไร
    if (ok != true) return;
    await ref.read(diagnosisHistoryServiceProvider).clear();
    ref.invalidate(diagnosisHistoryProvider);
  }
}

/// การ์ดแสดงประวัติหนึ่งรายการ: รูปย่อ, ประเภท, ความมั่นใจ, ชื่อ, คำแนะนำ, บันทึก, เวลา และเมนูจัดการ
class _HistoryCard extends ConsumerWidget {
  final DiagnosisRecord record;
  const _HistoryCard({required this.record});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // ตรวจว่าไฟล์รูปยังอยู่จริง (อาจถูกลบไปแล้ว) ถ้าไม่มีใช้ไอคอนแทน
    final path = record.imagePath;
    final hasImage = path != null && File(path).existsSync();
    // แปลงความมั่นใจเป็นเปอร์เซ็นต์ ถ้า >= 75% แสดงสีเขียว ต่ำกว่านั้นสีเตือน
    final pct = (record.confidence * 100).round();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: hasImage
                  ? Image.file(
                      File(path),
                      width: 68,
                      height: 68,
                      fit: BoxFit.cover,
                    )
                  : Container(
                      width: 68,
                      height: 68,
                      color: AppColors.surfaceMuted,
                      child: Icon(
                        record.isPest
                            ? Icons.bug_report_outlined
                            : Icons.coronavirus_outlined,
                        color: AppColors.textMuted,
                        size: 30,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _KindChip(isPest: record.isPest),
                      const SizedBox(width: 8),
                      Text(
                        '$pct%',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color:
                              pct >= 75 ? AppColors.success : AppColors.warning,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    record.labelTh,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  // คำแนะนำ (ตัดที่ 2 บรรทัด)
                  if (record.recommendation.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      record.recommendation,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                  // บันทึกส่วนตัวของผู้ใช้ (ถ้ามี)
                  if ((record.note ?? '').isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.sticky_note_2_outlined,
                          size: 13,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            record.note!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                              fontStyle: FontStyle.italic,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.schedule,
                        size: 12,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _formatTime(record.detectedAt),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                      if (record.severityLabel != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          '· ${record.severityLabel}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            _CardMenu(record: record),
          ],
        ),
      ),
    );
  }

  /// แสดงเวลาแบบสัมพัทธ์ (เมื่อสักครู่/นาที/ชม./วันที่แล้ว) เกิน 7 วันแสดงเป็นวันที่แบบไทย
  static String _formatTime(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'เมื่อสักครู่';
    if (d.inMinutes < 60) return '${d.inMinutes} นาทีที่แล้ว';
    if (d.inHours < 24) return '${d.inHours} ชม.ที่แล้ว';
    if (d.inDays < 7) return '${d.inDays} วันที่แล้ว';
    return DateFormat('d MMM yyyy', 'th').format(t);
  }
}

/// Per-record actions: Edit (Update) and Delete against the SQLite table.
///
/// เปิดเมนูแก้ไข/ลบ แล้วเรียก service ที่ใช้เก็บข้อมูล จากนั้น invalidate ให้ลิสต์รีเฟรช
class _CardMenu extends ConsumerWidget {
  final DiagnosisRecord record;
  const _CardMenu({required this.record});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, color: AppColors.textMuted, size: 20),
      tooltip: 'ตัวเลือก',
      onSelected: (value) {
        if (value == 'edit') _edit(context, ref);
        if (value == 'delete') _confirmDelete(context, ref);
      },
      // รายการเมนู: แก้ไข และ ลบ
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

  /// เปิดกล่องแก้ไขชื่อโรค/แมลงและบันทึกส่วนตัว แล้วบันทึกลง service
  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    // เติมค่าปัจจุบันลงในช่องกรอก
    final labelCtrl = TextEditingController(text: record.labelTh);
    final noteCtrl = TextEditingController(text: record.note ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('แก้ไขผลวินิจฉัย'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: labelCtrl,
              decoration: const InputDecoration(
                labelText: 'ชื่อโรค/แมลง',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'บันทึกส่วนตัว',
                hintText: 'เช่น แปลงนา, วิธีที่ใช้จัดการ',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('บันทึก'),
          ),
        ],
      ),
    );
    // ผู้ใช้กดยกเลิก -> ไม่บันทึก
    if (saved != true) return;
    // ถ้าชื่อว่างให้คงชื่อเดิมไว้ ป้องกันการลบชื่อโดยไม่ตั้งใจ
    final label = labelCtrl.text.trim();
    await ref.read(diagnosisHistoryServiceProvider).update(
          record.id,
          labelTh: label.isEmpty ? record.labelTh : label,
          note: noteCtrl.text.trim(),
        );
    ref.invalidate(diagnosisHistoryProvider);
  }

  /// ถามยืนยันก่อนลบรายการเดียว จากนั้นลบและรีเฟรชลิสต์
  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ลบรายการนี้?'),
        content: Text('“${record.labelTh}” จะถูกลบออกจากประวัติ'),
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
    await ref.read(diagnosisHistoryServiceProvider).delete(record.id);
    ref.invalidate(diagnosisHistoryProvider);
  }
}

/// ป้ายประเภท: "ศัตรูพืช" (เหลือง) หรือ "โรคข้าว" (เขียว)
class _KindChip extends StatelessWidget {
  final bool isPest;
  const _KindChip({required this.isPest});

  @override
  Widget build(BuildContext context) {
    final fill = isPest ? AppColors.amberFill : AppColors.greenFill;
    final ink = isPest ? AppColors.amberInk : AppColors.greenInk;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        isPest ? 'ศัตรูพืช' : 'โรคข้าว',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
      ),
    );
  }
}

/// หน้าว่างเมื่อยังไม่มีประวัติ พร้อมปุ่มไปหน้าวินิจฉัย
class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.history,
              size: 72,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 16),
            const Text(
              'ยังไม่มีประวัติการวินิจฉัย',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            const Text(
              'เมื่อถ่ายภาพวินิจฉัยโรคหรือแมลง ผลจะถูกบันทึกไว้ที่นี่',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, height: 1.4),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => context.push('/disease-detection'),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('เริ่มวินิจฉัย'),
            ),
          ],
        ),
      ),
    );
  }
}
