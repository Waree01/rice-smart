// ============================================================
// disease_providers.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: Riverpod provider และ controller (StateNotifier) ของการวินิจฉัยโรคข้าว: รับพาธรูป
//             ส่งให้ DiseaseInferenceService วิเคราะห์ แล้วจัดการผลลัพธ์ต่อ ได้แก่ บันทึกประวัติในเครื่อง,
//             รายงานเข้าชุมชนเมื่อมั่นใจสูง, และส่งเข้าคิวให้แอดมินตรวจเมื่อโมเดลไม่แน่ใจ
//             หน้าจอ DiseaseDetectionScreen จะ watch state ของ controller นี้
// ============================================================
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';

import '../../../core/services/community_reports_service.dart';
import '../../../models/community_report.dart';
import '../../../models/disease_result.dart';
import '../../admin/providers/admin_providers.dart';
import '../../community/providers/community_providers.dart';
import '../../history/providers/history_providers.dart';
import '../../profile/providers/profile_providers.dart';
import '../services/disease_inference_service.dart';

/// Shared inference service provider (singleton per ProviderScope).
///
/// สร้าง service ครั้งเดียวต่อ ProviderScope เพื่อไม่ต้องโหลดโมเดล TFLite ซ้ำทุกครั้ง
final diseaseInferenceServiceProvider =
    Provider<DiseaseInferenceService>((ref) => DiseaseInferenceService());

