// ============================================================
// pest_providers.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: Riverpod provider และ controller ของฟีเจอร์ระบุศัตรูพืช
//   เชื่อมหน้าจอ (UI) กับ PestInferenceService: สั่งวิเคราะห์รูป เก็บสถานะ loading/ผลลัพธ์/error
//   แล้วบันทึกประวัติ รายงานชุมชน และส่งเข้าคิวตรวจทานเมื่อความมั่นใจต่ำ
// ============================================================
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';

import '../../../core/services/community_reports_service.dart';
import '../../../models/community_report.dart';
import '../../../models/pest_result.dart';
import '../../admin/providers/admin_providers.dart';
import '../../community/providers/community_providers.dart';
import '../../history/providers/history_providers.dart';
import '../../profile/providers/profile_providers.dart';
import '../services/pest_inference_service.dart';

/// provider ของ service วิเคราะห์ศัตรูพืชด้วย TFLite (สร้างครั้งเดียวแล้วใช้ซ้ำ
/// เพื่อไม่ต้องโหลดโมเดลใหม่ทุกครั้ง)
final pestInferenceServiceProvider =
    Provider<PestInferenceService>((ref) => PestInferenceService());

/// ตัวควบคุมการวิเคราะห์ศัตรูพืช
///
/// state เป็น AsyncValue<PestResult?>: data(null) = ยังไม่ได้วิเคราะห์,
/// loading = กำลังวิเคราะห์, data(result) = มีผลลัพธ์, error = เกิดข้อผิดพลาด
class PestDetectionController extends StateNotifier<AsyncValue<PestResult?>> {
  PestDetectionController(this._service, this._reports, this._ref)
      : super(const AsyncValue.data(null));

  /// service ที่รันโมเดล TFLite บนเครื่อง
  final PestInferenceService _service;

  /// service ส่งรายงานการพบศัตรูพืชเข้าระบบชุมชน
  final CommunityReportsService _reports;

  /// ใช้อ่าน/refresh provider อื่น เช่น ประวัติ โปรไฟล์ และคิวตรวจทาน
  final Ref _ref;

  /// วิเคราะห์รูปที่ผู้ใช้เลือก: รันโมเดล แล้วทำงานต่อเนื่อง (บันทึกประวัติ,
  /// รายงานชุมชน, เข้าคิวตรวจทาน) ถ้าพลาดจะเก็บ error ไว้ใน state
  Future<void> analyze(String imagePath) async {
    state = const AsyncValue.loading();
    try {
      // รันโมเดลบนเครื่องแล้วแสดงผลทันที ก่อนทำงานเบื้องหลังอื่น ๆ
      final result = await _service.detect(imagePath: imagePath);
      state = AsyncValue.data(result);
      // Not a rice pest: no history, community report or admin review noise.
      // (ไม่ใช่แมลงศัตรูข้าว: ไม่บันทึก/ไม่รายงาน/ไม่ส่งแอดมิน)
      if (result.isOutOfScope) return;
      // งานต่อเนื่องหลังได้ผล: เก็บประวัติ / แจ้งชุมชน / ส่งตรวจทาน
      await _saveToHistory(result, imagePath);
      await _maybeReportToCommunity(result);
      await _maybeQueueForReview(result, imagePath);
    } catch (e, s) {
      state = AsyncValue.error(e, s);
    }
  }

  /// Persist the primary detection to the farmer's diagnosis history. A
  /// run with no detections has nothing to save.
  ///
  /// (ไทย) บันทึกผลหลักลงประวัติการวินิจฉัยของเกษตรกร แล้ว invalidate provider
  /// ประวัติเพื่อให้หน้าประวัติโหลดข้อมูลใหม่
  Future<void> _saveToHistory(PestResult result, String imagePath) async {
    final primary = result.primary;
    if (primary == null) return;
    await _ref.read(diagnosisHistoryServiceProvider).add(
          kind: ReportKind.pest,
          labelTh: primary.nameTh,
          labelEn: primary.nameEn,
          confidence: primary.confidence,
          recommendation: result.recommendation,
          imagePath: result.imagePath ?? imagePath,
          detectedAt: result.detectedAt,
        );
    _ref.invalidate(diagnosisHistoryProvider);
  }

  /// Queue low-confidence (< 75%) pest detections for human review.
  ///
  /// (ไทย) ถ้าโมเดลมั่นใจต่ำกว่า 75% ให้ส่งเข้าคิวให้เจ้าหน้าที่ตรวจทาน
  Future<void> _maybeQueueForReview(PestResult result, String imagePath) async {
    final primary = result.primary;
    if (primary == null || primary.confidence >= 0.75) return;
    await _ref.read(reviewQueueServiceProvider).enqueue(
          kind: ReportKind.pest,
          aiGuessId: primary.id,
          aiGuessTh: primary.nameTh,
          confidence: primary.confidence,
          localImagePath: imagePath,
        );
  }

  /// รายงานการพบศัตรูพืชเข้าระบบชุมชน เฉพาะผลที่มั่นใจตั้งแต่ 75% ขึ้นไป
  /// เพื่อไม่ให้ข้อมูลที่ไม่แน่ใจไปปนในแผนที่การระบาด
  Future<void> _maybeReportToCommunity(PestResult result) async {
    final primary = result.primary;
    if (primary == null || primary.confidence < 0.75) return;
    // ใช้พิกัดฟาร์มจากโปรไฟล์ ถ้าไม่มีพิกัดจะไม่ส่งรายงาน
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
        kind: ReportKind.pest,
        conditionId: primary.id,
        conditionNameTh: primary.nameTh,
        confidence: primary.confidence,
        lat: lat,
        lon: lon,
        provinceTh: profile?.provinceTh,
      ),
    );
    // clusters stream from Firestore, so no manual refresh is needed
  }

  /// ล้างผลลัพธ์เพื่อกลับไปหน้าถ่ายภาพใหม่
  void reset() => state = const AsyncValue.data(null);
}

/// provider หลักที่หน้าจอระบุศัตรูพืชใช้ watch/อ่านผลและสั่งวิเคราะห์
final pestDetectionControllerProvider =
    StateNotifierProvider<PestDetectionController, AsyncValue<PestResult?>>(
        (ref) {
  return PestDetectionController(
    ref.watch(pestInferenceServiceProvider),
    ref.watch(communityReportsServiceProvider),
    ref,
  );
});
