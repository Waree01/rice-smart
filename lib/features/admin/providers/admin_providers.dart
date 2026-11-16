// ============================================================
// admin_providers.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: รวม Riverpod provider ทั้งหมดของฝั่งแอดมิน (ชั้น state/provider ของ feature admin)
// ห่อ service ใน lib/core/services/ (คิวตรวจสอบ, ผู้ใช้, การแจ้งเตือน, ข้อมูลเทรน)
// ให้หน้าจอใน admin/screens เรียกผ่าน ref.watch ได้ พร้อมฟังก์ชัน refreshAdmin ที่ล้างแคชหลังแก้ข้อมูล
// และ adminSeedProvider ที่ใส่ข้อมูลตัวอย่างให้เครื่องใหม่ที่ยังไม่มีข้อมูลเลย
// ============================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/auth_service.dart';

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
import '../../profile/providers/profile_providers.dart';

// provider ของ service แต่ละตัว: สร้างอินสแตนซ์เดียวแล้วให้ทั้งแอปใช้ร่วมกัน
// (หน้าจอไม่ต้อง new service เอง ทำให้ทดสอบ/สลับ implementation ได้ง่าย)
// ── Services ────────────────────────────────────────────────────────────
/// service จัดการคิวตัวอย่างที่ AI ไม่มั่นใจและรอแอดมินติดป้าย
final reviewQueueServiceProvider =
    Provider<ReviewQueueService>((ref) => ReviewQueueService());

/// service ดึง/แก้ไขรายชื่อผู้ใช้ (บทบาท, สถานะระงับ)
final userDirectoryServiceProvider =
    Provider<UserDirectoryService>((ref) => UserDirectoryService());

/// service ออกประกาศเตือนการระบาดให้เกษตรกร
final alertServiceProvider = Provider<AlertService>((ref) => AlertService());

/// service จัดการชุดข้อมูลเทรนโมเดล (เพิ่ม/แก้ไข/ลบ)
final trainingDataServiceProvider =
    Provider<TrainingDataService>((ref) => TrainingDataService());

// state ที่ดึงจาก service: เป็น FutureProvider จึงมี loading/error/data ให้ UI ใช้ .when ได้
// ── Derived state ───────────────────────────────────────────────────────
/// สถิติคิวตรวจสอบ (จำนวนรอตรวจ, ติดป้ายวันนี้, ความแม่นโมเดล) ใช้ในการ์ดหน้าแดชบอร์ด
final reviewStatsProvider = FutureProvider<ReviewStats>((ref) async {
  return ref.watch(reviewQueueServiceProvider).stats();
});

/// รายการตัวอย่างที่ยังรอแอดมินตรวจ ใช้ทั้งหน้าคิวและหน้าติดป้าย
final pendingReviewProvider = FutureProvider<List<ReviewSample>>((ref) async {
  return ref.watch(reviewQueueServiceProvider).pending();
});

/// รายชื่อผู้ใช้ทั้งหมดในระบบ (หน้าจัดการผู้ใช้)
final usersProvider = FutureProvider<List<AppUser>>((ref) async {
  return ref.watch(userDirectoryServiceProvider).all();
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
    FutureProvider<List<TrainingSample>>((ref) async {
  return ref.watch(trainingDataServiceProvider).all();
});

/// Example count per class id — drives the per-class balance summary.
final trainingCountsProvider = FutureProvider<Map<String, int>>((ref) async {
  return ref.watch(trainingDataServiceProvider).countsByLabel();
});

/// Invalidate everything the admin dashboard reads after a mutation.
// invalidate = ทิ้งค่าที่แคชไว้ ให้ provider โหลดใหม่ครั้งถัดไปที่มีคน watch
void refreshAdmin(WidgetRef ref) {
  ref.invalidate(reviewStatsProvider);
  ref.invalidate(pendingReviewProvider);
  ref.invalidate(usersProvider);
  ref.invalidate(activeAlertsProvider);
  ref.invalidate(outbreakClustersProvider);
  ref.invalidate(trainingSamplesProvider);
  ref.invalidate(trainingCountsProvider);
}

/// One-shot demo seeding so the admin side has data on a fresh device.
/// Idempotent — each service seeds only when its own store is empty.
final adminSeedProvider = FutureProvider<void>((ref) async {
  // เรียกแต่ละ service ตามลำดับ ให้เติมข้อมูลตัวอย่างเฉพาะ store ที่ยังว่าง
  await ref.watch(userDirectoryServiceProvider).seedIfEmpty();
  await ref.watch(reviewQueueServiceProvider).seedIfEmpty(_demoReviewSamples());
  await ref
      .watch(trainingDataServiceProvider)
      .seedIfEmpty(_demoTrainingSamples());
});

/// สร้างตัวอย่างชุดข้อมูลเทรนจำลอง 6 รายการ (โรค 5 / ศัตรูพืช 1) ไว้โชว์สรุปความสมดุลของคลาส
List<TrainingSample> _demoTrainingSamples() {
  final now = DateTime.now();
  // ฟังก์ชันย่อสร้างตัวอย่าง 1 รายการ ลงวันที่ย้อนหลัง daysAgo วัน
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

/// สร้างตัวอย่างคิวรอตรวจจำลอง: ความมั่นใจต่ำ (40-64%) เพื่อจำลองภาพที่ AI ไม่แน่ใจ
List<ReviewSample> _demoReviewSamples() {
  final now = DateTime.now();
  // ฟังก์ชันย่อสร้างตัวอย่าง 1 รายการ ลงเวลาย้อนหลัง minsAgo นาที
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
