// ============================================================
// user_directory_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: "ไดเรกทอรีผู้ใช้" สำหรับหน้าจอจัดการผู้ใช้ของแอดมิน อ่านจาก Firestore users
//   ระงับ/คืนสถานะบัญชีด้วยการเขียน users/{uid}.status และให้/ถอนสิทธิ์แอดมินผ่าน callable setAdminRole
//   (Cloud Function ตั้ง custom claim) ไม่มีการเพิ่มแอดมินใหม่ — ต้องเลื่อนขั้นบัญชีที่มีอยู่แล้วเท่านั้น
// ============================================================
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../models/app_user.dart';

/// Admin view of the `users` collection.
///
/// Reads and the status write are enforced by the Firestore rules (admin
/// only); role changes go through the `setAdminRole` callable.
/// บริการจัดการรายชื่อผู้ใช้ (AppUser) สำหรับแอดมิน
class UserDirectoryService {
  UserDirectoryService({
    FirebaseFirestore? firestore,
    Future<void> Function(String uid, bool admin)? setAdminRole,
  })  : _firestoreOverride = firestore,
        _setAdminRole = setAdminRole;

  final FirebaseFirestore? _firestoreOverride;
  final Future<void> Function(String uid, bool admin)? _setAdminRole;

  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');

  /// All accounts ordered by display name (live).
  Stream<List<AppUser>> watchAll() =>
      _users.orderBy('displayName').snapshots().map(
            (s) => s.docs
                .map((d) => AppUser.fromFirestore(d.id, d.data()))
                .toList(),
          );

  /// Suspend / reactivate an account.
  Future<void> setStatus(String uid, UserStatus status) =>
      _users.doc(uid).update({'status': status.name});

  /// Grant / revoke admin rights through the `setAdminRole` callable.
  /// Throws [FirebaseFunctionsException] on failure (e.g. permission-denied).
  Future<void> setRole(String uid, UserRole role) {
    final admin = role == UserRole.admin;
    final custom = _setAdminRole;
    if (custom != null) return custom(uid, admin);
    return FirebaseFunctions.instanceFor(region: 'asia-southeast1')
        .httpsCallable('setAdminRole')
        .call<dynamic>({'uid': uid, 'admin': admin});
  }
}
