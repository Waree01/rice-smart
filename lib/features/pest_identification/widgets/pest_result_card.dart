import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/pest_result.dart';
import '../../disease_detection/widgets/cloud_second_opinion.dart';

/// Result card shown after pest identification.
class PestResultCard extends StatelessWidget {
  final PestResult result;
  final VoidCallback onRetry;
  final VoidCallback onAskPasadee;

  const PestResultCard({
    super.key,
    required this.result,
    required this.onRetry,
    required this.onAskPasadee,
  });

  /// Map detection confidence to a soft pill color pair.
  /// high confidence (≥0.75) → amber/watch, low → green/safe, no detect → green.
  ({Color fill, Color ink, String label}) _severityTokens() {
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
    final tokens = _severityTokens();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                if (result.isEmpty) ...[
                  // No pest found
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline,
                        color: AppColors.greenInk,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'ไม่พบศัตรูพืช',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Spacer(),
                      _SeverityPill(tokens: tokens),
                    ],
                  ),
                ] else ...[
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

          // ── Cloud second opinion ─────────────────────────────────────────
          if (result.imagePath != null) ...[
            const SizedBox(height: 16),
            CloudSecondOpinion(
              imagePath: result.imagePath!,
              isPest: true,
            ),
          ],

          const SizedBox(height: 16),

          // ── Action buttons ───────────────────────────────────────────────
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
                  label: const Text('ถามพัสดี'),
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
