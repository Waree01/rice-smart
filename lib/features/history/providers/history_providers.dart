// ============================================================
// history_providers.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: Riverpod provider ของฟีเจอร์ประวัติการวินิจฉัย: provider ตัวแรกให้บริการ
//             (DiagnosisHistoryService) ที่อ่าน/เขียนข้อมูลในเครื่อง (Hive) ส่วนตัวที่สองดึงรายการ
//             ประวัติทั้งหมดมาแสดงหน้า DiagnosisHistoryScreen และถูก invalidate เมื่อมีการเพิ่ม/แก้/ลบ
// ============================================================
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/diagnosis_history_service.dart';
import '../../../models/diagnosis_record.dart';

/// Shared history store (singleton per ProviderScope).
///
/// ใช้ provider นี้เป็นจุดเดียวในการเข้าถึงที่เก็บประวัติ เพื่อให้ทุกหน้าใช้ instance เดียวกัน
/// และสามารถ override เป็น mock ในการทดสอบได้
final diagnosisHistoryServiceProvider =
    Provider<DiagnosisHistoryService>((ref) => DiagnosisHistoryService());

/// The farmer's saved diagnoses, newest first. Invalidated after each
/// new inference so the history screen refreshes.
///
/// เป็น FutureProvider จึงมีสถานะ loading/error/data ให้ UI จัดการได้ง่าย;
/// เมื่อสั่ง `ref.invalidate(diagnosisHistoryProvider)` ระบบจะโหลดข้อมูลใหม่อัตโนมัติ
final diagnosisHistoryProvider =
    FutureProvider<List<DiagnosisRecord>>((ref) async {
  return ref.watch(diagnosisHistoryServiceProvider).all();
});
