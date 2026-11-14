import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../profile/providers/profile_providers.dart';

/// Display-name + province setup (mockup screen 2).
///
/// Saves a [FarmerProfile] and flips the `onboarding_complete` flag so
/// the dashboard stops redirecting here. Province is optional.
class SetupProfileScreen extends ConsumerStatefulWidget {
  const SetupProfileScreen({super.key});

  @override
  ConsumerState<SetupProfileScreen> createState() => _SetupProfileScreenState();
}

class _SetupProfileScreenState extends ConsumerState<SetupProfileScreen> {
  final _nameCtrl = TextEditingController();
  final _provinceCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // Prefill from the name captured during sign-up so the flow continues
    // seamlessly; the user can still edit it here.
    final existing = ref.read(profileControllerProvider);
    if (existing != null && existing.name.isNotEmpty) {
      _nameCtrl.text = existing.name;
      _provinceCtrl.text = existing.provinceTh ?? '';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _provinceCtrl.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณาตั้งชื่อผู้ใช้งานก่อนครับ')),
      );
      return;
    }
    setState(() => _saving = true);
    final province = _provinceCtrl.text.trim();
    await ref.read(profileControllerProvider.notifier).update(
          name: name,
          provinceTh: province.isEmpty ? null : province,
        );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.onboardingKey, true);
    if (!mounted) return;
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ตั้งชื่อผู้ใช้งาน'),
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              // Avatar tile — round with tealFill background and tealInk icon.
              Center(
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: const BoxDecoration(
                    color: AppColors.tealFill,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.person_outline,
                    size: 40,
                    color: AppColors.tealInk,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'ตั้งชื่อที่จะแสดงในแอป\nเปลี่ยนภายหลังได้',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textMuted,
                  height: 1.5,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                'ชื่อผู้ใช้งาน',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _nameCtrl,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  hintText: 'เช่น ลุงสมชาย ชาวนา',
                  prefixIcon:
                      Icon(Icons.person_outline, color: AppColors.primary),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'จังหวัด (ไม่บังคับ)',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _provinceCtrl,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _finish(),
                decoration: const InputDecoration(
                  hintText: 'เช่น ปทุมธานี',
                  prefixIcon: Icon(
                    Icons.location_on_outlined,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : _finish,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check),
                  label: const Text('เริ่มใช้งาน'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
