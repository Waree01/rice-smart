// ============================================================
// user_management_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าจัดการผู้ใช้ของแอดมิน: ดูรายชื่อบัญชี เปลี่ยนบทบาท (ผู้ใช้/แอดมิน) ระงับหรือคืนสิทธิ์ (ไม่มีการเพิ่มแอดมินใหม่ ต้องเลื่อนขั้นบัญชีที่มีอยู่)
// ทำงานผ่าน UserDirectoryService (admin_providers.dart) รายชื่อเป็น stream จาก Firestore จึงอัปเดตเอง
// ใช้ AdminBottomNav เป็นแถบนำทางด้านล่าง
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/app_user.dart';
import '../providers/admin_providers.dart';
import '../widgets/admin_bottom_nav.dart';

/// User management (mockup screen 10) — view accounts, toggle role and
/// suspension. Admins are made by promoting an existing account.
/// เป็น ConsumerWidget: watch รายชื่อผู้ใช้ และมี handler สำหรับแก้ไขผู้ใช้
class UserManagementScreen extends ConsumerWidget {
  const UserManagementScreen({super.key});

  /// รันการแก้ไขหนึ่งอย่าง ปิด sheet เมื่อสำเร็จ และแจ้งด้วย SnackBar เมื่อล้มเหลว
  /// (เช่น ไม่มีสิทธิ์ หรือแอดมินลดสิทธิ์ตัวเอง)
  Future<void> _apply(
    BuildContext sheetCtx,
    ScaffoldMessengerState messenger,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('ดำเนินการไม่สำเร็จ กรุณาลองใหม่')),
      );
    }
    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
  }

  /// เปิด bottom sheet ของผู้ใช้หนึ่งคน: สลับบทบาท และระงับ/คืนสิทธิ์ แต่ละปุ่มบันทึกแล้วปิด sheet
  Future<void> _editUser(
    BuildContext context,
    WidgetRef ref,
    AppUser user,
  ) async {
    final svc = ref.read(userDirectoryServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                user.name,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              subtitle: Text(
                '${user.email ?? '—'}\n${user.roleLabelTh} · ${user.statusLabelTh}',
              ),
            ),
            const Divider(height: 1),
            // ตัวเลือกบทบาท: ผู้ใช้ทั่วไป -> ตั้งเป็นแอดมินได้, แอดมิน -> ลดเป็นผู้ใช้ได้
            if (user.role == UserRole.user)
              ListTile(
                leading: const Icon(Icons.shield_outlined),
                title: const Text('ตั้งเป็นแอดมิน'),
                onTap: () => _apply(
                  ctx,
                  messenger,
                  () => svc.setRole(user.id, UserRole.admin),
                ),
              )
            else
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('ลดเป็นผู้ใช้ทั่วไป'),
                onTap: () => _apply(
                  ctx,
                  messenger,
                  () => svc.setRole(user.id, UserRole.user),
                ),
              ),
            // ตัวเลือกสถานะ: บัญชีปกติ -> ระงับได้, บัญชีที่ถูกระงับ -> คืนสิทธิ์ได้
            if (user.status == UserStatus.active)
              ListTile(
                leading: const Icon(Icons.block, color: AppColors.error),
                title: const Text('ระงับบัญชี'),
                onTap: () => _apply(
                  ctx,
                  messenger,
                  () => svc.setStatus(user.id, UserStatus.suspended),
                ),
              )
            else
              ListTile(
                leading:
                    const Icon(Icons.check_circle, color: AppColors.success),
                title: const Text('คืนสิทธิ์ใช้งาน'),
                onTap: () => _apply(
                  ctx,
                  messenger,
                  () => svc.setStatus(user.id, UserStatus.active),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // รายชื่อผู้ใช้ (AsyncValue)
    final users = ref.watch(usersProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('จัดการผู้ใช้'),
        backgroundColor: AppColors.adminPrimary,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin'),
        ),
      ),
      // เนื้อหา: กำลังโหลด / error / รายการผู้ใช้
      body: users.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('โหลดผู้ใช้ไม่สำเร็จ: $e')),
        data: (list) => list.isEmpty
            ? const Center(child: Text('ยังไม่มีผู้ใช้'))
            : ListView.separated(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: list.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, color: AppColors.border),
                // แตะแถวผู้ใช้เพื่อเปิดเมนูแก้ไขบทบาท/สถานะ
                itemBuilder: (_, i) => _UserTile(
                  user: list[i],
                  onTap: () => _editUser(context, ref, list[i]),
                ),
              ),
      ),
      bottomNavigationBar: const AdminBottomNav(current: 4),
    );
  }
}

