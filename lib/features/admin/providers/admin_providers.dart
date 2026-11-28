// ============================================================
// admin_providers.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: รวม Riverpod provider ทั้งหมดของฝั่งแอดมิน (ชั้น state/provider ของ feature admin)
// ห่อ service ใน lib/core/services/ (คิวตรวจสอบ, ผู้ใช้, การแจ้งเตือน, ข้อมูลเทรน)
// ให้หน้าจอใน admin/screens เรียกผ่าน ref.watch ได้ พร้อมฟังก์ชัน refreshAdmin ที่ล้างแคชหลังแก้ข้อมูล
// ข้อมูลทั้งหมดเป็น StreamProvider จาก Firestore (ว่างเมื่อยังไม่ล็อกอิน) ไม่มีข้อมูลตัวอย่าง
// ============================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/alert_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/image_store.dart';
import '../../../core/services/review_queue_service.dart';
import '../../../core/services/training_data_service.dart';
import '../../../core/services/user_directory_service.dart';
import '../../../models/app_user.dart';
import '../../../models/outbreak_alert.dart';
import '../../../models/review_sample.dart';
import '../../../models/training_sample.dart';
import '../../community/providers/community_providers.dart';
import '../../profile/providers/profile_providers.dart';

// provider ของ service แต่ละตัว: สร้างอินสแตนซ์เดียวแล้วให้ทั้งแอปใช้ร่วมกัน
// (หน้าจอไม่ต้อง new service เอง ทำให้ทดสอบ/สลับ implementation ได้ง่าย)
// ── Services ────────────────────────────────────────────────────────────
/// service จัดการคิวตัวอย่างที่ AI ไม่มั่นใจและรอแอดมินติดป้าย
final reviewQueueServiceProvider = Provider<ReviewQueueService>(
  (ref) => ReviewQueueService(imageStore: ref.watch(imageStoreProvider)),
);

/// service ดึง/แก้ไขรายชื่อผู้ใช้ (บทบาท, สถานะระงับ)
final userDirectoryServiceProvider =
    Provider<UserDirectoryService>((ref) => UserDirectoryService());

/// service ออกประกาศเตือนการระบาดให้เกษตรกร
final alertServiceProvider = Provider<AlertService>((ref) => AlertService());

/// service จัดการชุดข้อมูลเทรนโมเดล (เพิ่ม/แก้ไข/ลบ)
final trainingDataServiceProvider = Provider<TrainingDataService>(
  (ref) => TrainingDataService(imageStore: ref.watch(imageStoreProvider)),
);

// state ที่ดึงจาก service: เป็น StreamProvider (realtime) จึงมี loading/error/data ให้ UI ใช้ .when ได้
// ทุกตัวผูกกับ authStateProvider: ยังไม่ล็อกอิน = สตรีมว่าง (ไม่ให้ค้างใน AsyncError)
// ── Derived state ───────────────────────────────────────────────────────
/// ตัวอย่างในคิวตรวจทุกสถานะ (ล่าสุด 500 รายการ) — ต้นทางของสถิติบนแดชบอร์ด
final reviewSamplesProvider =
    StreamProvider.autoDispose<List<ReviewSample>>((ref) {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return Stream.value(const <ReviewSample>[]);
  return ref.watch(reviewQueueServiceProvider).watchAll();
});

/// สถิติคิวตรวจสอบ (จำนวนรอตรวจ, ติดป้ายวันนี้, ความแม่นยำโมเดล) ใช้ในการ์ดหน้าแดชบอร์ด
final reviewStatsProvider = Provider.autoDispose<AsyncValue<ReviewStats>>(
  (ref) =>
      ref.watch(reviewSamplesProvider).whenData(ReviewQueueService.statsFrom),
);

/// รายการตัวอย่างที่ยังรอแอดมินตรวจ ใช้ทั้งหน้าคิวและหน้าติดป้าย
final pendingReviewProvider =
    StreamProvider.autoDispose<List<ReviewSample>>((ref) {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return Stream.value(const <ReviewSample>[]);
  return ref.watch(reviewQueueServiceProvider).watchPending();
});

/// รายชื่อผู้ใช้ทั้งหมดในระบบ (หน้าจัดการผู้ใช้)
final usersProvider = StreamProvider.autoDispose<List<AppUser>>((ref) {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return Stream.value(const <AppUser>[]);
  return ref.watch(userDirectoryServiceProvider).watchAll();
});

/// ประกาศเตือนการระบาดที่ยังมีผลอยู่
///
/// autoDispose + watch(authState): rebuilds per user so the Firestore stream
/// does not stay in AsyncError after sign-out / sign-in.
final activeAlertsProvider =
    StreamProvider.autoDispose<List<OutbreakAlert>>((ref) {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return Stream.value(const <OutbreakAlert>[]);
  return ref.watch(alertServiceProvider).watchActive();
});

/// Alerts relevant to THIS farmer (by profile coordinates, else province).
/// Drives the dashboard banner, bell badge and notifications inbox.
final farmerAlertsProvider = Provider<AsyncValue<List<OutbreakAlert>>>((ref) {
  final profile = ref.watch(profileControllerProvider);
  return ref.watch(activeAlertsProvider).whenData(
        (list) => AlertService.filterFor(
          list,
          lat: profile?.latitude,
          lon: profile?.longitude,
          provinceTh: profile?.provinceTh,
        ),
      );
});

/// Number of active alerts the farmer hasn't opened — drives the red
/// badge on the dashboard notification bell.
final unreadAlertCountProvider = FutureProvider<int>((ref) async {
  final list = ref.watch(farmerAlertsProvider).valueOrNull ?? const [];
  return ref.watch(alertServiceProvider).unreadCount(list);
});

/// The curated training dataset, newest first (admin dataset screen).
final trainingSamplesProvider =
    StreamProvider.autoDispose<List<TrainingSample>>((ref) {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return Stream.value(const <TrainingSample>[]);
  return ref.watch(trainingDataServiceProvider).watchAll();
});

/// Example count per class id — drives the per-class balance summary.
final trainingCountsProvider =
    Provider.autoDispose<AsyncValue<Map<String, int>>>(
  (ref) => ref
      .watch(trainingSamplesProvider)
      .whenData(TrainingDataService.countsFrom),
);

/// Re-subscribe everything the admin dashboard reads (the streams are live,
/// so this is only a manual "refresh" for the user).
// invalidate = ทิ้งค่าที่แคชไว้ ให้ provider ต่อสตรีมใหม่ครั้งถัดไปที่มีคน watch
void refreshAdmin(WidgetRef ref) {
  ref.invalidate(reviewSamplesProvider);
  ref.invalidate(pendingReviewProvider);
  ref.invalidate(usersProvider);
  ref.invalidate(activeAlertsProvider);
  ref.invalidate(outbreakClustersProvider);
  ref.invalidate(trainingSamplesProvider);
}
