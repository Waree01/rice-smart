// ============================================================
// notifications_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้ากล่องแจ้งเตือน (เปิดจากไอคอนกระดิ่งในหน้า Dashboard) แสดงรายการประกาศเตือนโรคระบาด
//             ที่แอดมินส่งมายังพื้นที่ของเกษตรกร อ่านข้อมูลผ่าน provider ใน admin_providers.dart
//             และเมื่อเปิดหน้านี้จะทำเครื่องหมายว่าอ่านทั้งหมด เพื่อล้างตัวเลขบนกระดิ่ง
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/outbreak_alert.dart';
import '../../admin/providers/admin_providers.dart';

/// Notifications inbox (opened from the dashboard bell). Lists the
/// outbreak alerts admins have broadcast to the farmer's area. Opening
/// the screen marks everything read, which clears the bell badge.
///
/// เป็น ConsumerStatefulWidget เพราะต้องใช้ initState และเก็บ state ว่าแจ้งเตือนใดเคย "ยังไม่ได้อ่าน"
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  /// Alert ids that were still unread when the screen opened, so we can
  /// keep the "new" dot on them even after we flip everything to read.
  /// (ใช้แสดงป้าย "ใหม่" ให้ตรงกับสิ่งที่ผู้ใช้ยังไม่เคยเห็น)
  Set<String> _wasUnread = const {};

  @override
  void initState() {
    super.initState();
    // รอให้วาดเฟรมแรกเสร็จก่อนค่อยทำเครื่องหมายอ่าน (หลีกเลี่ยงการแก้ state ระหว่าง build)
    WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
  }

  /// จดจำรายการที่ยังไม่อ่านไว้ก่อน แล้วทำเครื่องหมายอ่านทั้งหมด และรีเฟรชตัวเลขบนกระดิ่ง
  Future<void> _markRead() async {
    final service = ref.read(alertServiceProvider);
    // ดึง id ที่อ่านแล้ว และรายการแจ้งเตือนที่ยังมีผล เพื่อหาว่าอันไหนเพิ่งมาใหม่
    final read = await service.readIds();
    await ref
        .read(activeAlertsProvider.future)
        .catchError((_) => <OutbreakAlert>[]);
    final active = ref.read(farmerAlertsProvider).valueOrNull ?? const [];
    if (mounted) {
      setState(() {
        _wasUnread =
            active.where((a) => !read.contains(a.id)).map((a) => a.id).toSet();
      });
    }
    // บันทึกว่าอ่านทั้งหมดแล้ว และ invalidate เพื่อให้จำนวนที่ยังไม่อ่านบนกระดิ่งเป็น 0
    await service.markAllRead(active);
    ref.invalidate(unreadAlertCountProvider);
  }

  @override
  Widget build(BuildContext context) {
    // ติดตามรายการแจ้งเตือนที่ยังใช้งานอยู่ (loading/error/data)
    final alerts = ref.watch(farmerAlertsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('การแจ้งเตือน'),
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
      ),
      // แสดงตามสถานะ: กำลังโหลด / โหลดไม่ได้ / ไม่มีข้อมูล / รายการการ์ด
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
          // มีรายการ -> แสดงเป็นลิสต์การ์ด คั่นด้วยช่องว่าง ติดป้าย "ใหม่" ให้อันที่เพิ่งมา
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

/// การ์ดสีแดงแสดงประกาศเตือนหนึ่งรายการ: หัวข้อ, ข้อความ, พื้นที่ และเวลาที่ผ่านมา
/// [isNew] = true จะแสดงป้าย "ใหม่"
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
              // ป้าย "ใหม่" สำหรับประกาศที่ผู้ใช้ยังไม่เคยเห็น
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

  /// แปลงเวลาเป็นข้อความสัมพัทธ์ (นาที/ชั่วโมงที่แล้ว) ถ้าเกิน 1 วันแสดงเป็นวันที่แบบไทย
  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return '${d.inMinutes} นาทีที่แล้ว';
    if (d.inHours < 24) return '${d.inHours} ชม.ที่แล้ว';
    return DateFormat('d MMM', 'th').format(t);
  }
}

/// ไอคอนและข้อความกลางจอ ใช้ตอนไม่มีการแจ้งเตือนหรือโหลดไม่สำเร็จ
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
            style:
                const TextStyle(color: AppColors.textSecondary, fontSize: 15),
          ),
        ],
      ),
    );
  }
}