/// แถวผู้ใช้ 1 คน: อวาตาร์อักษรย่อ, ชื่อ, ข้อมูลรอง, ป้ายบทบาท/ระงับ (สีตามสถานะ)
class _UserTile extends StatelessWidget {
  final AppUser user;
  final VoidCallback onTap;
  const _UserTile({required this.user, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final suspended = user.status == UserStatus.suspended;
    final isAdmin = user.role == UserRole.admin;

    // สีอวาตาร์: ระงับ = แดง, แอดมิน = น้ำเงิน, ผู้ใช้ทั่วไป = เขียว
    // Avatar fill/ink by role
    final Color avatarFill;
    final Color avatarInk;
    if (suspended) {
      avatarFill = AppColors.redFill;
      avatarInk = AppColors.redInk;
    } else if (isAdmin) {
      avatarFill = AppColors.blueFill;
      avatarInk = AppColors.blueInk;
    } else {
      avatarFill = AppColors.greenFill;
      avatarInk = AppColors.greenInk;
    }

    // ป้ายสถานะ/บทบาท ใช้ชุดสีเดียวกัน (ถ้าถูกระงับจะแสดง "ระงับ" แทนบทบาท)
    // Badge fill/ink by role
    final Color badgeFill;
    final Color badgeInk;
    final String badgeText;
    if (suspended) {
      badgeFill = AppColors.redFill;
      badgeInk = AppColors.redInk;
      badgeText = 'ระงับ';
    } else if (isAdmin) {
      badgeFill = AppColors.blueFill;
      badgeInk = AppColors.blueInk;
      badgeText = user.roleLabelTh;
    } else {
      badgeFill = AppColors.greenFill;
      badgeInk = AppColors.greenInk;
      badgeText = user.roleLabelTh;
    }

    // ข้อความรอง: ระงับ -> บอกว่าถูกระงับ, แอดมินที่เคยติดป้าย -> จำนวนรูปที่ติดป้าย, อื่น ๆ -> จังหวัด
    final subtitle = suspended
        ? 'ถูกระงับ'
        : isAdmin && user.labelCount > 0
            ? 'ติดป้าย ${user.labelCount} รูป'
            : (user.provinceTh ?? '—');

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      leading: CircleAvatar(
        backgroundColor: avatarFill,
        child: Text(
          _initials(user.name),
          style: TextStyle(
            color: avatarInk,
            fontWeight: FontWeight.w500,
            fontSize: 13,
          ),
        ),
      ),
      title: Text(
        user.name,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        user.email == null ? subtitle : '${user.email}\n$subtitle',
        style: const TextStyle(color: AppColors.textMuted),
      ),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: badgeFill,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          badgeText,
          style: TextStyle(
            color: badgeInk,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      onTap: onTap,
    );
  }

  /// ตัดอักษรย่อสำหรับแสดงในอวาตาร์ (ตัดข้อความในวงเล็บทิ้งก่อน)
  static String _initials(String name) {
    final cleaned = name.replaceAll(RegExp(r'\(.*\)'), '').trim();
    if (cleaned.isEmpty) return '?';
    // Thai names have no spaces between given/sur — take first 2 chars.
    return cleaned.length <= 2 ? cleaned : cleaned.substring(0, 2);
  }
}
