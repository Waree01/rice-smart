// ============================================================
// profile_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าโปรไฟล์ของฉัน แสดงข้อมูลจริงทั้งหมด: ตัวตนจากบัญชี Firebase
//   (อีเมล สถานะยืนยัน วันที่สมัคร) ข้อมูลเกษตรกรจาก profileControllerProvider
//   สถิติจากประวัติการตรวจและโพสต์ชุมชน ทางลัดไปหน้าต่าง ๆ สวิตช์อ่านคำตอบด้วยเสียง
//   เปลี่ยนรหัสผ่าน และออกจากระบบจริง (signOut) แต่ละแถวต้องทำงานจริงเสมอ
// ============================================================
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/community_report.dart';
import '../../../models/diagnosis_record.dart';
import '../../../models/farmer_profile.dart';
import '../../admin/providers/admin_providers.dart';
import '../../chatbot/providers/chatbot_providers.dart';
import '../../community/providers/community_providers.dart';
import '../../history/providers/history_providers.dart';
import '../providers/profile_providers.dart';
import '../widgets/profile_widgets.dart';
import 'edit_profile_screen.dart';

const _thaiMonths = [
  'ม.ค.',
  'ก.พ.',
  'มี.ค.',
  'เม.ย.',
  'พ.ค.',
  'มิ.ย.',
  'ก.ค.',
  'ส.ค.',
  'ก.ย.',
  'ต.ค.',
  'พ.ย.',
  'ธ.ค.',
];

