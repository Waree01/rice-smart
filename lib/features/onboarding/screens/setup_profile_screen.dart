// ============================================================
// setup_profile_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าตั้งค่าโปรไฟล์ขั้นสุดท้ายของ onboarding (ชื่อที่แสดง + จังหวัด)
// ดึงชื่อที่กรอกตอนสมัครมาเติมให้ แล้วบันทึกผ่าน profileControllerProvider (Riverpod, ชั้น features/profile)
// จากนั้นตั้งค่า onboardingKey ใน SharedPreferences เพื่อไม่ให้ router พากลับมาหน้านี้อีก
// และนำทางไปหน้าแรกด้วย go_router
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/location_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../profile/providers/profile_providers.dart';

/// Display-name + province setup (mockup screen 2).
///
/// Saves a [FarmerProfile] and flips the `onboarding_complete` flag so
/// the dashboard stops redirecting here. Province is optional.
///
/// วิดเจ็ตหน้าตั้งชื่อ/จังหวัด ใช้ ConsumerStatefulWidget เพื่ออ่านโปรไฟล์เดิมจาก Riverpod.
class SetupProfileScreen extends ConsumerStatefulWidget {
  const SetupProfileScreen({super.key});

  @override
  ConsumerState<SetupProfileScreen> createState() => _SetupProfileScreenState();
}

/// State ของหน้านี้ เก็บ controller ของช่องกรอกและสถานะกำลังบันทึก.
class _SetupProfileScreenState extends ConsumerState<SetupProfileScreen> {
  /// ช่องกรอกชื่อผู้ใช้งาน (บังคับกรอก).
  final _nameCtrl = TextEditingController();

  /// ช่องกรอกจังหวัด (ไม่บังคับ).
  final _provinceCtrl = TextEditingController();

  /// true ระหว่างบันทึกโปรไฟล์ ใช้ปิดปุ่มและแสดงวงโหลด.
  bool _saving = false;

  /// พิกัดจาก GPS (ถ้าผู้ใช้กดปุ่ม) เก็บในเครื่อง ส่งขึ้นเซิร์ฟเวอร์เฉพาะ geohash.
  double? _lat;
  double? _lon;

  /// true ระหว่างอ่านตำแหน่ง.
  bool _locating = false;

  /// อ่านตำแหน่งปัจจุบันด้วย LocationService.
  Future<void> _useCurrentLocation() async {
    setState(() => _locating = true);
    final r = await LocationService().getCurrent();
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (r.isOk) {
        _lat = r.lat;
        _lon = r.lon;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(r.isOk ? 'ได้ตำแหน่งปัจจุบันแล้ว' : r.error!)),
    );
  }

  // เติมค่าเริ่มต้นจากโปรไฟล์ที่มีอยู่แล้ว (ถ้ามี)
  @override
  void initState() {
    super.initState();
    // Prefill from the name captured during sign-up so the flow continues
    // seamlessly; the user can still edit it here.
    final existing = ref.read(profileControllerProvider);
    if (existing != null && existing.name.isNotEmpty) {
      _nameCtrl.text = existing.name;
      _provinceCtrl.text = existing.provinceTh ?? '';
    }
  }

  // คืนทรัพยากรของ controller ทั้งสองช่อง
  @override
  void dispose() {
    _nameCtrl.dispose();
    _provinceCtrl.dispose();
    super.dispose();
  }

  /// กดปุ่ม "เริ่มใช้งาน": ตรวจชื่อ → บันทึกโปรไฟล์ → จด onboarding เสร็จ → ไปหน้าแรก.
  Future<void> _finish() async {
    // ชื่อว่างไม่ได้ ต้องแจ้งเตือนก่อน
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณาตั้งชื่อผู้ใช้งานก่อนครับ')),
      );
      return;
    }
    setState(() => _saving = true);
    // จังหวัดว่างให้เก็บเป็น null เพราะเป็นข้อมูลที่ไม่บังคับ
    final province = _provinceCtrl.text.trim();
    // Province picked manually (no GPS): drop any stale coordinates.
    final provinceChanged = _lat == null &&
        province.isNotEmpty &&
        province != (ref.read(profileControllerProvider)?.provinceTh ?? '');
    await ref.read(profileControllerProvider.notifier).update(
          name: name,
          provinceTh: province.isEmpty ? null : province,
          latitude: _lat,
          longitude: _lon,
          clearLocation: provinceChanged,
        );
    // Sync to Firestore (geohash only). A failure must not block onboarding.
    try {
      final auth = ref.read(authServiceProvider);
      if (_lat != null && _lon != null) {
        await auth
            .syncProfileLocation(
              lat: _lat!,
              lon: _lon!,
              provinceTh: province.isEmpty ? null : province,
            )
            .timeout(const Duration(seconds: 8));
      } else if (provinceChanged) {
        await auth.syncProvince(province).timeout(const Duration(seconds: 8));
      }
    } catch (e, st) {
      // Offline: the queued Firestore write completes later.
      Logger().w('Profile location sync failed', error: e, stackTrace: st);
    }
    // บันทึกแฟลกว่าผ่าน onboarding แล้ว เพื่อให้ router หยุด redirect มาหน้านี้
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.onboardingKey, true);
    if (!mounted) return;
    // ไปหน้าแรกของแอป
    context.go('/');
  }

  // โครงหน้า: AppBar + คอลัมน์ฟอร์ม โดยมีปุ่มยืนยันอยู่ล่างสุด (ดันด้วย Spacer)
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ตั้งชื่อผู้ใช้งาน'),
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              // Avatar tile — round with tealFill background and tealInk icon.
              Center(
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: const BoxDecoration(
                    color: AppColors.tealFill,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.person_outline,
                    size: 40,
                    color: AppColors.tealInk,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                // ข้อความอธิบายใต้ไอคอน
                'ตั้งชื่อที่จะแสดงในแอป\nเปลี่ยนภายหลังได้',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textMuted,
                  height: 1.5,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                // ช่องกรอกชื่อผู้ใช้งาน
                'ชื่อผู้ใช้งาน',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _nameCtrl,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  hintText: 'เช่น ลุงสมชาย ชาวนา',
                  prefixIcon:
                      Icon(Icons.person_outline, color: AppColors.primary),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                // ช่องกรอกจังหวัด กด Enter เพื่อส่งฟอร์มได้
                'จังหวัด (ไม่บังคับ)',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _provinceCtrl,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _finish(),
                decoration: const InputDecoration(
                  hintText: 'เช่น ปทุมธานี',
                  prefixIcon: Icon(
                    Icons.location_on_outlined,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _locating ? null : _useCurrentLocation,
                icon: _locating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(_lat == null ? Icons.my_location : Icons.check),
                label: Text(
                  _lat == null ? 'ใช้ตำแหน่งปัจจุบัน' : 'ได้ตำแหน่งแล้ว',
                ),
              ),
              // ปุ่มเริ่มใช้งาน: ระหว่างบันทึกจะปิดปุ่มและแสดงวงโหลด
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : _finish,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check),
                  label: const Text('เริ่มใช้งาน'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
