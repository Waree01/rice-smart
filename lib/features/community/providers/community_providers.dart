// ============================================================
// community_providers.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: Riverpod providers ของฟีเจอร์ชุมชน (Community) ในชั้น state/provider
// ห่อ service ฟีดโพสต์ของชาวนา (CommunityFeedService) และ service รายงานโรค/ศัตรูพืช
// (CommunityReportsService) ให้หน้าจอ community_screen / create_post_screen เรียกใช้ได้
// โดยไม่ต้องสร้าง service เอง ฟีดเป็น stream จึงอัปเดตเองโดยไม่ต้อง invalidate
// ============================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/auth_service.dart';
import '../../../core/services/community_feed_service.dart';
import '../../../core/services/community_reports_service.dart';
import '../../../core/services/image_store.dart';
import '../../../models/community_post.dart';
import '../../../models/community_report.dart';

// ส่วนที่ 1: ฟีดโพสต์สังคมของชาวนา (ข้อความ + รูป + ไลก์ + คอมเมนต์)
// ── Social feed (farmer posts) ──────────────────────────────────────────
/// Provider ของ [CommunityFeedService] — สร้างอินสแตนซ์เดียวแล้วแชร์ทั้งแอป
/// service นี้เก็บโพสต์ใน Firestore (posts) และรูปใน Storage
final communityFeedServiceProvider = Provider<CommunityFeedService>(
  (ref) => CommunityFeedService(imageStore: ref.watch(imageStoreProvider)),
);

/// uid ของผู้ใช้ที่ล็อกอินอยู่ (null เมื่อยังไม่ล็อกอิน) ใช้เช็กว่าเป็นเจ้าของโพสต์หรือไม่
final currentUidProvider = Provider<String?>(
  (ref) => ref.watch(authStateProvider).valueOrNull?.uid,
);

/// Posts shown in the community feed (live from Firestore).
/// [StreamProvider] ว่างเมื่อยังไม่ล็อกอิน; ฟีดอัปเดตเองเมื่อมีโพสต์/ไลก์/คอมเมนต์ใหม่
final feedPostsProvider =
    StreamProvider.autoDispose<List<CommunityPost>>((ref) {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return Stream.value(const <CommunityPost>[]);
  return ref.watch(communityFeedServiceProvider).watch();
});

// ส่วนที่ 2: การเฝ้าระวังโรค/ศัตรูพืช (ฝั่งผู้ดูแลระบบ)
// ── Disease/pest surveillance (admin-facing) ────────────────────────────
// Detections are written to Firestore `reports`; Cloud Functions build
// `clusters`, which surface to the admin for verification.
/// Provider ของ [CommunityReportsService] — จัดเก็บรายงานการตรวจพบโรค/ศัตรูพืช
/// ที่มาจากหน้าสแกนด้วยโมเดล TFLite (เขียนขึ้น Firestore)
final communityReportsServiceProvider =
    Provider<CommunityReportsService>((ref) => CommunityReportsService());

/// กลุ่มการระบาด (outbreak cluster) แบบ realtime จาก Firestore `clusters`
/// ที่ Cloud Functions คำนวณไว้ (อ่านได้เฉพาะแอดมิน)
///
/// autoDispose + watch(authState): rebuilds per user (see activeAlertsProvider).
final outbreakClustersProvider =
    StreamProvider.autoDispose<List<OutbreakCluster>>((ref) {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return Stream.value(const <OutbreakCluster>[]);
  return ref.watch(communityReportsServiceProvider).watchClusters();
});
