// ============================================================
// forgot_password_screen.dart
// ------------------------------------------------------------
// หน้ารีเซ็ตรหัสผ่านขั้นตอนเดียว: กรอกอีเมล -> Firebase ส่งลิงก์รีเซ็ตไปที่อีเมล
// เปิดจากลิงก์ "ลืมรหัสผ่าน?" ในหน้า signup_screen.dart
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_colors.dart';

/// Forgot password — single step: email -> Firebase password-reset email.
///
/// (ไทย) ผู้ใช้กรอกอีเมล ระบบส่งลิงก์รีเซ็ตรหัสผ่านให้ทางอีเมล
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  bool _submitting = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  String? _validateEmail(String? v) {
    final value = (v ?? '').trim();
    if (value.isEmpty) return 'กรุณากรอกอีเมล';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value)) {
      return 'รูปแบบอีเมลไม่ถูกต้อง';
    }
    return null;
  }

  /// ส่งลิงก์รีเซ็ตรหัสผ่านผ่าน Firebase Auth.
  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(authServiceProvider).sendPasswordReset(_emailCtrl.text);
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _sent = true;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('ลืมรหัสผ่าน'),
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 16),
                const Text(
                  'กรอกอีเมลที่ใช้สมัคร ระบบจะส่งลิงก์สำหรับตั้งรหัสผ่านใหม่ให้',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _send(),
                  validator: _validateEmail,
                  decoration: InputDecoration(
                    labelText: 'อีเมล',
                    hintText: 'name@email.com',
                    prefixIcon: const Icon(
                      Icons.alternate_email,
                      color: AppColors.primary,
                    ),
                    errorText: _error,
                  ),
                ),
                const SizedBox(height: 20),
                if (_sent)
                  const Text(
                    'ส่งลิงก์รีเซ็ตรหัสผ่านไปที่อีเมลแล้ว',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.success,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _submitting ? null : _send,
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(_sent ? 'ส่งอีกครั้ง' : 'ส่งลิงก์รีเซ็ตรหัสผ่าน'),
                ),
                TextButton(
                  onPressed: () => context.canPop()
                      ? context.pop()
                      : context.go('/onboarding'),
                  child: const Text('กลับไปหน้าเข้าสู่ระบบ'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
