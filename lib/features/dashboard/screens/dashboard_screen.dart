// ============================================================
// dashboard_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าหลัก (Dashboard) ของแอป RiceSmart: ส่วนหัวทักทายพร้อมปุ่มประวัติ/แจ้งเตือน/ตั้งค่า,
//             แบนเนอร์เตือนโรคระบาดล่าสุด และเมนูหลัก 4 อย่าง (โรคข้าว, ศัตรูพืช, แชทพัสดี, ชุมชน)
//             ใช้ Riverpod อ่านโปรไฟล์/แจ้งเตือน และ go_router นำทางไปหน้าต่าง ๆ
//             รวมถึงเช็กว่าเคยผ่านหน้า onboarding แล้วหรือยัง
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/outbreak_alert.dart';
import '../../admin/providers/admin_providers.dart';
import '../../profile/providers/profile_providers.dart';

/// Home dashboard (mockup screens 3 & 13) — greeting app bar, an active
/// outbreak banner, and the primary feature tiles, with a bottom
/// navigation bar.
///
/// เป็น ConsumerStatefulWidget เพราะต้องตรวจ onboarding ใน initState
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

/// state ของหน้า Dashboard
class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    // หลังเฟรมแรก ตรวจว่าต้องพาไปหน้า onboarding หรือไม่
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkOnboarding());
  }

  /// อ่านค่าจาก SharedPreferences ว่าเคยทำ onboarding แล้วหรือยัง ถ้ายังให้ไปหน้า /onboarding
  Future<void> _checkOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    final done = prefs.getBool(AppConstants.onboardingKey) ?? false;
    // หน้าจออาจถูกปิดระหว่างรอ async จึงต้องเช็ก mounted ก่อนใช้ context
    if (!mounted) return;
    if (!done) context.go('/onboarding');
  }

  @override
  Widget build(BuildContext context) {
    // ดึงข้อมูลที่หน้านี้ต้องใช้: โปรไฟล์ (ชื่อ), แจ้งเตือนที่ใช้งาน, จำนวนที่ยังไม่อ่าน
    final profile = ref.watch(profileControllerProvider);
    final alerts = ref.watch(farmerAlertsProvider);
    final unread = ref.watch(unreadAlertCountProvider).valueOrNull ?? 0;
    final name = profile?.name ?? 'ชาวนา';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // ส่วนหัวสีเขียว: ทักทายชื่อผู้ใช้ และปุ่มลัดไปหน้าประวัติ/แจ้งเตือน/ตั้งค่า
          _HeroHeader(
            name: name,
            unreadCount: unread,
            onHistory: () => context.push('/history'),
            onBell: () => context.push('/notifications'),
            onSettings: () => context.push('/settings'),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
              children: [
                // แสดงเฉพาะประกาศเตือนล่าสุดหนึ่งรายการเป็นแบนเนอร์ (ถ้ามี)
                ...alerts.maybeWhen(
                  data: (list) => list
                      .take(1)
                      .map(
                        (a) => Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: _OutbreakBanner(alert: a),
                        ),
                      )
                      .toList(),
                  orElse: () => const [],
                ),
                // เมนูหลักแบบตาราง 2 คอลัมน์ แต่ละช่องพาไปฟีเจอร์ต่าง ๆ
                const _SectionLabel('เมนูหลัก'),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  childAspectRatio: 1.1,
                  children: [
                    _FeatureTile(
                      icon: Icons.coronavirus_outlined,
                      title: 'ถามโรคข้าว',
                      subtitle: 'ถ่ายรูปวินิจฉัย',
                      fill: AppColors.greenFill,
                      ink: AppColors.greenInk,
                      onTap: () => context.push('/disease-detection'),
                    ),
                    _FeatureTile(
                      icon: Icons.bug_report_outlined,
                      title: 'ถามศัตรูพืช',
                      subtitle: 'ตรวจแมลง',
                      fill: AppColors.amberFill,
                      ink: AppColors.amberInk,
                      onTap: () => context.push('/pest-identification'),
                    ),
                    _FeatureTile(
                      icon: Icons.chat_bubble_outline,
                      title: 'ถามน้องข้าวหอม',
                      subtitle: 'ชาวนาเสมือน ถามได้เลย',
                      fill: AppColors.tealFill,
                      ink: AppColors.tealInk,
                      onTap: () => context.push('/chatbot'),
                    ),
                    _FeatureTile(
                      icon: Icons.groups_outlined,
                      title: 'ชุมชน',
                      subtitle: 'ถาม-ตอบชาวนา',
                      fill: AppColors.blueFill,
                      ink: AppColors.blueInk,
                      onTap: () => context.push('/community'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      // แถบนำทางล่าง: หน้าหลัก / ชุมชน / โปรไฟล์ (index 0 คือหน้านี้)
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: 0,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textMuted,
        onTap: (i) {
          switch (i) {
            case 1:
              context.push('/community');
            case 2:
              context.push('/profile');
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'หน้าหลัก'),
          BottomNavigationBarItem(
            icon: Icon(Icons.groups_outlined),
            label: 'ชุมชน',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            label: 'โปรไฟล์',
          ),
        ],
      ),
    );
  }
}

/// Curved green gradient hero at the top of the home screen — holds the
/// greeting row. Replaces the flat app bar for a more app-like,
/// premium feel.
///
/// รับ callback จากหน้าแม่เพื่อให้ header ไม่ต้องรู้เรื่องการนำทางเอง
class _HeroHeader extends StatelessWidget {
  final String name;
  final int unreadCount;
  final VoidCallback onHistory;
  final VoidCallback onBell;
  final VoidCallback onSettings;

  const _HeroHeader({
    required this.name,
    required this.unreadCount,
    required this.onHistory,
    required this.onBell,
    required this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryDark, AppColors.primary],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.spa, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'สวัสดี',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _RoundIconButton(
                    icon: Icons.history,
                    tooltip: 'ประวัติการวินิจฉัย',
                    onTap: onHistory,
                  ),
                  const SizedBox(width: 8),
                  _RoundIconButton(
                    icon: Icons.notifications_outlined,
                    tooltip: 'การแจ้งเตือน',
                    onTap: onBell,
                    badgeCount: unreadCount,
                  ),
                  const SizedBox(width: 8),
                  _RoundIconButton(
                    icon: Icons.settings_outlined,
                    tooltip: 'ตั้งค่า',
                    onTap: onSettings,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ปุ่มไอคอนทรงกลมโปร่งแสงบนส่วนหัว พร้อมตัวเลือกแสดงจำนวนแจ้งเตือน (badge)
class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  /// When > 0, a small red count badge is overlaid on the icon.
  final int badgeCount;

  const _RoundIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    // ตัวปุ่มพื้นฐาน
    final button = Material(
      color: Colors.white.withValues(alpha: 0.18),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, color: Colors.white, size: 22),
        onPressed: onTap,
      ),
    );

    // ไม่มี badge -> ใช้ปุ่มเดิม ไม่งั้นซ้อนวงกลมแดงแสดงตัวเลขไว้มุมขวาบน (เกิน 9 แสดง "9+")
    if (badgeCount <= 0) return button;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        button,
        Positioned(
          right: 2,
          top: 2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
            decoration: BoxDecoration(
              color: AppColors.error,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: Text(
              badgeCount > 9 ? '9+' : '$badgeCount',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Small uppercase-ish section label above a group of cards.
///
/// ใช้หัวข้อกลุ่มเมนู เช่น "เมนูหลัก"
class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

/// Red outbreak banner (mockup screen 13) shown when an admin has
/// broadcast a warning for the farmer's area.
///
/// แสดงชื่อโรค ข้อความเตือน พื้นที่ และเวลาที่ประกาศผ่านมา
class _OutbreakBanner extends StatelessWidget {
  final OutbreakAlert alert;
  const _OutbreakBanner({required this.alert});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.redFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.redBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.notifications_active,
                color: AppColors.redInk,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'เตือน${alert.conditionNameTh}ระบาด',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.redInk,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            alert.message,
            style: const TextStyle(color: AppColors.redInk, height: 1.4),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(
                Icons.place_outlined,
                size: 13,
                color: AppColors.redInk,
              ),
              const SizedBox(width: 4),
              Text(
                '${alert.areaLabel} · ${_ago(alert.broadcastAt)}',
                style: const TextStyle(color: AppColors.redInk, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// แปลงเวลาเป็นข้อความสัมพัทธ์ (นาที/ชม.ที่แล้ว) เกิน 1 วันแสดงเป็นวันที่แบบไทย
  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return '${d.inMinutes} นาทีที่แล้ว';
    if (d.inHours < 24) return '${d.inHours} ชม.ที่แล้ว';
    return DateFormat('d MMM', 'th').format(t);
  }
}

/// ปุ่มเมนูฟีเจอร์แบบการ์ด: ไอคอนสี, ชื่อ และคำอธิบายสั้น แตะเพื่อเรียก [onTap]
class _FeatureTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color fill;
  final Color ink;
  final VoidCallback onTap;

  const _FeatureTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.fill,
    required this.ink,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(icon, color: ink, size: 28),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 15.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
