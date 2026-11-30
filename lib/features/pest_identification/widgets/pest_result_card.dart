// ============================================================
// pest_result_card.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: Widget การ์ดแสดงผลระบุศัตรูพืช: รูปที่ถ่าย ชื่อไทย/อังกฤษ ค่าความมั่นใจ
//   ป้ายระดับ (ปลอดภัย/เฝ้าระวัง) และคำแนะนำ (วิเคราะห์บนเครื่องเท่านั้น)
//   พร้อมปุ่มถ่ายใหม่และปุ่มถามพัสดี ใช้โดย pest_identification_screen.dart
// ============================================================
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/pest_result.dart';

/// Result card shown after pest identification.
///
///
/// (ไทย) เป็น widget ที่รับข้อมูลอย่างเดียว (stateless) การกระทำต่าง ๆ ส่งกลับ
/// ผ่าน callback [onRetry] และ [onAskPasadee]
class PestResultCard extends StatelessWidget {
  /// ผลการวิเคราะห์ที่จะแสดง
  final PestResult result;

  /// เรียกเมื่อกด "ถ่ายใหม่"
  final VoidCallback onRetry;

  /// เรียกเมื่อกด "ถามพัสดี"
  final VoidCallback onAskPasadee;

  const PestResultCard({
    super.key,
    required this.result,
    required this.onRetry,
    required this.onAskPasadee,
  });

  /// Map detection confidence to a soft pill color pair.
  /// high confidence (≥0.75) → amber/watch, low → green/safe, no detect → green.
  ///
  /// (ไทย) เลือกสีและข้อความของป้ายระดับตามความมั่นใจ: ไม่พบ = ปลอดภัย (เขียว),
  /// มั่นใจ >= 75% = เฝ้าระวัง (เหลือง), ต่ำกว่านั้น = ต่ำ (เขียว)
  ({Color fill, Color ink, String label}) _severityTokens() {
    if (result.isUncertain) {
      // (ไทย) โมเดลไม่แน่ใจ (รูปอาจไม่ใช่แมลง/ยังเห็นไม่ชัด) ห้ามบอกว่า "ปลอดภัย"
      return (
        fill: AppColors.amberFill,
        ink: AppColors.amberInk,
        label: '● ไม่แน่ใจ',
      );
    }
    if (result.isEmpty) {
      return (
        fill: AppColors.greenFill,
        ink: AppColors.greenInk,
        label: '● ปลอดภัย',
      );
    }
    final conf = result.primary!.confidence;
    if (conf >= 0.75) {
      return (
        fill: AppColors.amberFill,
        ink: AppColors.amberInk,
        label: '● เฝ้าระวัง · มั่นใจ ${(conf * 100).toStringAsFixed(0)}%',
      );
    }
    return (
      fill: AppColors.greenFill,
      ink: AppColors.greenInk,
      label: '● ต่ำ · มั่นใจ ${(conf * 100).toStringAsFixed(0)}%',
    );
  }

  @override
  Widget build(BuildContext context) {
    // คำนวณสี/ป้ายครั้งเดียวแล้วใช้ในทุกส่วนของการ์ด
    final tokens = _severityTokens();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // รูปที่ผู้ใช้ถ่าย (ถ้าโหลดไม่ได้หรือไม่มี ใช้ภาพแทน)
          // ── Image / placeholder ──────────────────────────────────────────
          if (result.imagePath != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(result.imagePath!),
                height: 220,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const _ImagePlaceholder(height: 220),
              ),
            )
          else
            const _ImagePlaceholder(height: 220),

          const SizedBox(height: 16),

          // กล่องผลลัพธ์หลัก: รายการที่พบ + คำแนะนำ
          // ── Flat result card ─────────────────────────────────────────────
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (result.isOutOfScope)
                  // (ไทย) รูปไม่ใช่แมลงศัตรูข้าว: ไม่แสดงป้ายปลอดภัย
                  Row(
                    children: [
                      const Icon(
                        Icons.image_not_supported_outlined,
                        color: AppColors.amberInk,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'ไม่สามารถระบุได้',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                      ),
                    ],
                  )
                else if (result.isEmpty) ...[
                  // (ไทย) กรณีไม่พบศัตรูพืช
                  // No pest found
                  Row(
                    children: [
                      Icon(
                        result.isUncertain
                            ? Icons.help_outline
                            : Icons.check_circle_outline,
                        color: result.isUncertain
                            ? AppColors.amberInk
                            : AppColors.greenInk,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        result.isUncertain
                            ? 'ไม่พบศัตรูพืชชัดเจน'
                            : 'ไม่พบศัตรูพืช',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Spacer(),
                      _SeverityPill(tokens: tokens),
                    ],
                  ),
                ] else ...[
                  // (ไทย) แถวหัวข้อ แสดงจำนวนที่พบและป้ายระดับ
                  // Header row: count + severity pill
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          'พบศัตรูพืช ${result.detections.length} รายการ',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                      ),
                      _SeverityPill(tokens: tokens),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // (ไทย) แสดงแต่ละรายการ: ชื่อไทย ชื่ออังกฤษ และเปอร์เซ็นต์ความมั่นใจ
                  // Detection rows
                  ...result.detections.map((d) {
                    final pct = (d.confidence * 100).toStringAsFixed(1);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.bug_report,
                            color: AppColors.amberInk,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  d.nameTh,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  d.nameEn,
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '$pct%',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],

                const Divider(height: 24),

                // (ไทย) ข้อความแนะนำการจัดการ
                // Recommendation row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.tips_and_updates_outlined,
                      color: AppColors.amberInk,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        result.recommendation,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.45,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // (ไทย) ปุ่มถ่ายใหม่ และปุ่มส่งต่อไปถามพัสดี
          // ── Action buttons ───────────────────────────────────────────────
          if (result.isOutOfScope)
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('ถ่ายใหม่'),
            )
          else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('ถ่ายใหม่'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: onAskPasadee,
                    icon: const Icon(Icons.chat_outlined),
                    label: const Text('ถามน้องข้าวหอม'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Amber-fill bug icon placeholder for missing/errored images.
///
///
/// (ไทย) ภาพแทนเมื่อไม่มีรูปหรือไฟล์รูปเสีย
class _ImagePlaceholder extends StatelessWidget {
  final double height;
  const _ImagePlaceholder({required this.height});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.amberFill,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.bug_report,
        size: 64,
        color: AppColors.amberInk,
      ),
    );
  }
}

/// Small severity chip — soft fill + matching ink, radius 20.
///
///
/// (ไทย) ป้ายสีกลมมนแสดงระดับความเสี่ยง/ความมั่นใจ
class _SeverityPill extends StatelessWidget {
  final ({Color fill, Color ink, String label}) tokens;
  const _SeverityPill({required this.tokens});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tokens.fill,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        tokens.label,
        style: TextStyle(
          color: tokens.ink,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
