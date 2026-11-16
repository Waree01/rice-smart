// ============================================================
// core/theme/app_colors.dart
// ------------------------------------------------------------
// พาเลตต์สีของแอปตามดีไซน์ระบบใน Figma: สีเขียวนาข้าวเป็นหลัก สีทองเป็นรอง สีสถานะ
// ระดับความรุนแรงของโรค พื้นผิว/ข้อความ สีหัวแต่ละส่วน และสีฝั่งแอดมิน
// ใช้โดย app_theme.dart และวิดเจ็ตต่างๆ เพื่อให้สีสอดคล้องกันทั้งแอป
// ============================================================

import 'package:flutter/material.dart';

/// RiceSmart brand colors.
///
/// Tuned to the agreed Figma design system: a flat, warm-paper palette with a
/// bright paddy-green accent, hairline borders instead of heavy shadows, and a
/// three-step text hierarchy. Section headers (disease / pest / chatbot /
/// admin) each get their own deep tone so the app reads like distinct,
/// purpose-built areas rather than one generic Material surface.
///
/// (ภาษาไทย) ศูนย์รวมสีของแบรนด์ — เรียกใช้เป็น AppColors.xxx แทนการเขียนรหัสสีกระจัดกระจาย
class AppColors {
  AppColors._();

  // ── Brand green ──────────────────────────────────────────────────────────
  /// Primary action green (buttons, selected states, accents).
  static const Color primary = Color(0xFF639922);

  /// Lighter tint for fills / disabled states.
  static const Color primaryLight = Color(0xFF8FBF52);

  /// Farmer app-bar / headers — one step deeper than [primary].
  static const Color primaryDark = Color(0xFF3B6D11);

  /// Deepest green, used by the disease section header.
  static const Color primaryDarker = Color(0xFF27500A);

  // สีรอง: ทองข้าวสุก ใช้เน้นจุดสำคัญ
  // ── Secondary - golden rice ──────────────────────────────────────────────
  static const Color secondary = Color(0xFFF9A825);
  static const Color secondaryLight = Color(0xFFFFD95A);
  static const Color secondaryDark = Color(0xFFC17900);

  // สีสถานะทั่วไป: สำเร็จ เตือน ผิดพลาด ข้อมูล
  // ── Status ───────────────────────────────────────────────────────────────
  static const Color success = Color(0xFF639922);
  static const Color warning = Color(0xFFBA7517);
  static const Color error = Color(0xFFA32D2D);
  static const Color info = Color(0xFF0C447C);

  // สีบอกระดับความรุนแรงของโรค (เล็กน้อย -> วิกฤต) ใช้กับ DiseaseResult.severityColor
  // ── Disease severity ─────────────────────────────────────────────────────
  static const Color diseaseLow = Color(0xFF8BC34A);
  static const Color diseaseMedium = Color(0xFFBA7517);
  static const Color diseaseHigh = Color(0xFFE0602A);
  static const Color diseaseCritical = Color(0xFFA32D2D);

  // พื้นหลัง พื้นผิวการ์ด และลำดับสีตัวอักษร 3 ระดับ (หลัก/รอง/จาง) รวมสีเส้นขอบบางๆ
  // ── Surfaces & text ──────────────────────────────────────────────────────
  /// Page background — warm off-white paper.
  static const Color background = Color(0xFFF4F5F0);

  /// Card / sheet surface.
  static const Color surface = Color(0xFFFFFFFF);

  /// Subtle inset fill (inputs, metric tiles, deeper rows).
  static const Color surfaceMuted = Color(0xFFEAEAE3);

  static const Color textPrimary = Color(0xFF1C1F1A);
  static const Color textSecondary = Color(0xFF5D6657);
  static const Color textMuted = Color(0xFF8C8D83);

  /// Hairline border for flat cards / dividers.
  static const Color border = Color(0x1F14140F); // rgba(20,20,15,.12)
  static const Color borderStrong = Color(0x3814140F); // rgba(20,20,15,.22)

  // สีหัวแอปบาร์ของแต่ละส่วน: ตรวจโรค ศัตรูพืช และแชทบอท
  // ── Section accents (app bars) ───────────────────────────────────────────
  static const Color diseaseHeader = Color(0xFF27500A);
  static const Color pestHeader = Color(0xFF854F0B);
  static const Color chatHeader = Color(0xFF0F6E56);

  // คู่สี พื้นอ่อน (Fill) + ตัวอักษร/ไอคอนเข้ม (Ink) สำหรับ pill และการ์ดย่อย
  // ── Soft tile / pill fills (bg + matching foreground) ────────────────────
  static const Color greenFill = Color(0xFFEAF3DE);
  static const Color greenInk = Color(0xFF27500A);
  static const Color amberFill = Color(0xFFFAEEDA);
  static const Color amberInk = Color(0xFF854F0B);
  static const Color tealFill = Color(0xFFE1F5EE);
  static const Color tealInk = Color(0xFF0F6E56);
  static const Color blueFill = Color(0xFFE6F1FB);
  static const Color blueInk = Color(0xFF0C447C);
  static const Color redFill = Color(0xFFFCEBEB);
  static const Color redInk = Color(0xFFA32D2D);
  static const Color redBorder = Color(0xFFF09595);

  // สีเฉพาะฝั่งแอดมิน (แดชบอร์ด สถิติ)
  // ── Admin side ───────────────────────────────────────────────────────────
  static const Color adminPrimary = Color(0xFF0F5C2E);
  static const Color adminAmber = Color(0xFFBA7517); // pending / watch
  static const Color adminTeal = Color(0xFF0F6E56); // model accuracy
  static const Color adminBlue = Color(0xFF0C447C); // users
}
