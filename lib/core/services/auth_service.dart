// ============================================================
// auth_service.dart
// ------------------------------------------------------------
// Firebase Auth (อีเมล/รหัสผ่าน) + โปรไฟล์ผู้ใช้ใน Firestore users/{uid}
// แอดมิน = custom claim `admin: true` พิกัดละเอียดไม่ออกจากเครื่อง ส่งเฉพาะ geohash
// ============================================================

import 'dart:async';

import 'package:dart_geohash/dart_geohash.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';

import 'notification_service.dart';

/// Thrown with a Thai, user-facing message.
class AuthException implements Exception {
  const AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Auth + profile sync against Firebase.
class AuthService {
  AuthService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    Future<void> Function(String geohash4)? onAreaChanged,
    Future<void> Function()? onUnsubscribeAll,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _db = firestore ?? FirebaseFirestore.instance,
        _onAreaChanged = onAreaChanged ??
            ((g) => NotificationService.instance.subscribeToArea(g)),
        _onUnsubscribeAll = onUnsubscribeAll ??
            (() => NotificationService.instance.unsubscribeAll()) {
    _tokenSub = _auth.idTokenChanges().listen(_refreshAdminClaim);
  }

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final Future<void> Function(String geohash4) _onAreaChanged;
  final Future<void> Function() _onUnsubscribeAll;
  final _logger = Logger();
  StreamSubscription<User?>? _tokenSub;

  /// True when the current ID token carries `admin: true`. Refreshed from
  /// `idTokenChanges()`; the router gates `/admin/**` on this, not on the
  /// locally stored role.
  final ValueNotifier<bool> adminClaim = ValueNotifier(false);

  Future<void> _refreshAdminClaim(User? user) async {
    if (user == null) {
      adminClaim.value = false;
      return;
    }
    try {
      final result = await user.getIdTokenResult();
      adminClaim.value = result.claims?['admin'] == true;
    } catch (e) {
      _logger.w('Could not read admin claim', error: e);
      adminClaim.value = false;
    }
  }

  /// Stop listening to token changes.
  void dispose() {
    _tokenSub?.cancel();
    adminClaim.dispose();
  }

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  /// Creates the account, sets displayName and creates users/{uid}.
  Future<User> signUp(String email, String password, String displayName) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user!;
      await user.updateDisplayName(displayName);
      // Verification lets the admin bootstrap script trust this address.
      // Best effort: a mail failure must not block registration.
      try {
        await user.sendEmailVerification();
      } catch (_) {}
      await _db.collection('users').doc(user.uid).set({
        'displayName': displayName,
        'email': email.trim(),
        'role': 'farmer',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return user;
    } on FirebaseAuthException catch (e) {
      throw AuthException(messageForCode(e.code));
    }
  }

  Future<User> signIn(String email, String password) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user!;
      await _restoreAreaSubscription(user.uid);
      return user;
    } on FirebaseAuthException catch (e) {
      throw AuthException(messageForCode(e.code));
    }
  }

  /// After sign-in on a (re)installed / new device, re-subscribe to the
  /// area topic from the geohash4 stored in users/{uid}. Never throws.
  Future<void> _restoreAreaSubscription(String uid) async {
    try {
      final snap = await _db
          .collection('users')
          .doc(uid)
          .get()
          .timeout(const Duration(seconds: 8));
      final g4 = snap.data()?['geohash4'];
      if (g4 is String && g4.isNotEmpty) await _onAreaChanged(g4);
    } catch (e) {
      _logger.w('Restoring area subscription failed', error: e);
    }
  }

  /// Unsubscribes from all FCM area topics, then signs out.
  Future<void> signOut() async {
    try {
      await _onUnsubscribeAll();
    } catch (e) {
      _logger.w('unsubscribeAll failed on sign-out', error: e);
    }
    await _auth.signOut();
    adminClaim.value = false;
  }

  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthException(messageForCode(e.code));
    }
  }

  /// True when the ID token carries the `admin: true` custom claim.
  Future<bool> isAdmin({bool forceRefresh = false}) async {
    final user = _auth.currentUser;
    if (user == null) {
      adminClaim.value = false;
      return false;
    }
    final result = await user.getIdTokenResult(forceRefresh);
    final isAdmin = result.claims?['admin'] == true;
    adminClaim.value = isAdmin;
    return isAdmin;
  }

  /// Writes the geohash cell (never exact coordinates) to users/{uid} and
  /// re-subscribes to the area's FCM topic.
  Future<void> syncProfileLocation({
    required double lat,
    required double lon,
    String? provinceTh,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;
    // dart_geohash takes (lon, lat).
    final geohash5 = GeoHasher().encode(lon, lat, precision: 5);
    final geohash4 = geohash5.substring(0, 4);
    await _db.collection('users').doc(user.uid).set(
      {
        'geohash5': geohash5,
        'geohash4': geohash4,
        if (provinceTh != null) 'provinceTh': provinceTh,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    await _onAreaChanged(geohash4);
  }

  /// Province-only sync (no GPS available).
  Future<void> syncProvince(String provinceTh) async {
    final user = _auth.currentUser;
    if (user == null) return;
    await _db.collection('users').doc(user.uid).set(
      {
        'provinceTh': provinceTh,
        // Manual province = no GPS: drop the stale cell and its topic.
        'geohash5': FieldValue.delete(),
        'geohash4': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    await _onUnsubscribeAll();
  }

  /// Maps FirebaseAuth error codes to Thai messages.
  static String messageForCode(String code) {
    switch (code) {
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'อีเมลหรือรหัสผ่านไม่ถูกต้อง';
      case 'email-already-in-use':
        return 'อีเมลนี้ถูกใช้สมัครแล้ว';
      case 'weak-password':
        return 'รหัสผ่านง่ายเกินไป (อย่างน้อย 6 ตัวอักษร)';
      case 'invalid-email':
        return 'รูปแบบอีเมลไม่ถูกต้อง';
      case 'network-request-failed':
        return 'ไม่มีการเชื่อมต่ออินเทอร์เน็ต กรุณาลองใหม่';
      case 'too-many-requests':
        return 'ลองหลายครั้งเกินไป กรุณารอสักครู่แล้วลองใหม่';
      default:
        return 'เกิดข้อผิดพลาด กรุณาลองใหม่ ($code)';
    }
  }
}

final authServiceProvider = Provider<AuthService>((ref) {
  final service = AuthService();
  ref.onDispose(service.dispose);
  return service;
});

final authStateProvider = StreamProvider<User?>(
  (ref) => ref.watch(authServiceProvider).authStateChanges,
);

/// Admin status from the token claim (refreshes when auth state changes).
final isAdminProvider = FutureProvider<bool>((ref) async {
  ref.watch(authStateProvider);
  return ref.watch(authServiceProvider).isAdmin();
});
