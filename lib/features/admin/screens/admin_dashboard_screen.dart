// ============================================================
// admin_dashboard_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าแรกของแอดมิน (แท็บแดชบอร์ด) แสดงตัวเลขสรุป: จำนวนรอตรวจ, ติดป้ายวันนี้, ผู้ใช้, ความแม่นโมเดล
// และเมนูไปหน้าจัดการต่าง ๆ ผ่าน go_router อ่านข้อมูลจาก admin_providers.dart
// ใช้ AdminBottomNav เป็นแถบนำทางด้านล่างร่วมกับหน้าแอดมินอื่น
// มีปุ่มออกจากระบบบน AppBar: ยืนยัน -> ลดสิทธิ์โปรไฟล์เป็น user -> signOut -> กลับหน้า /admin/login
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../community/providers/community_providers.dart';
import '../../profile/providers/profile_providers.dart';
import '../providers/admin_providers.dart';
import '../widgets/admin_bottom_nav.dart';

/// Admin dashboard (mockup screen 7) — quality-control + data-labeling
/// home. Shows headline stats and a management menu, all live from Firestore.
/// เป็น ConsumerWidget เพราะต้อง watch หลาย provider แต่ไม่มี state ภายในตัวเอง
class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  /// ถามยืนยันก่อน แล้วออกจากระบบจริงและกลับไปหน้าเข้าสู่ระบบแอดมิน
  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ออกจากระบบ'),
        content: const Text('ต้องการออกจากระบบแอดมินใช่ไหมครับ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('ยกเลิก'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('ออกจากระบบ'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    // อ่าน provider ก่อน await: การ redirect ของ auth จะ unmount หน้านี้หลัง signOut
    final auth = ref.read(authServiceProvider);
    final profile = ref.read(profileControllerProvider.notifier);
    // ลดสิทธิ์โปรไฟล์ในเครื่องกลับเป็น user เพื่อไม่ให้ค้างสถานะแอดมิน
    await profile.update(role: 'user');
    await auth.signOut();
    if (!context.mounted) return;
    context.go('/admin/login');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // ส่วนข้อมูล: watch provider ที่หน้านี้ใช้ (ค่าเปลี่ยน -> build ใหม่อัตโนมัติ)
    final stats = ref.watch(reviewStatsProvider);
    final users = ref.watch(usersProvider);
    final clusters = ref.watch(outbreakClustersProvider);
    final dataset = ref.watch(trainingSamplesProvider);

    // ตัวเลขสรุป: ใช้ valueOrNull เพื่อให้ขณะโหลด/error แสดงค่าเริ่มต้น (0) แทนที่จะพัง
    final pending = stats.valueOrNull?.pending ?? 0;
    final labeledToday = stats.valueOrNull?.labeledToday ?? 0;
    final accuracy = stats.valueOrNull?.modelAccuracy;
    final userCount = users.valueOrNull?.length ?? 0;
    final outbreakCount = clusters.valueOrNull?.length ?? 0;
    final datasetCount = dataset.valueOrNull?.length ?? 0;

    // โครงหน้า: AppBar (ปุ่มรีเฟรช + ออกจากระบบ) + เนื้อหา + แถบนำทางล่าง
    return Scaffold(
      appBar: AppBar(
        title: const Text('แอดมิน'),
        backgroundColor: AppColors.adminPrimary,
        foregroundColor: Colors.white,
        leading: const Icon(Icons.shield_outlined),
        actions: [
          IconButton(
            tooltip: 'รีเฟรช',
            icon: const Icon(Icons.refresh),
            onPressed: () => refreshAdmin(ref),
          ),
          IconButton(
            tooltip: 'ออกจากระบบ',
            icon: const Icon(Icons.logout_outlined),
            onPressed: () => _confirmLogout(context, ref),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // การ์ดตัวเลขสรุป 2x2 (shrinkWrap + ไม่เลื่อนเอง เพราะอยู่ใน ListView)
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.7,
            children: [
              _MetricCard(
                label: 'รอตรวจสอบ',
                value: '$pending',
                color: AppColors.adminAmber,
              ),
              _MetricCard(
                label: 'ติดป้ายวันนี้',
                value: '$labeledToday',
                color: AppColors.primary,
              ),
              _MetricCard(
                label: 'ผู้ใช้ทั้งหมด',
                value: '$userCount',
                color: AppColors.textPrimary,
              ),
              _MetricCard(
                label: 'ความแม่นโมเดล',
                value: accuracy == null ? '—' : '${(accuracy * 100).round()}%',
                color: AppColors.adminTeal,
              ),
            ],
          ),
          const SizedBox(height: 20),
          // หัวข้อเมนูจัดการ
          const Text(
            'เมนูจัดการ',
            style: TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 15,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          _MenuRow(
            // เมนู: คิวรอตรวจสอบ -> /admin/review (badge = จำนวนที่รออยู่)
            icon: Icons.inbox_outlined,
            iconColor: AppColors.adminAmber,
            title: 'คิวรอตรวจสอบ',
            subtitle: 'ภาพที่ AI ไม่มั่นใจ',
            badge: pending > 0 ? '$pending' : null,
            badgeFill: AppColors.amberFill,
            badgeInk: AppColors.amberInk,
            onTap: () => context.go('/admin/review'),
          ),
          _MenuRow(
            // เมนู: ติดป้ายข้อมูล (active learning) -> /admin/labeling
            icon: Icons.label_outline,
            iconColor: AppColors.primary,
            title: 'ติดป้ายข้อมูล',
            subtitle: 'Active learning loop',
            onTap: () => context.go('/admin/labeling'),
          ),
          _MenuRow(
            // เมนู: ชุดข้อมูลเทรน -> /admin/dataset (badge = จำนวนตัวอย่าง)
            icon: Icons.dataset_outlined,
            iconColor: AppColors.adminTeal,
            title: 'ชุดข้อมูลเทรน',
            subtitle: 'เพิ่ม / แก้ไข / ลบ ข้อมูลฝึกโมเดล',
            badge: datasetCount > 0 ? '$datasetCount' : null,
            badgeFill: AppColors.tealFill,
            badgeInk: AppColors.tealInk,
            onTap: () => context.go('/admin/dataset'),
          ),
          _MenuRow(
            // เมนู: แผนที่เฝ้าระวัง -> /admin/map (badge = จำนวนจุดระบาด)
            icon: Icons.map_outlined,
            iconColor: AppColors.error,
            title: 'แผนที่เฝ้าระวัง',
            subtitle: 'จุดที่ AI เจอ + วงรัศมี',
            badge: outbreakCount > 0 ? '$outbreakCount ระบาด' : null,
            badgeFill: AppColors.redFill,
            badgeInk: AppColors.redInk,
            onTap: () => context.go('/admin/map'),
          ),
          _MenuRow(
            // เมนู: จัดการผู้ใช้ -> /admin/users
            icon: Icons.people_outline,
            iconColor: AppColors.adminBlue,
            title: 'จัดการผู้ใช้',
            subtitle: 'สิทธิ์ + บทบาท',
            onTap: () => context.go('/admin/users'),
          ),
        ],
      ),
      bottomNavigationBar: const AdminBottomNav(current: 0),
    );
  }
}

/// การ์ดตัวเลขสรุป 1 ใบ: ป้ายชื่อเล็กด้านบน ตัวเลขใหญ่สีตามความหมายด้านล่าง
class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _MetricCard({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            style:
                const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// แถวเมนูหนึ่งรายการ (ไอคอน + ชื่อ + คำอธิบาย) มี badge ตัวเลขทางขวาได้
/// ถ้าไม่มี badge จะแสดงลูกศร chevron แทน
class _MenuRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final String? badge;
  final Color? badgeFill;
  final Color? badgeInk;
  final VoidCallback onTap;

  const _MenuRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
    this.badgeFill,
    this.badgeInk,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: ListTile(
        leading: Icon(icon, color: iconColor),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: AppColors.textMuted),
        ),
        // ขวาสุด: badge สีตามหมวด หรือ chevron ถ้าไม่มีตัวเลข
        trailing: badge != null
            ? Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeFill ?? AppColors.greenFill,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  badge!,
                  style: TextStyle(
                    color: badgeInk ?? AppColors.greenInk,
                    fontWeight: FontWeight.w500,
                    fontSize: 11,
                  ),
                ),
              )
            : const Icon(Icons.chevron_right, color: AppColors.textMuted),
        onTap: onTap,
      ),
    );
  }
}
