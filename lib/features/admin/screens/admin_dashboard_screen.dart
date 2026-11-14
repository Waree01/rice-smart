import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../community/providers/community_providers.dart';
import '../providers/admin_providers.dart';
import '../widgets/admin_bottom_nav.dart';

/// Admin dashboard (mockup screen 7) — quality-control + data-labeling
/// home. Shows headline stats and a management menu. Demo data is seeded
/// once on first open via [adminSeedProvider].
class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Kick the one-shot demo seeding; the FutureProviders below refresh
    // automatically once it completes because they're invalidated there.
    final seed = ref.watch(adminSeedProvider);
    final stats = ref.watch(reviewStatsProvider);
    final users = ref.watch(usersProvider);
    final clusters = ref.watch(outbreakClustersProvider);
    final dataset = ref.watch(trainingSamplesProvider);

    final pending = stats.valueOrNull?.pending ?? 0;
    final labeledToday = stats.valueOrNull?.labeledToday ?? 0;
    final accuracy = stats.valueOrNull?.modelAccuracy;
    final userCount = users.valueOrNull?.length ?? 0;
    final outbreakCount = clusters.valueOrNull?.length ?? 0;
    final datasetCount = dataset.valueOrNull?.length ?? 0;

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
        ],
      ),
      body: seed.isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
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
                      value: accuracy == null
                          ? '—'
                          : '${(accuracy * 100).round()}%',
                      color: AppColors.adminTeal,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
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
                  icon: Icons.label_outline,
                  iconColor: AppColors.primary,
                  title: 'ติดป้ายข้อมูล',
                  subtitle: 'Active learning loop',
                  onTap: () => context.go('/admin/labeling'),
                ),
                _MenuRow(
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
