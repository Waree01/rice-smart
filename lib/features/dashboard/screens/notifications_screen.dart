import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/outbreak_alert.dart';
import '../../admin/providers/admin_providers.dart';

/// Notifications inbox (opened from the dashboard bell). Lists the
/// outbreak alerts admins have broadcast to the farmer's area. Opening
/// the screen marks everything read, which clears the bell badge.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  /// Alert ids that were still unread when the screen opened, so we can
  /// keep the "new" dot on them even after we flip everything to read.
  Set<String> _wasUnread = const {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
  }

  Future<void> _markRead() async {
    final service = ref.read(alertServiceProvider);
    final read = await service.readIds();
    final active = await service.active();
    if (mounted) {
      setState(() {
        _wasUnread = active
            .where((a) => !read.contains(a.id))
            .map((a) => a.id)
            .toSet();
      });
    }
    await service.markAllRead();
    ref.invalidate(unreadAlertCountProvider);
  }

  @override
  Widget build(BuildContext context) {
    final alerts = ref.watch(activeAlertsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('การแจ้งเตือน'),
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
      ),
      body: alerts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const _EmptyState(
          icon: Icons.cloud_off,
          text: 'โหลดการแจ้งเตือนไม่ได้',
        ),
        data: (list) {
          if (list.isEmpty) {
            return const _EmptyState(
              icon: Icons.notifications_off_outlined,
              text: 'ยังไม่มีการแจ้งเตือน',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) {
              final a = list[i];
              return _AlertCard(alert: a, isNew: _wasUnread.contains(a.id));
            },
          );
        },
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  final OutbreakAlert alert;
  final bool isNew;
  const _AlertCard({required this.alert, required this.isNew});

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
              if (isNew)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.redInk,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'ใหม่',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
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
              const Icon(Icons.place_outlined, size: 13, color: AppColors.redInk),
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

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return '${d.inMinutes} นาทีที่แล้ว';
    if (d.inHours < 24) return '${d.inHours} ชม.ที่แล้ว';
    return DateFormat('d MMM', 'th').format(t);
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const _EmptyState({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: AppColors.textMuted),
          const SizedBox(height: 12),
          Text(
            text,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 15),
          ),
        ],
      ),
    );
  }
}