/// Async state for the last disease-detection run.
/// `null` = idle, `AsyncLoading` = running, `AsyncData` = result,
/// `AsyncError` = failure.
///
/// - controller นี้เป็นตัวกลางระหว่าง UI กับ service และชั้นข้อมูลอื่น ๆ (ประวัติ/ชุมชน/คิวตรวจสอบ)
class DiseaseDetectionController
    extends StateNotifier<AsyncValue<DiseaseResult?>> {
  DiseaseDetectionController(this._service, this._reports, this._ref)
      : super(const AsyncValue.data(null));

  /// service ที่ใช้รันโมเดลบนเครื่อง
  final DiseaseInferenceService _service;

  /// service สำหรับส่งรายงานโรคเข้าฟีดชุมชน
  final CommunityReportsService _reports;

  /// ใช้อ่าน/invalidate provider อื่น (ประวัติ, โปรไฟล์, คิวตรวจสอบ ฯลฯ)
  final Ref _ref;

  /// วิเคราะห์รูปที่ [imagePath] ตามขั้นตอน: ตั้งสถานะ loading -> รันโมเดล ->
  /// เก็บผลใน state -> บันทึกประวัติ -> (ถ้าเข้าเงื่อนไข) รายงานชุมชน / ส่งเข้าคิวตรวจ
  /// หากขั้นตอนใดล้มเหลวจะเก็บ error ไว้ใน state ให้ UI แสดงข้อความ
  Future<void> analyze(String imagePath) async {
    // แจ้ง UI ว่ากำลังวิเคราะห์ (แสดงตัวหมุนโหลด)
    state = const AsyncValue.loading();
    try {
      // รันโมเดล TFLite บนเครื่องเพื่อจำแนกโรค
      final result = await _service.classify(imagePath: imagePath);
      // แสดงผลทันที แล้วค่อยทำงานเบื้องหลังต่อ (บันทึก/รายงาน) เพื่อไม่ให้ผู้ใช้รอ
      state = AsyncValue.data(result);
      // Not a rice leaf: no history, community report or admin review noise.
      // (ไม่ใช่ใบข้าว: ไม่บันทึกประวัติ/ไม่รายงาน/ไม่ส่งแอดมิน)
      if (result.isOutOfScope) return;
      await _saveToHistory(result);
      await _maybeReportToCommunity(result);
      await _maybeQueueForReview(result);
    } catch (e, s) {
      state = AsyncValue.error(e, s);
    }
  }

  /// Persist every result to the farmer's personal diagnosis history so
  /// they can revisit past scans from the history screen.
  ///
  /// หลังบันทึกจะ invalidate [diagnosisHistoryProvider] เพื่อให้หน้าประวัติรีเฟรช
  Future<void> _saveToHistory(DiseaseResult result) async {
    await _ref.read(diagnosisHistoryServiceProvider).add(
          kind: ReportKind.disease,
          labelTh: result.diseaseName,
          labelEn: result.diseaseNameEn,
          confidence: result.confidence,
          recommendation: result.recommendation,
          imagePath: result.imagePath,
          severityLabel: result.severityLabelTh,
          detectedAt: result.detectedAt,
        );
    _ref.invalidate(diagnosisHistoryProvider);
  }

  /// Send detections the model was *unsure* about (< 75%) to the admin
  /// review queue, where they fuel the active-learning labelling loop.
  ///
  /// ค่า 0.75 คือเกณฑ์ "ไม่มั่นใจ" ภาพเหล่านี้มีค่าต่อการสอนโมเดลเพิ่มภายหลัง
  Future<void> _maybeQueueForReview(DiseaseResult result) async {
    if (result.confidence >= 0.75) return;
    await _ref.read(reviewQueueServiceProvider).enqueue(
          kind: ReportKind.disease,
          aiGuessId: _conditionIdFor(result),
          aiGuessTh: result.diseaseName,
          confidence: result.confidence,
          localImagePath: result.imagePath,
        );
  }

  /// Auto-share detections ≥ 75% confidence to the community feed so
  /// the outbreak clustering has data. `healthy` is never reported.
  ///
  /// ข้อมูลพิกัดมาจากโปรไฟล์ผู้ใช้ ถ้าไม่มีพิกัดจะไม่ส่งรายงาน
  Future<void> _maybeReportToCommunity(DiseaseResult result) async {
    // รายงานเฉพาะผลที่มั่นใจพอ เพื่อลดข้อมูลผิดพลาดในฟีดชุมชน
    if (result.confidence < 0.75) return;
    if (result.diseaseNameEn.toLowerCase().contains('healthy')) return;
    // ดึงตำแหน่งของเกษตรกรจากโปรไฟล์ (ใช้จัดกลุ่มพื้นที่ระบาด)
    final profile = _ref.read(profileControllerProvider);
    final lat = profile?.latitude;
    final lon = profile?.longitude;
    if (lat == null || lon == null) {
      // ไม่มีพิกัดในโปรไฟล์ → ไม่ส่งรายงานชุมชน (ห้ามเดาตำแหน่ง)
      Logger().i('Community report skipped: no profile location');
      return;
    }
    // fire-and-forget: การเขียนออฟไลน์ต้องไม่บล็อกขั้นตอนวินิจฉัย
    unawaited(
      _reports.submit(
        kind: ReportKind.disease,
        conditionId: _conditionIdFor(result),
        conditionNameTh: result.diseaseName,
        confidence: result.confidence,
        lat: lat,
        lon: lon,
        provinceTh: profile?.provinceTh,
      ),
    );
    // clusters stream from Firestore, so no manual refresh is needed
  }

  /// แปลงชื่อโรคภาษาอังกฤษเป็นรหัส (id) แบบ snake_case ที่ใช้ร่วมกับฐานความรู้/รายงานชุมชน
  String _conditionIdFor(DiseaseResult r) {
    switch (r.diseaseNameEn) {
      case 'Rice Blast':
        return 'rice_blast';
      case 'Brown Spot':
        return 'brown_spot';
      case 'Bacterial Leaf Blight':
        return 'bacterial_leaf_blight';
      case 'Tungro':
        return 'tungro';
      default:
        return r.diseaseNameEn.toLowerCase().replaceAll(' ', '_');
    }
  }

  /// ล้างผลลัพธ์กลับสู่สถานะว่าง (idle) เพื่อให้ถ่ายภาพใหม่ได้
  void reset() => state = const AsyncValue.data(null);
}

/// provider ของ [DiseaseDetectionController] ที่หน้าจอใช้ watch สถานะและเรียก analyze/reset
final diseaseDetectionControllerProvider = StateNotifierProvider<
    DiseaseDetectionController, AsyncValue<DiseaseResult?>>((ref) {
  return DiseaseDetectionController(
    ref.watch(diseaseInferenceServiceProvider),
    ref.watch(communityReportsServiceProvider),
    ref,
  );
});
