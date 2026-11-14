import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/farmer_profile.dart';
import '../providers/profile_providers.dart';
import 'edit_profile_screen.dart';

/// Profile overview screen.
///
/// Read-only summary of the farmer: identity, farm stats, contact details,
/// settings shortcuts, and activity. The edit pencil (and the header itself)
/// opens [EditProfileScreen], which owns the actual form and Pasadee
/// personalization fields.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _openEdit(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ออกจากระบบ'),
        content: const Text('ต้องการออกจากระบบใช่ไหมครับ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('ยกเลิก'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ออกจากระบบ'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    context.go('/onboarding');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('โปรไฟล์ของฉัน'),
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'ตั้งค่า',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _ProfileCard(profile: profile, onEdit: () => _openEdit(context)),
            const SizedBox(height: 20),
            const _SectionLabel('ข้อมูลการติดต่อ'),
            const SizedBox(height: 8),
            _InfoCard(
              rows: [
                _InfoRow(
                  icon: Icons.phone_outlined,
                  label: 'เบอร์โทรศัพท์',
                  value: '08X-XXX-XXXX',
                  onTap: () => _openEdit(context),
                ),
                _InfoRow(
                  icon: Icons.email_outlined,
                  label: 'อีเมล',
                  value: 'chawna@example.com',
                  onTap: () => _openEdit(context),
                ),
                _InfoRow(
                  icon: Icons.location_on_outlined,
                  label: 'ที่อยู่',
                  value: profile?.provinceTh == null
                      ? 'ยังไม่ระบุ'
                      : 'จ.${profile!.provinceTh}',
                  onTap: () => _openEdit(context),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const _SectionLabel('กิจกรรมของฉัน'),
            const SizedBox(height: 8),
            _InfoCard(
              rows: [
                _InfoRow(
                  icon: Icons.history,
                  label: 'ประวัติการวินิจฉัย',
                  onTap: () => context.push('/history'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const _SectionLabel('การตั้งค่า'),
            const SizedBox(height: 8),
            _InfoCard(
              rows: [
                _InfoRow(
                  icon: Icons.language_outlined,
                  label: 'ภาษา',
                  value: (profile?.language ?? 'th') == 'en' ? 'English' : 'ไทย',
                  onTap: () => context.push('/settings'),
                ),
                _InfoRow(
                  icon: Icons.notifications_outlined,
                  label: 'การแจ้งเตือน',
                  value: 'เปิด',
                  onTap: () => context.push('/settings'),
                ),
                _InfoRow(
                  icon: Icons.lock_outline,
                  label: 'ความเป็นส่วนตัว',
                  onTap: () => context.push('/settings'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const _SectionLabel('สรุปกิจกรรม'),
            const SizedBox(height: 8),
            const _ActivityCard(),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: () => _confirmLogout(context, ref),
              icon: const Icon(Icons.logout),
              label: const Text('ออกจากระบบ'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.redBorder),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// Identity card: avatar (with edit badge), name + verified, role, location,
/// membership, and the two farm-stat tiles.
class _ProfileCard extends StatelessWidget {
  final FarmerProfile? profile;
  final VoidCallback onEdit;
  const _ProfileCard({required this.profile, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final name = (profile?.name.trim().isNotEmpty ?? false)
        ? profile!.name
        : 'ชาวนา';
    final role = profile?.isAdmin == true ? 'เจ้าหน้าที่ควบคุมคุณภาพ' : 'เกษตรกร';
    final province = profile?.provinceTh;
    final size = profile?.farmSizeRai;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: onEdit,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        color: AppColors.greenFill,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.person,
                          color: AppColors.primaryDark, size: 34,),
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.surface, width: 2),
                        ),
                        child: const Icon(Icons.edit,
                            color: Colors.white, size: 12,),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        const Icon(Icons.verified,
                            color: AppColors.primary, size: 18,),
                      ],
                    ),
                    Text(
                      role,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.location_on_outlined,
                            size: 14, color: AppColors.textMuted,),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            province == null ? 'ยังไม่ระบุจังหวัด' : 'จ.$province',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Text(
                      'สมาชิกตั้งแต่ 15 พ.ค. 2567',
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  icon: Icons.spa_outlined,
                  label: 'พื้นที่เพาะปลูก (ไร่)',
                  value: size == null ? '—' : size.toStringAsFixed(2),
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: _StatTile(
                  icon: Icons.grid_view_outlined,
                  label: 'แปลงนา',
                  value: '3 แปลง',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _StatTile(
      {required this.icon, required this.label, required this.value,});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.greenFill,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Icon(icon, color: AppColors.greenInk, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.textSecondary,),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppColors.greenInk,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: AppColors.textSecondary,
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final List<_InfoRow> rows;
  const _InfoCard({required this.rows});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            rows[i],
            if (i != rows.length - 1)
              const Divider(height: 1, color: AppColors.border),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback? onTap;
  const _InfoRow({
    required this.icon,
    required this.label,
    this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: AppColors.greenFill,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 17, color: AppColors.primaryDark),
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: const TextStyle(
                  fontSize: 14, color: AppColors.textSecondary,),
            ),
            const Spacer(),
            if (value != null)
              Flexible(
                child: Text(
                  value!,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      fontSize: 13, color: AppColors.textPrimary,),
                ),
              ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right,
                size: 20, color: AppColors.textMuted,),
          ],
        ),
      ),
    );
  }
}

/// Activity summary — four counters on a soft green fill.
class _ActivityCard extends StatelessWidget {
  const _ActivityCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.greenFill,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      child: const Row(
        children: [
          _ActivityStat(
              icon: Icons.description_outlined,
              value: '24',
              label: 'คำแนะนำที่ได้รับ',),
          _ActivityStat(
              icon: Icons.chat_bubble_outline, value: '8', label: 'สอบถาม',),
          _ActivityStat(
              icon: Icons.bookmark_border,
              value: '5',
              label: 'บทความที่บันทึก',),
          _ActivityStat(
              icon: Icons.thumb_up_outlined, value: '12', label: 'ถูกใจ',),
        ],
      ),
    );
  }
}

class _ActivityStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  const _ActivityStat(
      {required this.icon, required this.value, required this.label,});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: AppColors.greenInk, size: 22),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: AppColors.greenInk,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
