// ============================================================
// admin_login_screen.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: หน้าเข้าสู่ระบบสำหรับเจ้าหน้าที่/แอดมิน กรอกอีเมล+รหัสผ่าน
// เข้าสู่ระบบด้วย Firebase Auth แล้วตรวจ custom claim admin=true
// ถ้าถูกต้องจะปรับ role ของโปรไฟล์เป็น admin ผ่าน profileControllerProvider (Riverpod)
// บันทึกสถานะ onboarding ลง SharedPreferences และนำทางไป /admin ด้วย go_router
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

const _genericError = 'เกิดข้อผิดพลาด กรุณาลองใหม่';
final _log = Logger();

/// Admin sign-in — Firebase email/password, then the `admin` custom claim
/// is verified (force-refreshed). Non-admin accounts are signed out again.
///
/// วิดเจ็ตหน้าล็อกอินแอดมิน เป็น ConsumerStatefulWidget เพราะต้องเก็บสถานะฟอร์ม
/// (ข้อความที่พิมพ์ ซ่อน/แสดงรหัส กำลังตรวจสอบ) และอ่าน provider ของ Riverpod ได้.
class AdminLoginScreen extends ConsumerStatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  ConsumerState<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

/// State ของหน้าล็อกอินแอดมิน เก็บ controller ช่องรหัสและสถานะต่าง ๆ ของฟอร์ม.
class _AdminLoginScreenState extends ConsumerState<AdminLoginScreen> {
  /// ตัวควบคุมช่องกรอกรหัสแอดมิน (ต้อง dispose เมื่อออกจากหน้า).
  final _emailCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();

  /// true = ซ่อนรหัสเป็นจุด ๆ; กดไอคอนรูปตาเพื่อสลับ.
  bool _obscure = true;

  /// true ระหว่างรอตรวจรหัส ใช้ปิดปุ่มกันกดซ้ำและแสดงวงโหลด.
  bool _submitting = false;

  /// ข้อความ error ใต้ช่องกรอก (null = ไม่มี error).
  String? _error;

  // คืนทรัพยากรของ controller เพื่อป้องกัน memory leak
  @override
  void dispose() {
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  /// เข้าสู่ระบบด้วย Firebase แล้วตรวจสิทธิ์แอดมินจาก custom claim.
  Future<void> _login() async {
    FocusScope.of(context).unfocus();
    final email = _emailCtrl.text.trim();
    final code = _codeCtrl.text;
    if (email.isEmpty || code.isEmpty) {
      setState(() => _error = 'กรุณากรอกอีเมลและรหัสผ่าน');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    final auth = ref.read(authServiceProvider);
    var ok = false;
    String? snack;
    try {
      await auth.signIn(email, code);
      // isAdmin(forceRefresh: true) also updates auth.adminClaim for the router.
      final isAdmin = await auth.isAdmin(forceRefresh: true);
      if (!isAdmin) {
        await auth.signOut();
        if (mounted) setState(() => _error = 'บัญชีนี้ไม่มีสิทธิ์ผู้ดูแลระบบ');
      } else {
        ok = true;
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on FirebaseException catch (e, st) {
      _log.w('Admin login Firebase error', error: e, stackTrace: st);
      snack = _genericError;
    } catch (e, st) {
      _log.w('Admin login failed', error: e, stackTrace: st);
      snack = _genericError;
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
    if (!mounted) return;
    if (snack != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(snack), backgroundColor: AppColors.error),
      );
    }
    if (!ok) return;

    // เป็นแอดมินจริง: เลื่อนสิทธิ์โปรไฟล์ปัจจุบันเป็น admin แล้วจดว่าผ่าน onboarding แล้ว
    await ref.read(profileControllerProvider.notifier).update(role: 'admin');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.onboardingKey, true);
    if (!mounted) return;

    // แจ้งผลสำเร็จด้วย SnackBar สีแอดมิน
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('เข้าสู่ระบบแอดมินสำเร็จ'),
        backgroundColor: AppColors.adminPrimary,
        duration: Duration(milliseconds: 1200),
      ),
    );
    // นำทางไปหน้าแดชบอร์ดแอดมิน (go แทน push เพื่อไม่ให้ย้อนกลับมาหน้านี้)
    context.go('/admin');
  }

  // โครงหน้า: AppBar สีแอดมิน + เนื้อหาเลื่อนได้ (กันคีย์บอร์ดบังเมื่อจอเล็ก)
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('เข้าสู่ระบบแอดมิน'),
        backgroundColor: AppColors.adminPrimary,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              // ไอคอนโลโก้แอดมินด้านบนหน้า
              // Logo tile — rounded square, flat, no elevation.
              Center(
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: AppColors.greenFill,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(
                    Icons.admin_panel_settings,
                    size: 40,
                    color: AppColors.adminPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                // หัวข้อและคำอธิบายสั้น ๆ ว่าหน้านี้ใช้ทำอะไร
                'สำหรับเจ้าหน้าที่ / แอดมิน',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'เข้าสู่ระบบด้วยบัญชีแอดมินเพื่อควบคุมคุณภาพ\nติดป้ายข้อมูล และแผนที่การระบาด',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.5,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                'อีเมล',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  hintText: 'admin@email.com',
                  prefixIcon:
                      Icon(Icons.alternate_email, color: AppColors.primary),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                // ป้ายกำกับ + ช่องกรอกรหัส (ซ่อนได้, กด Enter เพื่อส่ง, พิมพ์แล้วล้าง error)
                'รหัสผ่าน',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _codeCtrl,
                obscureText: _obscure,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _login(),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: InputDecoration(
                  hintText: 'กรอกรหัสผ่าน',
                  prefixIcon: const Icon(
                    Icons.vpn_key_outlined,
                    color: AppColors.primary,
                  ),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscure ? Icons.visibility_off : Icons.visibility,
                      color: AppColors.textMuted,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 22),
              // ปุ่มเข้าสู่ระบบ: ระหว่างตรวจสอบจะปิดปุ่มและแสดงวงโหลด
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _submitting ? null : _login,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.adminPrimary,
                    foregroundColor: Colors.white,
                  ),
                  icon: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.login),
                  label: Text(
                    _submitting ? 'กำลังตรวจสอบ...' : 'เข้าสู่ระบบแอดมิน',
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // ข้อความเตือนด้านล่างว่าเฉพาะเจ้าหน้าที่ที่ได้รับอนุญาต
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 14,
                    color: AppColors.textMuted,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'เฉพาะเจ้าหน้าที่ที่ได้รับอนุญาตเท่านั้น',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
