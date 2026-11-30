// ============================================================
// app.dart
// ------------------------------------------------------------
// วิดเจ็ตรากของแอป (RiceSmartApp) ตั้งค่า MaterialApp.router: ธีม, เราเตอร์ go_router,
// ภาษา/โลคัลไลเซชันภาษาไทย ถูกเรียกจาก main.dart
// อ่านเราเตอร์จาก config/router.dart และธีมจาก core/theme/app_theme.dart
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'config/router.dart';
import 'core/theme/app_theme.dart';

/// วิดเจ็ตรากของแอป เป็น ConsumerWidget เพื่อให้ ref.watch provider ของ Riverpod ได้
class RiceSmartApp extends ConsumerWidget {
  const RiceSmartApp({super.key});

  @override
  // ดึง GoRouter จาก provider — ถ้าเราเตอร์เปลี่ยน แอปจะสร้างใหม่ตามอัตโนมัติ
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    // ใช้ MaterialApp.router เพื่อให้ go_router ควบคุมการนำทางทั้งหมด
    return MaterialApp.router(
      title: 'RiceSmart - น้องข้าวหอม',
      debugShowCheckedModeBanner: false,
      // ธีมสว่างเป็นหลัก; ล็อก themeMode เป็น light (ธีมมืดมีไว้ก่อนแต่ยังไม่ใช้)
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.light,
      routerConfig: router,
      // ตัวแปลข้อความมาตรฐานของ Flutter (ปฏิทิน ปุ่ม ฯลฯ) ให้แสดงเป็นภาษาท้องถิ่น
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // ภาษาที่รองรับ: ไทย (หลัก) และอังกฤษ — ตั้งค่าเริ่มต้นเป็นไทยด้านล่าง
      supportedLocales: const [
        Locale('th', 'TH'),
        Locale('en', 'US'),
      ],
      locale: const Locale('th', 'TH'),
    );
  }
}
