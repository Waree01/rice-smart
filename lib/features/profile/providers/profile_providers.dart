// ============================================================
// profile_providers.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: Riverpod provider และ controller ของข้อมูลโปรไฟล์เกษตรกร
//   (ชื่อ จังหวัด พิกัดและขนาดแปลง ภาษา ฯลฯ) ห่อ ProfileRepository ที่เก็บใน Hive
//   ให้ทั้งแอป watch ได้ และใช้เป็นบริบทส่วนตัวให้พัสดีและการรายงานตามพิกัด
// ============================================================
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../data/profile_repository.dart';
import '../../../models/farmer_profile.dart';

/// provider ของ repository ที่อ่าน/เขียนโปรไฟล์ในที่เก็บข้อมูลในเครื่อง
final profileRepositoryProvider =
    Provider<ProfileRepository>((ref) => ProfileRepository());

/// Live profile state. Null until the first `load()` completes or a
/// value is saved. Widgets should treat `null` as "user hasn't set up a
/// profile yet" and surface the setup screen.
///
///
/// (ไทย) state คือ FarmerProfile? เปลี่ยนทุกครั้งที่บันทึก/ล้าง เพื่อให้ UI อัปเดตตาม
class ProfileController extends StateNotifier<FarmerProfile?> {
  ProfileController(this._repo) : super(null) {
    _bootstrap();
  }

  /// ตัวเข้าถึงข้อมูลโปรไฟล์ที่เก็บในเครื่อง
  final ProfileRepository _repo;

  /// โหลดโปรไฟล์ที่เคยบันทึกไว้ตอนสร้าง controller
  Future<void> _bootstrap() async {
    state = await _repo.load();
  }

  /// บันทึกโปรไฟล์ทั้งก้อนลงเครื่องแล้วอัปเดต state
  Future<void> save(FarmerProfile profile) async {
    await _repo.save(profile);
    state = profile;
  }

  /// Updates part of the current profile, preserving id. Creates a new
  /// profile with a fresh UUID if nothing exists yet.
  ///
  ///
  /// (ไทย) แก้เฉพาะฟิลด์ที่ส่งมา (ค่า null = ไม่เปลี่ยน) ถ้ายังไม่มีโปรไฟล์
  /// จะสร้างใหม่ด้วยชื่อเริ่มต้น "ชาวนา"
  Future<void> update({
    String? name,
    String? provinceTh,
    double? latitude,
    double? longitude,
    double? farmSizeRai,
    String? preferredLlm,
    String? language,
    String? role,
    bool clearLocation = false,
  }) async {
    // ใช้โปรไฟล์เดิม ถ้าไม่มีสร้างใหม่พร้อม id แบบสุ่ม (UUID v4)
    const uuid = Uuid();
    final existing =
        state ?? FarmerProfile(id: uuid.v4(), name: name ?? 'ชาวนา');
    // copyWith: คัดลอกโปรไฟล์เดิมโดยเปลี่ยนเฉพาะฟิลด์ที่ระบุ
    final updated = existing.copyWith(
      name: name,
      provinceTh: provinceTh,
      latitude: latitude,
      longitude: longitude,
      farmSizeRai: farmSizeRai,
      preferredLlm: preferredLlm,
      language: language,
      role: role,
      clearLocation: clearLocation,
    );
    await save(updated);
  }

  /// ลบข้อมูลโปรไฟล์ทั้งหมดออกจากเครื่อง (state กลับเป็น null)
  Future<void> clear() async {
    await _repo.clear();
    state = null;
  }
}

/// provider หลักของโปรไฟล์ ใช้ ref.watch เพื่อติดตาม หรือ .notifier เพื่อสั่งแก้
final profileControllerProvider =
    StateNotifierProvider<ProfileController, FarmerProfile?>((ref) {
  return ProfileController(ref.watch(profileRepositoryProvider));
});
