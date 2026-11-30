// ============================================================
// review_queue_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าคิวรอตรวจสอบของแอดมิน: รายการภาพที่ AI มั่นใจต่ำและรอคนตรวจ อ่านจาก pendingReviewProvider
// ใน admin_providers.dart กดปุ่ม "เริ่มตรวจสอบ" เพื่อไปหน้าติดป้าย (data_labeling_screen.dart)
// ใช้ AdminBottomNav เป็นแถบนำทางด้านล่าง
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/review_sample.dart';
import '../../../shared/widgets/storage_image.dart';
import '../providers/admin_providers.dart';
import '../widgets/admin_bottom_nav.dart';

/// Review queue (mockup screen 8) — images the classifier was unsure
/// about, waiting for a human label. Tapping "เริ่มตรวจสอบ" opens the
/// active-learning labeller.
/// เป็น ConsumerWidget: watch คิวที่รอตรวจแล้วแสดงตามสถานะ loading/error/data
class ReviewQueueScreen extends ConsumerWidget {
  const ReviewQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // คิวตัวอย่างที่รอตรวจ (AsyncValue)
    final pending = ref.watch(pendingReviewProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('คิวรอตรวจสอบ'),
        backgroundColor: AppColors.adminPrimary,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin'),
        ),
      ),
      // เนื้อหา: กำลังโหลด / error / ว่าง (_EmptyQueue) / มีรายการ
      body: pending.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('โหลดคิวไม่สำเร็จ: $e')),
        data: (samples) {
          if (samples.isEmpty) {
            return const _EmptyQueue();
          }
          // ส่วนหัวนับจำนวน + รายการ + ปุ่มเริ่มตรวจสอบ (ปักไว้ล่างสุด)
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'ภาพจากผู้ใช้ที่ AI ไม่มั่นใจ (${samples.length})',
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: samples.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: AppColors.border),
                  itemBuilder: (_, i) => _QueueTile(sample: samples[i]),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    // กดแล้วไปหน้าติดป้ายเพื่อไล่ตรวจทีละภาพ
                    child: ElevatedButton.icon(
                      onPressed: () => context.go('/admin/labeling'),
                      icon: const Icon(Icons.arrow_forward),
                      label: const Text('เริ่มตรวจสอบ'),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: const AdminBottomNav(current: 1),
    );
  }
}

/// แถวรายการตัวอย่าง 1 แถว: รูปย่อ, สิ่งที่ AI ทาย + ความมั่นใจ, ป้าย "รอตรวจ"
class _QueueTile extends StatelessWidget {
  final ReviewSample sample;
  const _QueueTile({required this.sample});

  @override
  Widget build(BuildContext context) {
    // สีของรูปย่อตามชนิด: ศัตรูพืช = เหลือง, โรคข้าว = เขียว
    // icon fill/ink based on sample type
    final Color thumbFill;
    final Color thumbInk;
    final IconData thumbIcon;
    if (sample.isPest) {
      thumbFill = AppColors.amberFill;
      thumbInk = AppColors.amberInk;
      thumbIcon = Icons.bug_report;
    } else {
      thumbFill = AppColors.greenFill;
      thumbInk = AppColors.greenInk;
      thumbIcon = Icons.local_florist;
    }

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      leading: _Thumb(
        sample: sample,
        fill: thumbFill,
        ink: thumbInk,
        icon: thumbIcon,
      ),
      title: Text(
        '${sample.aiGuessTh}?',
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        'มั่นใจ ${(sample.confidence * 100).round()}%',
        style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
      ),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.amberFill,
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Text(
          'รอตรวจ',
          style: TextStyle(
            color: AppColors.amberInk,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

/// รูปย่อ: ใช้รูปจาก Storage ถ้ามี ไม่งั้นแสดงกล่องสีพร้อมไอคอนตามชนิด
class _Thumb extends StatelessWidget {
  final ReviewSample sample;
  final Color fill;
  final Color ink;
  final IconData icon;
  const _Thumb({
    required this.sample,
    required this.fill,
    required this.ink,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final path = sample.imagePath;
    final fallback = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: ink, size: 20),
    );
    if (path == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: StorageImage(
        path: path,
        width: 40,
        height: 40,
        placeholder: fallback,
      ),
    );
  }
}

/// สถานะคิวว่าง: AI มั่นใจกับทุกภาพแล้ว ไม่มีอะไรให้ตรวจ
class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue();
  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.inbox_outlined,
              size: 64,
              color: AppColors.textMuted,
            ),
            SizedBox(height: 12),
            Text(
              'ไม่มีภาพรอตรวจสอบ\nAI มั่นใจกับทุกภาพล่าสุดแล้ว',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
