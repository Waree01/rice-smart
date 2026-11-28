// ============================================================
// models/app_user.dart
// ------------------------------------------------------------
// โมเดลผู้ใช้ในมุมมองของแอดมิน (หน้าจัดการผู้ใช้) พร้อม enum บทบาทและสถานะ
// แยกจาก FarmerProfile ซึ่งเป็นโปรไฟล์ของเจ้าของเครื่อง อ่านจาก Firestore users/{uid} ใช้ในหน้าจอฝั่งแอดมิน
// ============================================================

/// A user record in the admin directory (screen 10 — จัดการผู้ใช้).
///
/// This is the admin's *view* of accounts, distinct from the local
/// [FarmerProfile] of the person holding the phone. Read from the Firestore
/// `users` collection.
///
/// บทบาทของผู้ใช้: ผู้ใช้ทั่วไป (เกษตรกร) หรือแอดมิน
enum UserRole { user, admin }

/// สถานะบัญชี: ใช้งานอยู่ หรือถูกระงับ
enum UserStatus { active, suspended }

/// ข้อมูลบัญชีผู้ใช้หนึ่งรายในรายการของแอดมิน (immutable)
class AppUser {
  /// Firebase uid (document id in `users`).
  final String id;
  final String name;
  final String? email;
  final String? provinceTh;
  final UserRole role;
  final UserStatus status;

  /// How many images this user has labelled (admins only; written by
  /// Cloud Functions).
  final int labelCount;

  const AppUser({
    required this.id,
    required this.name,
    this.email,
    this.provinceTh,
    this.role = UserRole.user,
    this.status = UserStatus.active,
    this.labelCount = 0,
  });

  /// ข้อความภาษาไทยของบทบาท สำหรับแสดงใน UI
  String get roleLabelTh => role == UserRole.admin ? 'แอดมิน' : 'ผู้ใช้';

  /// ข้อความภาษาไทยของสถานะ สำหรับแสดงใน UI
  String get statusLabelTh =>
      status == UserStatus.suspended ? 'ระงับ' : 'ใช้งาน';

  /// อ่านเอกสาร users/{uid}: role 'admin' → แอดมิน ที่เหลือเป็นผู้ใช้,
  /// status ที่ขาดถือว่า active
  factory AppUser.fromFirestore(String id, Map<String, dynamic> data) =>
      AppUser(
        id: id,
        name: data['displayName'] as String? ?? '',
        email: data['email'] as String?,
        provinceTh: data['provinceTh'] as String?,
        role: data['role'] == 'admin' ? UserRole.admin : UserRole.user,
        status: data['status'] == 'suspended'
            ? UserStatus.suspended
            : UserStatus.active,
        labelCount: (data['labelCount'] as num?)?.toInt() ?? 0,
      );
}
