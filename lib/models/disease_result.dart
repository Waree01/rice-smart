// ============================================================
// models/disease_result.dart
// ------------------------------------------------------------
// โมเดลผลลัพธ์จากตัวจำแนกโรคข้าว (DiseaseResult) และระดับความรุนแรง (DiseaseSeverity)
// มีตัวช่วยแปลงระดับเป็นสีและข้อความภาษาไทย ใช้ในหน้าตรวจโรคและหน้าผลลัพธ์
// ============================================================

import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Severity band returned by the disease classifier.
///
/// (ภาษาไทย) ระดับความรุนแรงของโรค: เล็กน้อย, ปานกลาง, รุนแรง, วิกฤต
enum DiseaseSeverity { low, medium, high, critical }

/// Outcome class of an inference.
///
/// (ภาษาไทย) identified = ระบุได้, uncertain = ไม่แน่ใจ, outOfScope = รูปไม่ใช่ใบข้าว
enum DiseaseResultStatus { identified, uncertain, outOfScope }

/// Classifier output for a single image inference.
///
/// (ภาษาไทย) ผลการวิเคราะห์ภาพใบข้าวหนึ่งภาพ: ชื่อโรค ความมั่นใจ ความรุนแรง และคำแนะนำ
class DiseaseResult {
  /// Localized Thai disease name, e.g. "โรคไหม้".
  final String diseaseName;

  /// English common name, e.g. "Rice Blast".
  final String diseaseNameEn;

  /// Model confidence in [0.0, 1.0].
  final double confidence;

  final DiseaseSeverity severity;

  /// Whether the model identified a disease, was unsure, or the photo is not
  /// a rice leaf at all. (สถานะผลลัพธ์)
  final DiseaseResultStatus status;

  /// Short treatment recommendation (Thai).
  final String recommendation;

  /// Longer explanation drawn from the knowledge base.
  final String? details;

  /// Local path to the captured image.
  final String? imagePath;

  /// Wall-clock timestamp of the inference.
  final DateTime detectedAt;

  const DiseaseResult({
    required this.diseaseName,
    required this.diseaseNameEn,
    required this.confidence,
    required this.severity,
    required this.recommendation,
    required this.detectedAt,
    this.details,
    this.imagePath,
    this.status = DiseaseResultStatus.identified,
  });

  /// True when the model could not commit to a disease.
  bool get isUncertain => status == DiseaseResultStatus.uncertain;

  /// True when the photo was judged not to be a rice leaf.
  bool get isOutOfScope => status == DiseaseResultStatus.outOfScope;

  /// Colour token for the severity badge.
  // แปลงระดับความรุนแรงเป็นสีจาก AppColors
  Color get severityColor {
    switch (severity) {
      case DiseaseSeverity.low:
        return AppColors.diseaseLow;
      case DiseaseSeverity.medium:
        return AppColors.diseaseMedium;
      case DiseaseSeverity.high:
        return AppColors.diseaseHigh;
      case DiseaseSeverity.critical:
        return AppColors.diseaseCritical;
    }
  }

  /// Thai label for the severity band.
  // แปลงระดับความรุนแรงเป็นข้อความภาษาไทย
  String get severityLabelTh {
    switch (severity) {
      case DiseaseSeverity.low:
        return 'ระดับเล็กน้อย';
      case DiseaseSeverity.medium:
        return 'ระดับปานกลาง';
      case DiseaseSeverity.high:
        return 'ระดับรุนแรง';
      case DiseaseSeverity.critical:
        return 'ระดับวิกฤต';
    }
  }
}
