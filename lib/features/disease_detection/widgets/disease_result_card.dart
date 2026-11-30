// ============================================================
// disease_result_card.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: วิดเจ็ตการ์ดแสดงผลวินิจฉัยโรคข้าวหลังโมเดลทำงานเสร็จ: รูปที่ถ่าย, ป้ายความรุนแรง+ความมั่นใจ,
//             ชื่อโรค (ไทย/อังกฤษ), คำแนะนำ, รายละเอียด (วิเคราะห์บนเครื่องเท่านั้น ไม่ส่งรูปขึ้นคลาวด์)
//             และปุ่มถ่ายใหม่/ถามพัสดี ถูกเรียกใช้จาก DiseaseDetectionScreen
// ============================================================
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/disease_result.dart';

/// Result card shown after a successful disease inference.
///
/// เป็น StatelessWidget ล้วน ๆ รับข้อมูลและ callback จากหน้าจอแม่ (ไม่ยุ่งกับ state เอง)
class DiseaseResultCard extends StatelessWidget {
  /// ผลวินิจฉัยที่จะแสดง
  final DiseaseResult result;

  /// callback เมื่อกด "ถ่ายใหม่"
  final VoidCallback onRetry;

  /// callback เมื่อกด "ถามพัสดี" (ไปหน้าแชทพร้อมสรุปผล)
  final VoidCallback onAskPasadee;

  const DiseaseResultCard({
    super.key,
    required this.result,
    required this.onRetry,
    required this.onAskPasadee,
  });

  /// Map severity to soft fill / ink token pair.
  /// ระดับต่ำ = เขียว, กลาง = เหลืองอำพัน, สูง/วิกฤต = แดง (ใช้กับป้ายความรุนแรง)
  (Color fill, Color ink) get _severityTokens {
    switch (result.severity) {
      case DiseaseSeverity.low:
        return (AppColors.greenFill, AppColors.greenInk);
      case DiseaseSeverity.medium:
        return (AppColors.amberFill, AppColors.amberInk);
      case DiseaseSeverity.high:
      case DiseaseSeverity.critical:
        return (AppColors.redFill, AppColors.redInk);
    }
  }

  /// Normal / uncertain result body: pill, names, recommendation, details.
  /// (เนื้อหาผลปกติ/ไม่แน่ใจ)
  Widget _buildIdentified(Color pillFill, Color pillInk, String pillText) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Severity pill
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 3,
          ),
          decoration: BoxDecoration(
            color: pillFill,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            pillText,
            style: TextStyle(
              color: pillInk,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Disease name
        Text(
          result.diseaseName,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          result.diseaseNameEn,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.textMuted,
          ),
        ),

        const Divider(height: 24),

        // Recommendation row
        // (คำแนะนำสั้น ๆ จากฐานความรู้ ว่าเกษตรกรควรทำอะไร)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.tips_and_updates_outlined,
              color: AppColors.primary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                result.recommendation,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),

        // รายละเอียดเพิ่มเติม (เชื้อก่อโรค/อาการ/การป้องกัน) แสดงเมื่อมีข้อมูลเท่านั้น
        if (result.details != null) ...[
          const SizedBox(height: 16),
          Text(
            result.details!,
            style: const TextStyle(
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ],
    );
  }

  /// Out-of-scope body: the photo is not a rice leaf, so no disease, severity
  /// or confidence is shown. (รูปไม่ใช่ใบข้าว: ไม่แสดงโรค/ความรุนแรง/ความมั่นใจ)
  Widget _buildOutOfScope(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          result.recommendation,
          style: const TextStyle(
            fontSize: 15,
            height: 1.4,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  // สร้างการ์ดผล: คำนวณเปอร์เซ็นต์ความมั่นใจและสีป้ายก่อน แล้วเรียงส่วนต่าง ๆ ลงคอลัมน์
  @override
  Widget build(BuildContext context) {
    final confidencePct = (result.confidence * 100).toStringAsFixed(0);
    final outOfScope = result.isOutOfScope;
    final (pillFill, pillInk) = result.isUncertain
        ? (AppColors.amberFill, AppColors.amberInk)
        : _severityTokens;
    final pillText = result.isUncertain
        ? '● ไม่แน่ใจ'
        : '● ${result.severityLabelTh} · มั่นใจ $confidencePct%';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Captured image (or placeholder) ──────────────────────────────
          // ถ้ามีรูปให้แสดงรูปจริง ถ้าไม่มีหรือโหลดไม่ได้ให้ใช้ placeholder
          if (result.imagePath != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(result.imagePath!),
                height: 220,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _ImagePlaceholder(),
              ),
            )
          else
            _ImagePlaceholder(),

          const SizedBox(height: 16),

          // ── Flat result card ──────────────────────────────────────────────
          // กล่องผลลัพธ์หลัก: ป้ายความรุนแรง, ชื่อโรค, คำแนะนำ และรายละเอียด
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            padding: const EdgeInsets.all(16),
            child: outOfScope
                ? _buildOutOfScope(context)
                : _buildIdentified(pillFill, pillInk, pillText),
          ),

          const SizedBox(height: 16),

          // ── Action button row ─────────────────────────────────────────────
          // ปุ่มถ่ายใหม่ (ล้างผล) และถามพัสดี (ส่งต่อไปแชทบอท)
          if (outOfScope)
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

/// Placeholder shown when no captured image is available or fails to load.
///
/// ใช้กรอบสีเขียวพร้อมไอคอนใบไม้แทนรูปจริง
class _ImagePlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 220,
      decoration: BoxDecoration(
        color: AppColors.greenFill,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.eco_outlined,
        size: 64,
        color: AppColors.greenInk,
      ),
    );
  }
}
