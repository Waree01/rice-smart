// ============================================================
// settings_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าตั้งค่าของแอป มีแค่ลิงก์ข้อมูลชาวนา รายงานในชุมชน
// และการออกจากระบบ ใช้ profile_providers และ go_router สำหรับการนำทาง
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../profile/providers/profile_providers.dart';

/// Settings screen — profile link, community reports, sign out.
///
/// หน้าตั้งค่าหลัก เป็น ConsumerWidget (ไม่มี state ภายใน) เพราะค่าทั้งหมดอยู่ใน provider.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ตั้งค่า'),
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        children: [
          // หมวดโปรไฟล์: ลิงก์ไปหน้าแก้ข้อมูลชาวนา (ใช้ปรับบริบทของพัสดี)
          const _SectionHeader(title: 'โปรไฟล์'),
          ListTile(
            leading: const Icon(
              Icons.person_outline,
              color: AppColors.textSecondary,
            ),
            title: const Text('ข้อมูลชาวนา'),
            subtitle: const Text(
              'ชื่อ จังหวัด ขนาดแปลง — ใช้ปรับคำแนะนำของน้องข้าวหอม',
              style: TextStyle(color: AppColors.textMuted),
            ),
            trailing: const Icon(
              Icons.chevron_right,
              color: AppColors.textMuted,
            ),
            onTap: () => context.push('/profile'),
          ),
          const Divider(),
          // หมวดชุมชน: ลิงก์ไปหน้ารายงานในชุมชน
          const _SectionHeader(title: 'ชุมชน'),
          ListTile(
            leading: const Icon(
              Icons.groups_outlined,
              color: AppColors.textSecondary,
            ),
            title: const Text('รายงานในชุมชน'),
            subtitle: const Text(
              'ดูข้อมูลเฝ้าระวังการระบาด',
              style: TextStyle(color: AppColors.textMuted),
            ),
            trailing: const Icon(
              Icons.chevron_right,
              color: AppColors.textMuted,
            ),
            onTap: () => context.push('/community'),
          ),
          const Divider(),
          // หมวดข้อมูลผู้ใช้: ออกจากระบบ (ล้างโปรไฟล์ + onboarding)
          const _SectionHeader(title: 'ข้อมูลผู้ใช้'),
          ListTile(
            leading: const Icon(Icons.logout, color: AppColors.error),
            title: const Text('ออกจากระบบ / กลับหน้าสมัคร'),
            subtitle: const Text(
              'ล้างโปรไฟล์และ onboarding แล้วไปหน้าสมัครทันที',
              style: TextStyle(color: AppColors.textMuted),
            ),
            onTap: () async {
              // ถามยืนยันก่อนลบข้อมูล: true = ยืนยัน, false/null = ยกเลิก
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('ออกจากระบบ?'),
                  content: const Text(
                    'จะล้างชื่อผู้ใช้และข้อมูลโปรไฟล์ในเครื่อง '
                    'แล้วกลับไปหน้าสมัครสมาชิก',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('ยกเลิก'),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.error,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('ออกจากระบบ'),
                    ),
                  ],
                ),
              );
              // ยืนยันแล้ว: ล้างโปรไฟล์ในเครื่อง ลบแฟลก onboarding แล้วกลับหน้าสมัคร
              if (confirmed != true) return;
              // ล้างข้อมูลในเครื่องก่อน signOut: การ redirect ของ auth จะ unmount
              // หน้านี้ ทำให้ ref.read หลัง signOut ใช้ ref ที่ถูก dispose แล้ว
              final auth = ref.read(authServiceProvider);
              await ref.read(profileControllerProvider.notifier).clear();
              final prefs = await SharedPreferences.getInstance();
              await prefs.remove(AppConstants.onboardingKey);
              await auth.signOut();
              if (!context.mounted) return;
              context.go('/onboarding');
            },
          ),
        ],
      ),
    );
  }
}

/// หัวข้อหมวดในรายการตั้งค่า (ตัวอักษรเล็กสีรอง) ใช้ซ้ำทั้งหน้า.
class _SectionHeader extends StatelessWidget {
  /// ข้อความหัวข้อหมวด.
  final String title;
  const _SectionHeader({required this.title});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontWeight: FontWeight.w500,
          fontSize: 13,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
