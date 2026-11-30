// ============================================================
// profile_widgets.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: วิดเจ็ตที่ใช้ร่วมกันของหน้าโปรไฟล์และหน้าแก้ไขโปรไฟล์
//   ส่วนหัวไล่สี ปุ่มกลมโปร่งแสง หัวข้อส่วน และการ์ดเส้นขอบบาง
//   เพื่อให้สองหน้าดูเป็นผลิตภัณฑ์เดียวกัน
// ============================================================
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Translucent white round icon button (same look as the dashboard).
///
/// (ไทย) ปุ่มไอคอนกลมสีขาวโปร่งแสง ใช้บนส่วนหัวไล่สี
class ProfileRoundIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const ProfileRoundIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.18),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, color: Colors.white, size: 22),
        onPressed: onTap,
      ),
    );
  }
}

/// Gradient hero header: top row (back button, title, optional trailing)
/// followed by a [child] slot.
///
/// (ไทย) ส่วนหัวไล่สี: แถวบน (ปุ่มย้อนกลับ ชื่อหน้า ปุ่มท้าย) และเนื้อหาด้านล่างผ่าน child
class ProfileHeroHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final Widget child;

  const ProfileHeroHeader({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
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
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: Column(
            children: [
              Row(
                children: [
                  ProfileRoundIconButton(
                    icon: Icons.arrow_back,
                    tooltip: 'ย้อนกลับ',
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const Spacer(),
                  if (trailing != null) trailing!,
                ],
              ),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Section heading with optional trailing action.
///
/// (ไทย) หัวข้อส่วน พร้อมปุ่มด้านท้าย (ถ้ามี)
class ProfileSectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const ProfileSectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        height: 32,
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

/// Flat white card with hairline border; children are separated by dividers.
///
/// (ไทย) การ์ดสีขาวเรียบ เส้นขอบบาง คั่นแต่ละแถวด้วยเส้นแบ่ง
class ProfileCard extends StatelessWidget {
  final List<Widget> children;
  const ProfileCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.border),
            children[i],
          ],
        ],
      ),
    );
  }
}
