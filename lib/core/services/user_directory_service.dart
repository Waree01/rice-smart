// ============================================================
// user_directory_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: ที่เก็บข้อมูล "ไดเรกทอรีผู้ใช้" ในเครื่อง สำหรับหน้าจอจัดการผู้ใช้ของแอดมิน
// เก็บเป็น JSON ใน SharedPreferences (เวอร์ชันเดโม) พร้อมข้อมูลตัวอย่างให้หน้าจอไม่ว่างเปล่า
// มีฟังก์ชันระงับ/คืนสถานะบัญชี ให้/ถอนสิทธิ์แอดมิน และเพิ่มแอดมินใหม่
// ถ้ามี backend จริงภายหลังสามารถเปลี่ยนชั้นเก็บข้อมูลโดยคง API เดิมได้
// ============================================================
import 'dart:convert';

import 'package:logger/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../models/app_user.dart';

/// Local store for the admin user directory (screen 10).
///
/// SharedPreferences-backed for the demo; seeded with a handful of
/// representative accounts so the screen isn't empty on first run.
/// บริการจัดการรายชื่อผู้ใช้ (AppUser) สำหรับแอดมิน
class UserDirectoryService {
  UserDirectoryService({Logger? logger}) : _logger = logger ?? Logger();

  final Logger _logger;

  /// ตัวสร้างรหัสสุ่ม (UUID v4) ให้ผู้ใช้ที่เพิ่มใหม่
  static const _uuid = Uuid();

  /// คีย์ที่เก็บรายชื่อผู้ใช้ใน SharedPreferences
  static const _key = 'user_directory_v1';

  /// ผู้ใช้ทั้งหมดในไดเรกทอรี
  Future<List<AppUser>> all() async => _loadAll();

  /// Suspend / reactivate an account.
  /// (ถ้าไม่พบ id จะไม่ทำอะไร)
  Future<void> setStatus(String id, UserStatus status) async {
    final all = await _loadAll();
    final idx = all.indexWhere((u) => u.id == id);
    if (idx == -1) return;
    all[idx] = all[idx].copyWith(status: status);
    await _saveAll(all);
  }

  /// Grant / revoke admin rights.
  /// (เปลี่ยนบทบาทของผู้ใช้ตาม id)
  Future<void> setRole(String id, UserRole role) async {
    final all = await _loadAll();
    final idx = all.indexWhere((u) => u.id == id);
    if (idx == -1) return;
    all[idx] = all[idx].copyWith(role: role);
    await _saveAll(all);
  }

  /// เพิ่มผู้ดูแลระบบคนใหม่ไว้บนสุดของรายการ
  Future<AppUser> addAdmin(String name, {String? provinceTh}) async {
    final user = AppUser(
      id: _uuid.v4(),
      name: name,
      provinceTh: provinceTh,
      role: UserRole.admin,
    );
    final all = await _loadAll();
    all.insert(0, user);
    await _saveAll(all);
    return user;
  }

  /// Seed the demo directory once. No-op if it already has data.
  /// (ข้อมูลตัวอย่างมีทั้งผู้ใช้ทั่วไป แอดมิน และบัญชีที่ถูกระงับ เพื่อโชว์ในเดโม)
  Future<void> seedIfEmpty() async {
    final existing = await _loadAll();
    if (existing.isNotEmpty) return;
    final seed = <AppUser>[
      const AppUser(id: 'u_somchai', name: 'ลุงสมชาย', provinceTh: 'ปทุมธานี'),
      const AppUser(id: 'u_malee', name: 'ป้ามาลี', provinceTh: 'สุพรรณบุรี'),
      const AppUser(
        id: 'u_wittaya',
        name: 'วิทยา (จนท.)',
        provinceTh: 'ปทุมธานี',
        role: UserRole.admin,
        labelCount: 320,
      ),
      const AppUser(
        id: 'u_noknoi',
        name: 'นกน้อย',
        provinceTh: 'อยุธยา',
        status: UserStatus.suspended,
      ),
    ];
    await _saveAll(seed);
    _logger.i('Seeded ${seed.length} demo users');
  }

  /// ล้างรายชื่อผู้ใช้ทั้งหมด
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  /// อ่านและแปลง JSON เป็นรายการผู้ใช้ ถ้าข้อมูลเสียจะเริ่มใหม่เป็นรายการว่าง
  Future<List<AppUser>> _loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      final list = json.decode(raw) as List<dynamic>;
      return list.cast<Map<String, dynamic>>().map(AppUser.fromJson).toList();
    } catch (e) {
      _logger.w('User directory parse failed; starting fresh', error: e);
      return [];
    }
  }

  /// เขียนรายชื่อผู้ใช้ทั้งหมดกลับลง SharedPreferences เป็น JSON
  Future<void> _saveAll(List<AppUser> users) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      json.encode(users.map((u) => u.toJson()).toList()),
    );
  }
}
