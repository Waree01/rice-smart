import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/community_feed_service.dart';
import '../../../core/services/community_reports_service.dart';
import '../../../models/community_post.dart';
import '../../../models/community_report.dart';

// ── Social feed (farmer posts) ──────────────────────────────────────────
final communityFeedServiceProvider =
    Provider<CommunityFeedService>((ref) => CommunityFeedService());

/// Posts shown in the community feed. Seeds demo content on first read so a
/// fresh device isn't empty.
final feedPostsProvider = FutureProvider<List<CommunityPost>>((ref) async {
  final service = ref.watch(communityFeedServiceProvider);
  await service.seedDemoIfEmpty();
  return service.all();
});

// ── Disease/pest surveillance (admin-facing) ────────────────────────────
// Detections still flow into this store; outbreak clusters surface to the
// admin for verification rather than to farmers directly.
final communityReportsServiceProvider =
    Provider<CommunityReportsService>((ref) => CommunityReportsService());

final recentReportsProvider =
    FutureProvider<List<CommunityReport>>((ref) async {
  return ref.watch(communityReportsServiceProvider).all();
});

final outbreakClustersProvider =
    FutureProvider<List<OutbreakCluster>>((ref) async {
  return ref.watch(communityReportsServiceProvider).detectOutbreaks();
});
