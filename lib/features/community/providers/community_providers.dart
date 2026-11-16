// ============================================================
// community_providers.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: Riverpod providers ของฟีเจอร์ชุมชน (Community) ในชั้น state/provider
// ห่อ service ฟีดโพสต์ของชาวนา (CommunityFeedService) และ service รายงานโรค/ศัตรูพืช
// (CommunityReportsService) ให้หน้าจอ community_screen / create_post_screen เรียกใช้ได้
// โดยไม่ต้องสร้าง service เอง และสั่ง invalidate เพื่อให้ฟีดโหลดใหม่
// ============================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/auth_service.dart';

import '../../../core/services/community_feed_service.dart';
import '../../../core/services/community_reports_service.dart';
import '../../../models/community_post.dart';
import '../../../models/community_report.dart';

// ส่วนที่ 1: ฟีดโพสต์สังคมของชาวนา (ข้อความ + รูป + ไลก์ + คอมเมนต์)
// ── Social feed (farmer posts) ──────────────────────────────────────────
/// Provider ของ [CommunityFeedService] — สร้างอินสแตนซ์เดียวแล้วแชร์ทั้งแอป
/// service นี้เก็บโพสต์ลงฐานข้อมูล SQLite บนเครื่อง (ทำงานแบบออฟไลน์)
final communityFeedServiceProvider =
    Provider<CommunityFeedService>((ref) => CommunityFeedService());

/// Posts shown in the community feed. Seeds demo content on first read so a
/// fresh device isn't empty.
/// [FutureProvider] ที่ดึงรายการโพสต์ทั้งหมดสำหรับแสดงในหน้าชุมชน
/// เมื่อเพิ่ม/แก้/ลบโพสต์ ให้เรียก ref.invalidate(feedPostsProvider) เพื่อโหลดฟีดใหม่
final feedPostsProvider = FutureProvider<List<CommunityPost>>((ref) async {
  final service = ref.watch(communityFeedServiceProvider);
  await service.seedDemoIfEmpty();
  return service.all();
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
