// ============================================================
// signup_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าแรกของ onboarding สำหรับสมัครสมาชิก/เข้าสู่ระบบด้วยอีเมลหรือเบอร์โทร
// มีสวิตช์สลับโหมด ตรวจความถูกต้องของฟอร์ม
// และทางเข้าไปหน้าแอดมิน/ลืมรหัสผ่าน ใช้ Firebase Auth (อีเมล/รหัสผ่าน) จริง แล้วบันทึกชื่อลงโปรไฟล์ในเครื่อง
// (profileControllerProvider) แล้วไปหน้า setup_profile_screen.dart ผ่าน go_router
// ============================================================

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../profile/providers/profile_providers.dart';

/// Sign-up / sign-in entry (mockup screen 1).
///
/// Email + password form with a สมัคร ⇄ เข้าสู่ระบบ toggle and field
/// validation, backed by Firebase Auth via [AuthService]. [initialSignIn]
/// opens the screen in sign-in mode (route `/onboarding/login`).
///
/// วิดเจ็ตหน้าสมัคร/เข้าสู่ระบบ ใช้ ConsumerStatefulWidget เพื่อเขียนชื่อลงโปรไฟล์ผ่าน Riverpod.
class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key, this.initialSignIn = false});

  /// Start in sign-in mode instead of sign-up.
  final bool initialSignIn;

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

const _genericError = 'เกิดข้อผิดพลาด กรุณาลองใหม่';
final _log = Logger();

/// โหมดของฟอร์ม: สมัครสมาชิกใหม่ หรือเข้าสู่ระบบ (ฟอร์มเดียวกัน แสดงช่องต่างกัน).
enum _AuthMode { signUp, signIn }

/// State ของหน้าสมัคร เก็บ controller ของทุกช่อง โหมดปัจจุบัน และสถานะกำลังส่ง.
class _SignupScreenState extends ConsumerState<SignupScreen> {
  /// key ของ Form ใช้เรียก validate()/reset() ทั้งฟอร์มพร้อมกัน.
  final _formKey = GlobalKey<FormState>();
  // controller ของช่องชื่อ, อีเมล/เบอร์โทร, รหัสผ่าน และยืนยันรหัสผ่าน
  final _nameCtrl = TextEditingController();
  final _identityCtrl = TextEditingController(); // email or phone
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  /// โหมดปัจจุบัน (เริ่มที่สมัครสมาชิก).
  late _AuthMode _mode =
      widget.initialSignIn ? _AuthMode.signIn : _AuthMode.signUp;

  /// ซ่อน/แสดงรหัสผ่าน (ใช้ร่วมกันทั้งช่องรหัสผ่านและช่องยืนยัน).
  bool _obscure = true;

  /// true ระหว่างส่งฟอร์ม ใช้ปิดปุ่มและแสดงวงโหลด.
  bool _submitting = false;

  /// ทางลัดสำหรับเช็กว่าตอนนี้เป็นโหมดสมัครสมาชิกหรือไม่.
  bool get _isSignUp => _mode == _AuthMode.signUp;

