import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/alert_service.dart';
import '../../../core/services/review_queue_service.dart';
import '../../../core/services/training_data_service.dart';
import '../../../core/services/user_directory_service.dart';
import '../../../models/app_user.dart';
import '../../../models/community_report.dart';
import '../../../models/outbreak_alert.dart';
import '../../../models/review_sample.dart';
import '../../../models/training_sample.dart';
import '../../community/providers/community_providers.dart';

// ── Services ────────────────────────────────────────────────────────────
final reviewQueueServiceProvider =
    Provider<ReviewQueueService>((ref) => ReviewQueueService());

final userDirectoryServiceProvider =
    Provider<UserDirectoryService>((ref) => UserDirectoryService());

final alertServiceProvider = Provider<AlertService>((ref) => AlertService());

final trainingDataServiceProvider =
    Provider<TrainingDataService>((ref) => TrainingDataService());

// ── Derived state ───────────────────────────────────────────────────────
final reviewStatsProvider = FutureProvider<ReviewStats>((ref) async {
  return ref.watch(reviewQueueServiceProvider).stats();
});

final pendingReviewProvider = FutureProvider<List<ReviewSample>>((ref) async {
  return ref.watch(reviewQueueServiceProvider).pending();
});

final usersProvider = FutureProvider<List<AppUser>>((ref) async {
  return ref.watch(userDirectoryServiceProvider).all();
});

final activeAlertsProvider = FutureProvider<List<OutbreakAlert>>((ref) async {
  return ref.watch(alertServiceProvider).active();
});

/// Number of active alerts the farmer hasn't opened — drives the red
/// badge on the dashboard notification bell.
final unreadAlertCountProvider = FutureProvider<int>((ref) async {
  return ref.watch(alertServiceProvider).unreadCount();
});

/// The curated training dataset, newest first (admin dataset screen).
final trainingSamplesProvider =
    FutureProvider<List<TrainingSample>>((ref) async {
  return ref.watch(trainingDataServiceProvider).all();
});

/// Example count per class id — drives the per-class balance summary.
final trainingCountsProvider = FutureProvider<Map<String, int>>((ref) async {
  return ref.watch(trainingDataServiceProvider).countsByLabel();
});

/// Invalidate everything the admin dashboard reads after a mutation.
void refreshAdmin(WidgetRef ref) {
  ref.invalidate(reviewStatsProvider);
  ref.invalidate(pendingReviewProvider);
  ref.invalidate(usersProvider);
  ref.invalidate(activeAlertsProvider);
  ref.invalidate(outbreakClustersProvider);
  ref.invalidate(recentReportsProvider);
  ref.invalidate(trainingSamplesProvider);
  ref.invalidate(trainingCountsProvider);
}

/// One-shot demo seeding so the admin side has data on a fresh device.
/// Idempotent — each service seeds only when its own store is empty.
final adminSeedProvider = FutureProvider<void>((ref) async {
  await ref.watch(communityReportsServiceProvider).seedDemoIfEmpty();
  await ref.watch(userDirectoryServiceProvider).seedIfEmpty();
  await ref.watch(reviewQueueServiceProvider).seedIfEmpty(_demoReviewSamples());
  await ref.watch(trainingDataServiceProvider).seedIfEmpty(_demoTrainingSamples());
});

List<TrainingSample> _demoTrainingSamples() {
  final now = DateTime.now();
  TrainingSample t(String id, ReportKind kind, String labelId, int daysAgo) =>
      TrainingSample(
        id: id,
        kind: kind,
        labelId: labelId,
        source: TrainingSource.manual,
        createdAt: now.subtract(Duration(days: daysAgo)),
        updatedAt: now.subtract(Duration(days: daysAgo)),
      );

  return [
    t('tr_1', ReportKind.disease, 'rice_blast', 6),
    t('tr_2', ReportKind.disease, 'rice_blast', 5),
    t('tr_3', ReportKind.disease, 'brown_spot', 4),
    t('tr_4', ReportKind.disease, 'bacterial_leaf_blight', 3),
    t('tr_5', ReportKind.disease, 'healthy', 2),
    t('tr_6', ReportKind.pest, 'brown_planthopper', 1),
  ];
}

List<ReviewSample> _demoReviewSamples() {
  final now = DateTime.now();
  ReviewSample s(
    String id,
    ReportKind kind,
    String aiId,
    String aiTh,
    double conf,
    int minsAgo,
  ) =>
      ReviewSample(
        id: id,
        kind: kind,
        aiGuessId: aiId,
        aiGuessTh: aiTh,
        confidence: conf,
        createdAt: now.subtract(Duration(minutes: minsAgo)),
      );

  return [
    s('rv_1', ReportKind.disease, 'rice_blast', 'โรคไหม้ข้าว', 0.61, 30),
    s(
      'rv_2',
      ReportKind.pest,
      'brown_planthopper',
      'เพลี้ยกระโดดสีน้ำตาล',
      0.58,
      90,
    ),
    s('rv_3', ReportKind.disease, 'brown_spot', 'ใบจุดสีน้ำตาล', 0.64, 150),
    s('rv_4', ReportKind.disease, 'healthy', 'ไม่ชัดเจน', 0.40, 240),
  ];
}
