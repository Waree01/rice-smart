// ============================================================
// core/theme/app_theme.dart
// ------------------------------------------------------------
// ธีมของแอป (Material 3) กำหนดหน้าตามาตรฐานของ AppBar, ปุ่ม, การ์ด, ช่องกรอก, ชิป,
// แถบนำทางล่าง และ TextTheme โดยดึงสีจาก app_colors.dart และใช้ฟอนต์ NotoSansThai
// ถูกส่งให้ MaterialApp ใน app.dart
// ============================================================

import 'package:flutter/material.dart';
import 'app_colors.dart';

/// RiceSmart app theme.
///
/// A flat, modern design system: warm-paper background, white cards with a
/// single hairline border (no drop shadows), medium-weight (w500) headings
/// rather than heavy bold, an 8/12px radius scale, and a three-step text
/// hierarchy. Section screens override the app-bar colour locally.
///
/// (ภาษาไทย) ที่รวมธีมสว่าง/มืดของแอป — สร้างอินสแตนซ์ไม่ได้ ใช้ผ่าน getter แบบ static
class AppTheme {
  AppTheme._();

  /// ชื่อฟอนต์ภาษาไทยที่ลงทะเบียนไว้ใน pubspec.yaml
  static const String _font = 'NotoSansThai';

  /// ธีมสว่าง (ธีมหลักที่ใช้จริง) สร้างชุดสีจากสีเขียวแบรนด์ แล้วทับด้วยสีที่ดีไซน์กำหนด
  static ThemeData get lightTheme {
    // สร้าง ColorScheme จาก seed color แล้ว override ค่าสำคัญให้ตรงตามดีไซน์
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppColors.primary,
      surface: AppColors.surface,
      surfaceContainerLowest: AppColors.surface,
      surfaceContainerLow: AppColors.background,
      onSurface: AppColors.textPrimary,
      error: AppColors.error,
      outlineVariant: AppColors.border,
    );

    // ประกอบ ThemeData: ฟอนต์ พื้นหลัง และธีมของแต่ละคอมโพเนนต์
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: _font,
      scaffoldBackgroundColor: AppColors.background,
      splashFactory: InkSparkle.splashFactory,

      // Headers: deep paddy green, flat, with the section title weight 500.
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        titleTextStyle: TextStyle(
          fontFamily: _font,
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w500,
        ),
      ),

      // การ์ด: แบนไม่มีเงา ใช้เส้นขอบบางแทน
      // Flat cards: white, hairline border, no shadow.
      cardTheme: CardThemeData(
        elevation: 0,
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border),
        ),
      ),

      // เส้นแบ่ง
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),

      // ธีมปุ่มแต่ละชนิด: ElevatedButton (ปุ่มหลักสีเขียว), OutlinedButton (ปุ่มขอบ),
      // TextButton (ปุ่มข้อความ), FilledButton — ใช้ความสูงขั้นต่ำ 48 และมุมโค้ง 10 ให้แตะง่าย
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: const TextStyle(
            fontFamily: _font,
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          backgroundColor: AppColors.surface,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          side: const BorderSide(color: AppColors.borderStrong),
          textStyle: const TextStyle(
            fontFamily: _font,
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primaryDark,
          textStyle: const TextStyle(
            fontFamily: _font,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          textStyle: const TextStyle(
            fontFamily: _font,
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),

      // ช่องกรอกข้อมูล: พื้นขาว ขอบปกติ/โฟกัส (เขียวหนา)/ผิดพลาด (แดง)
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.borderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.borderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.error),
        ),
      ),

      // ชิป (ป้ายเลือก) ทรงแคปซูล
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surface,
        side: const BorderSide(color: AppColors.border),
        labelStyle: const TextStyle(
          fontFamily: _font,
          color: AppColors.textSecondary,
          fontSize: 13,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),

      // แถบนำทางด้านล่าง
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.surface,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textMuted,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        selectedLabelStyle: TextStyle(fontFamily: _font, fontSize: 11),
        unselectedLabelStyle: TextStyle(fontFamily: _font, fontSize: 11),
      ),

      // SnackBar แบบลอย มุมโค้ง
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),

      // ลำดับชั้นตัวอักษร
      textTheme: _textTheme(Brightness.light),
    );
  }

  /// ธีมมืดแบบพื้นฐาน (สร้างจาก seed สีเขียว) — ตอนนี้ app.dart ล็อกเป็นธีมสว่าง จึงยังไม่ได้ปรับแต่งละเอียด
  static ThemeData get darkTheme => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: Brightness.dark,
        ),
        fontFamily: _font,
      );

  /// สร้าง TextTheme ที่ใช้ฟอนต์ไทย โดยกำหนดสี น้ำหนัก ขนาด และระยะบรรทัดของ title/body/label
  /// Medium-weight headings (w500/w600) with the warm text hierarchy.
  static TextTheme _textTheme(Brightness brightness) {
    const primary = AppColors.textPrimary;
    const secondary = AppColors.textSecondary;
    return const TextTheme(
      titleLarge: TextStyle(
        color: primary,
        fontWeight: FontWeight.w600,
        fontSize: 20,
      ),
      titleMedium: TextStyle(
        color: primary,
        fontWeight: FontWeight.w500,
        fontSize: 16,
      ),
      titleSmall: TextStyle(
        color: primary,
        fontWeight: FontWeight.w500,
        fontSize: 14,
      ),
      bodyLarge: TextStyle(color: primary, fontSize: 15, height: 1.4),
      bodyMedium: TextStyle(color: primary, fontSize: 14, height: 1.4),
      bodySmall: TextStyle(color: secondary, fontSize: 12, height: 1.4),
      labelLarge: TextStyle(
        color: primary,
        fontWeight: FontWeight.w500,
        fontSize: 14,
      ),
    ).apply(fontFamily: _font);
  }
}
