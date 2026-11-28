// ============================================================
// dataset_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าจัดการชุดข้อมูลเทรนของแอดมิน: แสดงรายการตัวอย่างที่ติดป้ายแล้วทั้งหมด พร้อมสรุปจำนวนต่อคลาส
// เพื่อดูความสมดุลของข้อมูล แตะรายการเพื่อแก้ไข หรือกดปุ่มเพิ่มข้อมูล (ไป dataset_edit_screen.dart)
// ข้อมูลมาจาก trainingSamplesProvider / trainingCountsProvider ใน admin_providers.dart
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/canonical_labels.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/training_sample.dart';
import '../../../shared/widgets/storage_image.dart';
import '../providers/admin_providers.dart';

/// Training-dataset manager (admin). Lists every labelled example with a
/// per-class balance summary, and lets the admin add / edit / delete
/// rows — the data the disease/pest classifier is trained on.
/// เป็น ConsumerWidget: อ่านรายการและจำนวนต่อคลาสจาก provider แล้วแสดงผล
class DatasetScreen extends ConsumerWidget {
  const DatasetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // รายการตัวอย่าง (AsyncValue) และจำนวนต่อคลาส (ถ้ายังโหลดไม่เสร็จใช้แผนที่ว่าง)
    final samples = ref.watch(trainingSamplesProvider);
    final counts = ref.watch(trainingCountsProvider).valueOrNull ?? const {};

    return Scaffold(
      appBar: AppBar(
        title: const Text('ชุดข้อมูลเทรน'),
        backgroundColor: AppColors.adminPrimary,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin'),
        ),
        actions: [
          IconButton(
            tooltip: 'รีเฟรช',
            icon: const Icon(Icons.refresh),
            onPressed: () => refreshAdmin(ref),
          ),
        ],
      ),
      // ปุ่มลอย "เพิ่มข้อมูล" -> ไปหน้าฟอร์มโหมดเพิ่มใหม่ (ไม่ส่ง extra)
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.adminPrimary,
        foregroundColor: Colors.white,
        onPressed: () => context.push('/admin/dataset/edit'),
        icon: const Icon(Icons.add),
        label: const Text('เพิ่มข้อมูล'),
      ),
      // เนื้อหา: กำลังโหลด / error / มีข้อมูล (ว่างให้แสดง _Empty)
      body: samples.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('โหลดข้อมูลไม่ได้: $e')),
        data: (list) {
          if (list.isEmpty) return const _Empty();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              // สรุปความสมดุลของคลาสไว้บนสุด
              _BalanceSummary(counts: counts, total: list.length),
              const SizedBox(height: 16),
              const Text(
                'ตัวอย่างทั้งหมด',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              // รายการตัวอย่างทั้งหมด: แตะแล้วส่งตัวอย่างนั้นเป็น extra ไปหน้าแก้ไข
              for (final s in list)
                _SampleCard(
                  sample: s,
                  onTap: () => context.push('/admin/dataset/edit', extra: s),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Per-class example counts, so the admin can spot imbalanced classes.
/// (หมายเหตุ) แสดงเรียงจากคลาสที่มีตัวอย่างมากไปน้อย
class _BalanceSummary extends StatelessWidget {
  final Map<String, int> counts;
  final int total;
  const _BalanceSummary({required this.counts, required this.total});

  @override
  Widget build(BuildContext context) {
    // เรียงคลาสจากจำนวนมากไปน้อย
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // หัวการ์ด: จำนวนตัวอย่างรวมและจำนวนคลาส
          Row(
            children: [
              const Icon(
                Icons.dataset_outlined,
                size: 18,
                color: AppColors.adminPrimary,
              ),
              const SizedBox(width: 6),
              Text(
                'ทั้งหมด $total ตัวอย่าง · ${entries.length} คลาส',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // chip ของแต่ละคลาส พร้อมจำนวนตัวอย่าง (แปลง id เป็นชื่อไทยด้วย CanonicalLabels)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in entries)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    '${CanonicalLabels.nameThFor(e.key)}  ${e.value}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// การ์ดตัวอย่าง 1 ใบ: รูปย่อ (หรือไอคอนถ้าไม่มีรูป), ชื่อคลาส, ชนิด · แหล่งที่มา · วันที่แก้ไข
class _SampleCard extends StatelessWidget {
  final TrainingSample sample;
  final VoidCallback onTap;
  const _SampleCard({required this.sample, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final path = sample.imagePath;
    // ถ้าไม่มีรูป/โหลดไม่ได้ ให้แสดงไอคอนตามชนิดแทน
    final fallback = Container(
      width: 52,
      height: 52,
      color: AppColors.surfaceMuted,
      child: Icon(
        sample.isPest ? Icons.bug_report : Icons.local_florist,
        color: AppColors.textMuted,
      ),
    );

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: path == null
              ? fallback
              : StorageImage(
                  path: path,
                  version: sample.updatedAt,
                  width: 52,
                  height: 52,
                  placeholder: fallback,
                ),
        ),
        title: Text(
          CanonicalLabels.nameThFor(sample.labelId),
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
        subtitle: Text(
          '${sample.isPest ? 'ศัตรูพืช' : 'โรคข้าว'} · ${_sourceTh(sample.source)} · ${DateFormat('d MMM', 'th').format(sample.updatedAt)}',
          style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
        ),
        trailing: const Icon(Icons.chevron_right, color: AppColors.textMuted),
        onTap: onTap,
      ),
    );
  }

  /// แปลงแหล่งที่มาของตัวอย่างเป็นข้อความไทย
  static String _sourceTh(TrainingSource s) => switch (s) {
        TrainingSource.manual => 'เพิ่มเอง',
        TrainingSource.review => 'จากการตรวจสอบ',
        TrainingSource.community => 'จากชุมชน',
      };
}

/// สถานะว่าง: ยังไม่มีตัวอย่างในชุดฝึก พร้อมคำแนะนำให้กดปุ่มเพิ่ม
class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.dataset_outlined, size: 56, color: AppColors.textMuted),
          SizedBox(height: 12),
          Text(
            'ยังไม่มีข้อมูลในชุดฝึก',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 15),
          ),
          SizedBox(height: 4),
          Text(
            'แตะปุ่ม "เพิ่มข้อมูล" เพื่อเริ่มสร้างชุดข้อมูล',
            style: TextStyle(color: AppColors.textMuted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