  // คืนทรัพยากรของ controller ทั้งหมด
  @override
  void dispose() {
    _nameCtrl.dispose();
    _identityCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  /// สลับโหมดสมัคร/เข้าสู่ระบบ และรีเซ็ตฟอร์มเพื่อล้าง error เก่า.
  void _switchMode(_AuthMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _formKey.currentState?.reset();
    });
  }

  /// ตรวจช่องอีเมล: ต้องเป็นอีเมลรูปแบบถูกต้อง.
  String? _validateIdentity(String? v) {
    final value = (v ?? '').trim();
    if (value.isEmpty) return 'กรุณากรอกอีเมล';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value)) {
      return 'รูปแบบอีเมลไม่ถูกต้อง';
    }
    return null;
  }

  /// ตรวจรหัสผ่าน: ห้ามว่าง และยาวอย่างน้อย 6 ตัวอักษร.
  String? _validatePassword(String? v) {
    final value = v ?? '';
    if (value.isEmpty) return 'กรุณากรอกรหัสผ่าน';
    if (value.length < 6) return 'รหัสผ่านต้องยาวอย่างน้อย 6 ตัวอักษร';
    return null;
  }

  /// ส่งฟอร์ม: ตรวจทุกช่อง -> สมัคร/เข้าสู่ระบบด้วย Firebase Auth -> บันทึกชื่อลงโปรไฟล์
  /// -> ไปหน้าตั้งค่าโปรไฟล์ (สมัครใหม่) หรือหน้าแรก (เข้าสู่ระบบ).
  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    final auth = ref.read(authServiceProvider);
    final email = _identityCtrl.text.trim();
    final name = _nameCtrl.text.trim();
    String? error;
    try {
      if (_isSignUp) {
        await auth.signUp(email, _passwordCtrl.text, name);
        await ref.read(profileControllerProvider.notifier).update(name: name);
      } else {
        final user = await auth.signIn(email, _passwordCtrl.text);
        final display = user.displayName;
        if (display != null && display.isNotEmpty) {
          await ref
              .read(profileControllerProvider.notifier)
              .update(name: display);
        }
      }
    } on AuthException catch (e) {
      error = e.message;
    } on FirebaseException catch (e, st) {
      _log.w('Auth Firebase error', error: e, stackTrace: st);
      error = _genericError;
    } catch (e, st) {
      _log.w('Auth failed', error: e, stackTrace: st);
      error = _genericError;
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_isSignUp ? 'สมัครสมาชิกสำเร็จ' : 'เข้าสู่ระบบสำเร็จ'),
        backgroundColor: AppColors.success,
        duration: const Duration(milliseconds: 1200),
      ),
    );
    if (_isSignUp) {
      // ใช้ push เพื่อให้ย้อนกลับมาแก้ได้
      context.push('/onboarding/setup');
    } else {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(AppConstants.onboardingKey, true);
      if (!mounted) return;
      context.go('/');
    }
  }

  // โครงหน้า: เนื้อหาเลื่อนได้ ห่อด้วย Form เพื่อ validate ทุกช่องพร้อมกัน
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                const SizedBox(height: 8),
                // โลโก้แอป ชื่อแอป และคำโปรยด้านบน
                // Logo tile — rounded square with greenFill bg + primaryDarker icon.
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppColors.greenFill,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(
                    Icons.spa,
                    size: 38,
                    color: AppColors.primaryDarker,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  AppConstants.appName,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'ผู้ช่วยชาวนาอัจฉริยะ · วินิจฉัยโรคข้าว',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    height: 1.4,
                    fontSize: 13,
                  ),
                ),
                const Text(
                  'ศัตรูพืช',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    height: 1.4,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 24),
                // สวิตช์สลับ สมัครสมาชิก / เข้าสู่ระบบ
                _ModeToggle(mode: _mode, onChanged: _switchMode),
                const SizedBox(height: 20),
                // ช่องชื่อผู้ใช้งาน แสดงเฉพาะโหมดสมัครสมาชิก
                if (_isSignUp) ...[
                  _Field(
                    controller: _nameCtrl,
                    label: 'ชื่อผู้ใช้งาน',
                    hint: 'เช่น ลุงสมชาย ชาวนา',
                    icon: Icons.person_outline,
                    textInputAction: TextInputAction.next,
                    validator: (v) => (v ?? '').trim().isEmpty
                        ? 'กรุณากรอกชื่อผู้ใช้งาน'
                        : null,
                  ),
                  const SizedBox(height: 14),
                ],
                // ช่องอีเมลหรือเบอร์โทร พร้อม validator
                _Field(
                  controller: _identityCtrl,
                  label: 'อีเมล',
                  hint: 'name@email.com',
                  icon: Icons.alternate_email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  validator: _validateIdentity,
                ),
                const SizedBox(height: 14),
                // ช่องรหัสผ่าน พร้อมปุ่มสลับซ่อน/แสดง (โหมดเข้าสู่ระบบกด Enter เพื่อส่งได้เลย)
                _Field(
                  controller: _passwordCtrl,
                  label: 'รหัสผ่าน',
                  hint: 'อย่างน้อย 6 ตัวอักษร',
                  icon: Icons.lock_outline,
                  obscure: _obscure,
                  textInputAction:
                      _isSignUp ? TextInputAction.next : TextInputAction.done,
                  onSubmitted: _isSignUp ? null : (_) => _submit(),
                  validator: _validatePassword,
                  suffix: IconButton(
                    icon: Icon(
                      _obscure ? Icons.visibility_off : Icons.visibility,
                      color: AppColors.textMuted,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                // ลิงก์ "ลืมรหัสผ่าน?" แสดงเฉพาะโหมดเข้าสู่ระบบ
                if (!_isSignUp)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () =>
                          context.push('/onboarding/forgot-password'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'ลืมรหัสผ่าน?',
                        style: TextStyle(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                if (_isSignUp) ...[
                  const SizedBox(height: 14),
                  // ช่องยืนยันรหัสผ่าน แสดงเฉพาะโหมดสมัครสมาชิก ต้องตรงกับช่องรหัสผ่าน
                  _Field(
                    controller: _confirmCtrl,
                    label: 'ยืนยันรหัสผ่าน',
                    hint: 'กรอกรหัสผ่านอีกครั้ง',
                    icon: Icons.lock_outline,
                    obscure: _obscure,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    validator: (v) =>
                        v != _passwordCtrl.text ? 'รหัสผ่านไม่ตรงกัน' : null,
                  ),
                ],
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    // ปุ่มส่งฟอร์ม: ปิดและแสดงวงโหลดระหว่างรอ
                    onPressed: _submitting ? null : _submit,
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(_isSignUp ? 'สมัครสมาชิก' : 'เข้าสู่ระบบ'),
                  ),
                ),
                const SizedBox(height: 22),
                // ทางเข้าหน้าเข้าสู่ระบบสำหรับเจ้าหน้าที่/แอดมิน
                TextButton.icon(
                  onPressed: () => context.push('/admin/login'),
                  icon: const Icon(
                    Icons.admin_panel_settings_outlined,
                    size: 18,
                    color: AppColors.adminPrimary,
                  ),
                  label: const Text(
                    'เข้าสู่ระบบสำหรับเจ้าหน้าที่ / แอดมิน',
                    style: TextStyle(
                      color: AppColors.adminPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// สมัครสมาชิก ⇄ เข้าสู่ระบบ segmented toggle.
// (วิดเจ็ตย่อยสำหรับสวิตช์โหมด รับโหมดปัจจุบันและ callback เมื่อเปลี่ยน)
class _ModeToggle extends StatelessWidget {
  final _AuthMode mode;
  final ValueChanged<_AuthMode> onChanged;

  const _ModeToggle({required this.mode, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          _segment('สมัครสมาชิก', _AuthMode.signUp),
          _segment('เข้าสู่ระบบ', _AuthMode.signIn),
        ],
      ),
    );
  }

  /// ปุ่มย่อยหนึ่งช่องของสวิตช์ ช่องที่ถูกเลือกจะมีพื้นขาวและขอบ.
  Widget _segment(String label, _AuthMode value) {
    final selected = mode == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: selected ? Border.all(color: AppColors.border) : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: selected ? AppColors.primaryDark : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Labelled text field used across the auth form.
// (ช่องกรอกแบบมีป้ายกำกับ รับ validator/ไอคอน/ปุ่มท้ายช่องจากภายนอก ลดโค้ดซ้ำในฟอร์ม)
class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final bool obscure;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final String? Function(String?)? validator;

  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.textInputAction,
    this.onSubmitted,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w500,
            color: AppColors.textSecondary,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          obscureText: obscure,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          onFieldSubmitted: onSubmitted,
          validator: validator,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, color: AppColors.primary),
            suffixIcon: suffix,
          ),
        ),
      ],
    );
  }
}
