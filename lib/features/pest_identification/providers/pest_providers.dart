import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/community_reports_service.dart';
import '../../../models/community_report.dart';
import '../../../models/pest_result.dart';
import '../../admin/providers/admin_providers.dart';
import '../../community/providers/community_providers.dart';
import '../../history/providers/history_providers.dart';
import '../../profile/providers/profile_providers.dart';
import '../services/pest_inference_service.dart';

final pestInferenceServiceProvider =
    Provider<PestInferenceService>((ref) => PestInferenceService());

class PestDetectionController extends StateNotifier<AsyncValue<PestResult?>> {
  PestDetectionController(this._service, this._reports, this._ref)
      : super(const AsyncValue.data(null));

  final PestInferenceService _service;
  final CommunityReportsService _reports;
  final Ref _ref;

  Future<void> analyze(String imagePath) async {
    state = const AsyncValue.loading();
    try {
      final result = await _service.detect(imagePath: imagePath);
      state = AsyncValue.data(result);
      await _saveToHistory(result, imagePath);
      await _maybeReportToCommunity(result);
      await _maybeQueueForReview(result, imagePath);
    } catch (e, s) {
      state = AsyncValue.error(e, s);
    }
  }

  /// Persist the primary detection to the farmer's diagnosis history. A
  /// run with no detections has nothing to save.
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
  Future<void> _maybeQueueForReview(PestResult result, String imagePath) async {
    final primary = result.primary;
    if (primary == null || primary.confidence >= 0.75) return;
    await _ref.read(reviewQueueServiceProvider).enqueue(
          kind: ReportKind.pest,
          aiGuessId: primary.id,
          aiGuessTh: primary.nameTh,
          confidence: primary.confidence,
          imagePath: imagePath,
        );
  }

  Future<void> _maybeReportToCommunity(PestResult result) async {
    final primary = result.primary;
    if (primary == null || primary.confidence < 0.75) return;
    final profile = _ref.read(profileControllerProvider);
    final lat = profile?.latitude ?? 17.006;
    final lon = profile?.longitude ?? 99.823;
    await _reports.submit(
      kind: ReportKind.pest,
      conditionId: primary.id,
      conditionNameTh: primary.nameTh,
      confidence: primary.confidence,
      lat: lat,
      lon: lon,
      provinceTh: profile?.provinceTh,
    );
    _ref.invalidate(recentReportsProvider);
    _ref.invalidate(outbreakClustersProvider);
  }


  void reset() => state = const AsyncValue.data(null);
}

final pestDetectionControllerProvider =
    StateNotifierProvider<PestDetectionController, AsyncValue<PestResult?>>(
        (ref) {
  return PestDetectionController(
    ref.watch(pestInferenceServiceProvider),
    ref.watch(communityReportsServiceProvider),
    ref,
  );
});
