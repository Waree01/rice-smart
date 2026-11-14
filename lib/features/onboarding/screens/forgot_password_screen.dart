import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';

/// ลืมรหัสผ่าน — ผู้ใช้กรอกอีเมลเพื่อให้ระบบส่งรหัส PIN ไปยังอีเมล
/// แล้วยืนยัน PIN และตั้งรหัสผ่านใหม่.
///
/// ยังไม่มี backend จึงจำลองการส่งอีเมลแบบเดียวกับ flow อื่นในแอป — สุ่ม PIN
/// 6 หลักไว้ฝั่ง client และแสดงเป็นใบ้สำหรับเดโม. เมื่อต่อ backend จริง
/// (Firebase Auth / API) ให้แทนที่ [_sendPin] และ [_verifyPin] ด้วยการเรียก
/// เซิร์ฟเวอร์ และลบกล่องใบ้ PIN ออก.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

enum _Step { enterEmail, enterPin, resetPassword }

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  final _emailKey = GlobalKey<FormState>();
  final _pinKey = GlobalKey<FormState>();
  final _passwordKey = GlobalKey<FormState>();

  _Step _step = _Step.enterEmail;
  bool _obscure = true;
  bool _submitting = false;

  // PIN ที่ "ส่ง" ให้ผู้ใช้ (เดโม — จริง ๆ จะถูกสร้างและตรวจที่ backend).
  String? _sentPin;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _pinCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  String? _validateEmail(String? v) {
    final value = (v ?? '').trim();
    if (value.isEmpty) return 'กรุณากรอกอีเมล';
    final isEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);
    if (!isEmail) return 'รูปแบบอีเมลไม่ถูกต้อง';
    return null;
  }

  String? _validatePassword(String? v) {
    final value = v ?? '';
    if (value.isEmpty) return 'กรุณากรอกรหัสผ่าน';
    if (value.length < 6) return 'รหัสผ่านต้องยาวอย่างน้อย 6 ตัวอักษร';
    return null;
  }

  Future<void> _sendPin() async {
    FocusScope.of(context).unfocus();
    if (!_emailKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    // จำลองการส่งอีเมล.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;

    // TODO(auth): เรียก backend ให้ส่ง PIN จริงไปยังอีเมล แทนการสุ่มฝั่ง client.
    final pin = (Random().nextInt(900000) + 100000).toString();

    setState(() {
      _sentPin = pin;
      _step = _Step.enterPin;
      _submitting = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('ส่งรหัส PIN ไปยัง ${_emailCtrl.text.trim()} แล้ว'),
        backgroundColor: AppColors.success,
        duration: const Duration(milliseconds: 1600),
      ),
    );
  }

  Future<void> _resendPin() async {
    // สุ่ม PIN ใหม่และ "ส่ง" อีกครั้ง.
    setState(() => _sentPin = (Random().nextInt(900000) + 100000).toString());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('ส่งรหัส PIN ใหม่ไปยัง ${_emailCtrl.text.trim()} แล้ว'),
        backgroundColor: AppColors.success,
        duration: const Duration(milliseconds: 1600),
      ),
    );
  }

  Future<void> _verifyPin() async {
    FocusScope.of(context).unfocus();
    if (!_pinKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;

    // TODO(auth): ตรวจสอบ PIN กับ backend แทนการเทียบฝั่ง client.
    if (_pinCtrl.text.trim() != _sentPin) {
      setState(() => _submitting = false);
      _pinKey.currentState!.validate();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('รหัส PIN ไม่ถูกต้อง'),
          backgroundColor: AppColors.error,
          duration: Duration(milliseconds: 1400),
        ),
      );
      return;
    }

    setState(() {
      _step = _Step.resetPassword;
      _submitting = false;
    });
  }

  Future<void> _resetPassword() async {
    FocusScope.of(context).unfocus();
    if (!_passwordKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;

    // TODO(auth): บันทึกรหัสผ่านใหม่ผ่าน backend.
    setState(() => _submitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('ตั้งรหัสผ่านใหม่สำเร็จ กรุณาเข้าสู่ระบบอีกครั้ง'),
        backgroundColor: AppColors.success,
        duration: Duration(milliseconds: 1600),
      ),
    );
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/onboarding');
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
          child: switch (_step) {
            _Step.enterEmail => _buildEmailStep(),
            _Step.enterPin => _buildPinStep(),
            _Step.resetPassword => _buildResetStep(),
          },
        ),
      ),
    );
  }

  Widget _header(IconData icon, String title, String subtitle) {
    return Column(
      children: [
        const SizedBox(height: 8),
        Center(
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: AppColors.greenFill,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(icon, size: 40, color: AppColors.primaryDarker),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.textSecondary,
            height: 1.5,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 26),
      ],
    );
  }

  Widget _primaryButton(String label, VoidCallback onTap) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _submitting ? null : onTap,
        child: _submitting
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(label),
      ),
    );
  }

  Widget _buildEmailStep() {
    return Form(
      key: _emailKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(
            Icons.lock_reset,
            'รีเซ็ตรหัสผ่าน',
            'กรอกอีเมลที่ใช้สมัคร ระบบจะส่งรหัส PIN\nสำหรับยืนยันตัวตนไปยังอีเมลของคุณ',
          ),
          const Text(
            'อีเมล',
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: _validateEmail,
            onFieldSubmitted: (_) => _sendPin(),
            decoration: _inputDecoration(
              hint: 'name@email.com',
              icon: Icons.alternate_email,
            ),
          ),
          const SizedBox(height: 22),
          _primaryButton('ส่งรหัส PIN', _sendPin),
        ],
      ),
    );
  }

  Widget _buildPinStep() {
    return Form(
      key: _pinKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(
            Icons.mark_email_read_outlined,
            'กรอกรหัส PIN',
            'เราได้ส่งรหัส PIN 6 หลักไปยัง\n${_emailCtrl.text.trim()}',
          ),
          if (_sentPin != null) _demoHint(),
          const Text(
            'รหัส PIN',
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _pinCtrl,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            maxLength: 6,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            validator: (v) {
              final value = (v ?? '').trim();
              if (value.isEmpty) return 'กรุณากรอกรหัส PIN';
              if (value.length != 6) return 'รหัส PIN ต้องมี 6 หลัก';
              return null;
            },
            onFieldSubmitted: (_) => _verifyPin(),
            decoration: _inputDecoration(
              hint: 'รหัส 6 หลัก',
              icon: Icons.password,
            ).copyWith(counterText: ''),
          ),
          const SizedBox(height: 22),
          _primaryButton('ยืนยันรหัส PIN', _verifyPin),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: _submitting ? null : _resendPin,
              child: const Text('ส่งรหัส PIN อีกครั้ง'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResetStep() {
    return Form(
      key: _passwordKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(
            Icons.lock_outline,
            'ตั้งรหัสผ่านใหม่',
            'ยืนยันตัวตนสำเร็จ\nกรุณาตั้งรหัสผ่านใหม่สำหรับบัญชีของคุณ',
          ),
          const Text(
            'รหัสผ่านใหม่',
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _passwordCtrl,
            obscureText: _obscure,
            textInputAction: TextInputAction.next,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: _validatePassword,
            decoration: _inputDecoration(
              hint: 'อย่างน้อย 6 ตัวอักษร',
              icon: Icons.lock_outline,
            ).copyWith(
              suffixIcon: IconButton(
                icon: Icon(
                  _obscure ? Icons.visibility_off : Icons.visibility,
                  color: AppColors.textMuted,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'ยืนยันรหัสผ่านใหม่',
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _confirmCtrl,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: (v) =>
                v != _passwordCtrl.text ? 'รหัสผ่านไม่ตรงกัน' : null,
            onFieldSubmitted: (_) => _resetPassword(),
            decoration: _inputDecoration(
              hint: 'กรอกรหัสผ่านใหม่อีกครั้ง',
              icon: Icons.lock_outline,
            ),
          ),
          const SizedBox(height: 22),
          _primaryButton('บันทึกรหัสผ่านใหม่', _resetPassword),
        ],
      ),
    );
  }

  /// กล่องใบ้ PIN สำหรับเดโม — ลบออกเมื่อต่อการส่งอีเมลจริง.
  Widget _demoHint() {
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.greenFill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline,
            size: 18,
            color: AppColors.greenInk,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'เดโม: รหัส PIN ของคุณคือ $_sentPin',
              style: const TextStyle(
                color: AppColors.greenInk,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon, color: AppColors.primary),
    );
  }
}