/// Profile overview screen.
///
/// Shows only real state: Firebase account identity, the farmer profile,
/// live activity counts, and working shortcuts. Editing is delegated to
/// [EditProfileScreen]; logout mirrors the settings screen sequence.
///
/// (ไทย) หน้าโปรไฟล์จากข้อมูลจริง ใช้ ConsumerWidget เพื่อ watch provider
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  /// เปิดหน้าแก้ไขโปรไฟล์ด้วย Navigator แบบ push
  Future<void> _openEdit(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileControllerProvider);
    final user = ref.watch(authStateProvider).valueOrNull;
    final isAdmin = (ref.watch(isAdminProvider).valueOrNull ?? false) ||
        (profile?.isAdmin ?? false);
    final history = ref.watch(diagnosisHistoryProvider);
    final posts = ref.watch(feedPostsProvider);
    final uid = ref.watch(currentUidProvider);
    final unread = ref.watch(unreadAlertCountProvider);
    final autoSpeak = ref.watch(autoSpeakProvider);

    final records = history.valueOrNull ?? const <DiagnosisRecord>[];
    String countOf(AsyncValue<int> v) =>
        v.when(data: (n) => '$n', loading: () => '–', error: (_, __) => '0');
    final diseaseCount = countOf(
      history
          .whenData((l) => l.where((r) => r.kind == ReportKind.disease).length),
    );
    final pestCount = countOf(
      history.whenData((l) => l.where((r) => r.kind == ReportKind.pest).length),
    );
    final postCount = countOf(
      posts.whenData((l) => l.where((p) => p.authorId == uid).length),
    );

    final email = user?.email;
    final hasEmail = email != null && email.isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          _Header(
            name: profile?.name ?? '',
            user: user,
            isAdmin: isAdmin,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              children: [
                if (profile == null) ...[
                  _SetupCta(onTap: () => _openEdit(context)),
                  const SizedBox(height: 16),
                ],
                Row(
                  children: [
                    _StatTile(
                      icon: Icons.biotech_outlined,
                      value: diseaseCount,
                      label: 'ตรวจโรค',
                      fill: AppColors.greenFill,
                      ink: AppColors.greenInk,
                      onTap: () => context.push('/history'),
                    ),
                    const SizedBox(width: 10),
                    _StatTile(
                      icon: Icons.bug_report_outlined,
                      value: pestCount,
                      label: 'ตรวจศัตรูพืช',
                      fill: AppColors.amberFill,
                      ink: AppColors.amberInk,
                      onTap: () => context.push('/history'),
                    ),
                    const SizedBox(width: 10),
                    _StatTile(
                      icon: Icons.forum_outlined,
                      value: postCount,
                      label: 'โพสต์ชุมชน',
                      fill: AppColors.blueFill,
                      ink: AppColors.blueInk,
                      onTap: () => context.push('/community'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                ProfileSectionTitle(
                  'ข้อมูลส่วนตัว',
                  trailing: TextButton(
                    onPressed: () => _openEdit(context),
                    child: const Text('แก้ไข'),
                  ),
                ),
                ProfileCard(
                  children: [
                    _Row(
                      icon: Icons.badge_outlined,
                      label: 'ชื่อที่เรียก',
                      value: _nameOrNull(profile) ?? 'ยังไม่ตั้งชื่อ',
                      onTap: () => _openEdit(context),
                    ),
                    _Row(
                      icon: Icons.location_city_outlined,
                      label: 'จังหวัด',
                      value: (profile?.provinceTh?.isNotEmpty ?? false)
                          ? 'จ.${profile!.provinceTh}'
                          : 'ยังไม่ระบุ',
                      onTap: () => _openEdit(context),
                    ),
                    _Row(
                      icon: Icons.grass_outlined,
                      label: 'ขนาดแปลงนา',
                      value: profile?.farmSizeRai != null
                          ? '${_fmtRai(profile!.farmSizeRai!)} ไร่'
                          : 'ยังไม่ระบุ',
                      onTap: () => _openEdit(context),
                    ),
                    _Row(
                      icon: Icons.place_outlined,
                      label: 'ตำแหน่งแปลง',
                      value: profile?.latitude != null
                          ? 'บันทึกแล้ว'
                          : 'ยังไม่ระบุ',
                      subtitle: profile?.latitude != null
                          ? 'ใช้แจ้งเตือนการระบาดในพื้นที่ของคุณ'
                          : null,
                      onTap: () => _openEdit(context),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const ProfileSectionTitle('น้องข้าวหอม (พัสดี)'),
                ProfileCard(
                  children: [
                    _Row(
                      icon: Icons.translate_outlined,
                      label: 'ภาษาที่ใช้คุย',
                      value: profile?.language == 'en' ? 'English' : 'ไทย',
                      onTap: () => _openEdit(context),
                    ),
                    _Row(
                      icon: Icons.volume_up_outlined,
                      label: 'อ่านคำตอบด้วยเสียง',
                      trailing: Switch(
                        value: autoSpeak,
                        activeThumbColor: AppColors.primary,
                        onChanged: (v) =>
                            ref.read(autoSpeakProvider.notifier).state = v,
                      ),
                      onTap: () => ref.read(autoSpeakProvider.notifier).state =
                          !autoSpeak,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const ProfileSectionTitle('กิจกรรมของฉัน'),
                ProfileCard(
                  children: [
                    _Row(
                      icon: Icons.history_outlined,
                      label: 'ประวัติการวินิจฉัย',
                      subtitle: records.isEmpty
                          ? 'ยังไม่มีการตรวจ'
                          : 'ล่าสุด: ${_latest(records).labelTh} · ${_relative(_latest(records).detectedAt)}',
                      onTap: () => context.push('/history'),
                    ),
                    _Row(
                      icon: Icons.notifications_outlined,
                      label: 'การแจ้งเตือน',
                      value: (unread.valueOrNull ?? 0) > 0
                          ? 'ยังไม่อ่าน ${unread.valueOrNull} รายการ'
                          : 'ไม่มีรายการใหม่',
                      onTap: () => context.push('/notifications'),
                    ),
                    _Row(
                      icon: Icons.groups_outlined,
                      label: 'ชุมชนชาวนา',
                      onTap: () => context.push('/community'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const ProfileSectionTitle('บัญชี'),
                ProfileCard(
                  children: [
                    if (hasEmail)
                      _Row(
                        icon: Icons.lock_reset_outlined,
                        label: 'เปลี่ยนรหัสผ่าน',
                        onTap: () => _changePassword(context, ref, email),
                      ),
                    if (isAdmin)
                      _Row(
                        icon: Icons.admin_panel_settings_outlined,
                        label: 'แดชบอร์ดเจ้าหน้าที่',
                        onTap: () => context.push('/admin'),
                      ),
                    _Row(
                      icon: Icons.settings_outlined,
                      label: 'ตั้งค่าแอป',
                      onTap: () => context.push('/settings'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () => _confirmLogout(context, ref),
                  icon: const Icon(Icons.logout_outlined),
                  label: const Text('ออกจากระบบ'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.redBorder),
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Center(
                  child: Text(
                    AppConstants.appName,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String? _nameOrNull(FarmerProfile? p) =>
      (p == null || p.name.trim().isEmpty) ? null : p.name.trim();

  static String _fmtRai(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  static DiagnosisRecord _latest(List<DiagnosisRecord> l) =>
      l.reduce((a, b) => a.detectedAt.isAfter(b.detectedAt) ? a : b);

  /// Relative Thai date: วันนี้ / เมื่อวาน / N วันก่อน / d/M/พ.ศ.
  static String _relative(DateTime t) {
    final now = DateTime.now();
    final days = DateTime(now.year, now.month, now.day)
        .difference(DateTime(t.year, t.month, t.day))
        .inDays;
    if (days <= 0) return 'วันนี้';
    if (days == 1) return 'เมื่อวาน';
    if (days < 30) return '$days วันก่อน';
    return '${t.day}/${t.month}/${t.year + 543}';
  }

  /// ยืนยันแล้วส่งลิงก์ตั้งรหัสผ่านใหม่ไปที่อีเมลของบัญชี
  Future<void> _changePassword(
    BuildContext context,
    WidgetRef ref,
    String email,
  ) async {
    final ok = await _confirm(
      context,
      title: 'เปลี่ยนรหัสผ่าน',
      message: 'ส่งลิงก์ตั้งรหัสผ่านใหม่ไปที่ $email ใช่ไหมครับ?',
      action: 'ส่งลิงก์',
    );
    if (ok != true || !context.mounted) return;
    final auth = ref.read(authServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await auth.sendPasswordReset(email);
      messenger.showSnackBar(
        SnackBar(content: Text('ส่งลิงก์ตั้งรหัสผ่านใหม่ไปที่ $email แล้ว')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('ส่งลิงก์ไม่สำเร็จ: $e')),
      );
    }
  }

  /// แสดงกล่องยืนยัน แล้วออกจากระบบจริงตามลำดับเดียวกับหน้าตั้งค่า
  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await _confirm(
      context,
      title: 'ออกจากระบบ',
      message: 'ต้องการออกจากระบบใช่ไหมครับ?',
      action: 'ออกจากระบบ',
      destructive: true,
    );
    if (ok != true || !context.mounted) return;
    // อ่านก่อน await: การ redirect ของ auth จะ unmount หน้านี้หลัง signOut
    final auth = ref.read(authServiceProvider);
    await ref.read(profileControllerProvider.notifier).clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(AppConstants.onboardingKey);
    await auth.signOut();
    if (!context.mounted) return;
    context.go('/onboarding');
  }

  static Future<bool?> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
    bool destructive = false,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('ยกเลิก'),
          ),
          TextButton(
            style: destructive
                ? TextButton.styleFrom(foregroundColor: AppColors.error)
                : null,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
  }
}

/// Gradient header with back/settings buttons and the identity block.
///
/// (ไทย) ส่วนหัวไล่สี: ปุ่มย้อนกลับ/ตั้งค่า อวาตาร์ ชื่อ อีเมล และป้ายสถานะ
class _Header extends StatelessWidget {
  final String name;
  final User? user;
  final bool isAdmin;

  const _Header({
    required this.name,
    required this.user,
    required this.isAdmin,
  });

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final display = trimmed.isEmpty ? 'ชาวนา' : trimmed;
    final email = user?.email;
    final created = user?.metadata.creationTime?.toLocal();
    // epoch (1970) = unknown creation time, so hide the line
    final showSince = created != null && created.year > 2000;
    final white85 = Colors.white.withValues(alpha: 0.85);

    return ProfileHeroHeader(
      title: 'โปรไฟล์ของฉัน',
      trailing: ProfileRoundIconButton(
        icon: Icons.settings_outlined,
        tooltip: 'ตั้งค่า',
        onTap: () => context.push('/settings'),
      ),
      child: Column(
        children: [
          Container(
            width: 76,
            height: 76,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: trimmed.isEmpty
                ? const Icon(Icons.person, color: Colors.white, size: 38)
                : Text(
                    String.fromCharCode(trimmed.runes.first),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
          const SizedBox(height: 10),
          Text(
            display,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (email != null && email.isNotEmpty)
            Text(email, style: TextStyle(color: white85, fontSize: 13)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              _Pill(
                icon: isAdmin
                    ? Icons.admin_panel_settings_outlined
                    : Icons.grass_outlined,
                text: isAdmin ? 'เจ้าหน้าที่ควบคุมคุณภาพ' : 'เกษตรกร',
              ),
              if (user != null)
                user!.emailVerified
                    ? const _Pill(
                        icon: Icons.verified,
                        text: 'ยืนยันอีเมลแล้ว',
                      )
                    : _Pill(
                        icon: Icons.error_outline,
                        text: 'ยังไม่ยืนยันอีเมล',
                        onTap: () => _sendVerification(context, user!),
                      ),
            ],
          ),
          if (showSince) ...[
            const SizedBox(height: 8),
            Text(
              'สมาชิกตั้งแต่ ${_thaiMonths[created.month - 1]} ${created.year + 543}',
              style: TextStyle(color: white85, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _sendVerification(BuildContext context, User user) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await user.sendEmailVerification();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('ส่งอีเมลยืนยันแล้ว กรุณาตรวจกล่องจดหมาย'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('ส่งอีเมลยืนยันไม่สำเร็จ: $e')),
      );
    }
  }
}

/// Small translucent status pill in the header.
class _Pill extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  const _Pill({required this.icon, required this.text, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 14),
              const SizedBox(width: 4),
              Text(
                text,
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Call-to-action shown when no farmer profile exists yet.
class _SetupCta extends StatelessWidget {
  final VoidCallback onTap;
  const _SetupCta({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.greenFill,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ตั้งค่าโปรไฟล์ของคุณ',
            style: TextStyle(
              color: AppColors.greenInk,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'บอกชื่อ จังหวัด และขนาดแปลง เพื่อให้น้องข้าวหอมแนะนำได้ตรงกว่าเดิม',
            style: TextStyle(color: AppColors.greenInk, fontSize: 13),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('เริ่มตั้งค่า'),
          ),
        ],
      ),
    );
  }
}

/// One tappable statistic tile.
class _StatTile extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color fill;
  final Color ink;
  final VoidCallback onTap;

  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
    required this.fill,
    required this.ink,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(
              children: [
                Icon(icon, color: ink, size: 22),
                const SizedBox(height: 6),
                Text(
                  value,
                  style: TextStyle(
                    color: ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(label, style: TextStyle(color: ink, fontSize: 11)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A tappable card row: icon, label, optional value, chevron or custom trailing.
class _Row extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;

  /// Optional second line under [label] for text too long to sit on the
  /// right. (ไทย) บรรทัดย่อยใต้ป้าย ใช้กับข้อความยาว
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  const _Row({
    required this.icon,
    required this.label,
    required this.onTap,
    this.value,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: AppColors.greenFill,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppColors.greenInk, size: 18),
            ),
            const SizedBox(width: 12),
            if (subtitle != null) ...[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (subtitle != null && value != null) ...[
                const SizedBox(width: 12),
                Text(
                  value!,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                  ),
                ),
              ],
            ] else ...[
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: value == null
                    ? const SizedBox.shrink()
                    : Text(
                        value!,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                        ),
                      ),
              ),
            ],
            if (trailing != null)
              trailing!
            else ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right,
                color: AppColors.textMuted,
                size: 20,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
