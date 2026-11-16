// ============================================================
// models/app_user.dart
// ------------------------------------------------------------
// โมเดลผู้ใช้ในมุมมองของแอดมิน (หน้าจัดการผู้ใช้) พร้อม enum บทบาทและสถานะ
// แยกจาก FarmerProfile ซึ่งเป็นโปรไฟล์ของเจ้าของเครื่อง ใช้ในหน้าจอฝั่งแอดมิน
// ============================================================

/// A user record in the admin directory (screen 10 — จัดการผู้ใช้).
///
/// This is the admin's *view* of accounts, distinct from the local
/// [FarmerProfile] of the person holding the phone. Backed locally for
/// the demo; swappable for a real users collection later.
///
/// บทบาทของผู้ใช้: ผู้ใช้ทั่วไป (เกษตรกร) หรือแอดมิน
enum UserRole { user, admin }

/// สถานะบัญชี: ใช้งานอยู่ หรือถูกระงับ
enum UserStatus { active, suspended }

/// ข้อมูลบัญชีผู้ใช้หนึ่งรายในรายการของแอดมิน (immutable)
class AppUser {
  final String id;
  final String name;
  final String? provinceTh;
  final UserRole role;
  final UserStatus status;

  /// How many images this user has labelled (admins only).
  final int labelCount;

  const AppUser({
    required this.id,
    required this.name,
    this.provinceTh,
    this.role = UserRole.user,
    this.status = UserStatus.active,
    this.labelCount = 0,
  });

  /// สร้างสำเนาที่เปลี่ยนได้เฉพาะบทบาท/สถานะ (ใช้ตอนแอดมินแก้สิทธิ์หรือระงับบัญชี)
  AppUser copyWith({UserRole? role, UserStatus? status}) => AppUser(
        id: id,
        name: name,
        provinceTh: provinceTh,
        role: role ?? this.role,
        status: status ?? this.status,
        labelCount: labelCount,
      );

  /// ข้อความภาษาไทยของบทบาท สำหรับแสดงใน UI
  String get roleLabelTh => role == UserRole.admin ? 'แอดมิน' : 'ผู้ใช้';

  /// ข้อความภาษาไทยของสถานะ สำหรับแสดงใน UI
  String get statusLabelTh =>
      status == UserStatus.suspended ? 'ระงับ' : 'ใช้งาน';

  /// แปลงอ็อบเจกต์เป็น JSON (Map) เพื่อบันทึกลงที่เก็บข้อมูลในเครื่อง
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'provinceTh': provinceTh,
        'role': role.name,
        'status': status.name,
        'labelCount': labelCount,
      };

  /// สร้างอ็อบเจกต์จาก JSON ที่เคยบันทึกไว้ — ใส่ค่าเริ่มต้นเมื่อฟิลด์ขาดหาย เพื่อรองรับข้อมูลรุ่นเก่า
  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as String,
        name: json['name'] as String,
        provinceTh: json['provinceTh'] as String?,
        role: UserRole.values.firstWhere(
          (r) => r.name == json['role'],
          orElse: () => UserRole.user,
        ),
        status: UserStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => UserStatus.active,
        ),
        labelCount: (json['labelCount'] as num?)?.toInt() ?? 0,
      );
}
