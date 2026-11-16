// ============================================================
// admin_bottom_nav.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: วิดเจ็ตแถบนำทางด้านล่างที่ใช้ร่วมกันในหน้าแอดมินหลัก 5 แท็บ (แดชบอร์ด/คิว/ติดป้าย/แผนที่/ผู้ใช้)
// ใช้ go_router สลับหน้าแบบ context.go ไม่ให้ back stack สะสม เรียกใช้จากแต่ละ screen ใน admin/screens
// ============================================================

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';

/// Shared bottom navigation for the admin section (screens 7–11).
///
/// Tapping a destination replaces the current admin location so the back
/// stack doesn't grow while moving between admin tabs.
class AdminBottomNav extends StatelessWidget {
  /// 0 dashboard · 1 review · 2 labeling · 3 map · 4 users
  final int current;
  const AdminBottomNav({super.key, required this.current});

  /// path ของแต่ละแท็บ เรียงตาม index เดียวกับ items ด้านล่าง
  static const _routes = [
    '/admin',
    '/admin/review',
    '/admin/labeling',
    '/admin/map',
    '/admin/users',
  ];

  @override
  Widget build(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: current,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
      backgroundColor: AppColors.surface,
      selectedItemColor: AppColors.adminPrimary,
      unselectedItemColor: AppColors.textMuted,
      showSelectedLabels: false,
      showUnselectedLabels: false,
      // แตะแท็บเดิม = ไม่ทำอะไร ไม่งั้นไปที่ route ของแท็บที่เลือก
      onTap: (i) {
        if (i == current) return;
        context.go(_routes[i]);
      },
      // รายการแท็บ (ซ่อนข้อความ แสดงเฉพาะไอคอน; label ไว้ให้ screen reader)
      items: const [
        BottomNavigationBarItem(
          icon: Icon(Icons.dashboard_outlined),
          label: 'แดชบอร์ด',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.inbox_outlined),
          label: 'คิว',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.label_outline),
          label: 'ติดป้าย',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.map_outlined),
          label: 'แผนที่',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.people_outline),
          label: 'ผู้ใช้',
        ),
      ],
    );
  }
}
