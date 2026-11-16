// ============================================================
// config/router.dart
// ------------------------------------------------------------
// กำหนดเส้นทางนำทางทั้งแอปด้วย go_router แล้วเผยแพร่เป็น routerProvider (Riverpod)
// ให้ app.dart ใช้ ครอบคลุมหน้าฝั่งเกษตรกร (แดชบอร์ด ตรวจโรค/ศัตรูพืช แชทบอท ชุมชน ประวัติ ฯลฯ)
// และฝั่งแอดมิน (/admin/...) โดยบางเส้นทางรับข้อมูลผ่าน state.extra
// ============================================================

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/services/auth_service.dart';
import '../core/services/notification_service.dart';
import '../features/admin/screens/admin_dashboard_screen.dart';
import '../features/admin/screens/data_labeling_screen.dart';
import '../features/admin/screens/dataset_edit_screen.dart';
import '../features/admin/screens/dataset_screen.dart';
import '../features/admin/screens/outbreak_detail_screen.dart';
import '../features/admin/screens/outbreak_map_screen.dart';
import '../features/admin/screens/review_queue_screen.dart';
import '../features/admin/screens/user_management_screen.dart';
import '../features/benchmark/screens/benchmark_screen.dart';
import '../features/chatbot/screens/chatbot_screen.dart';
import '../models/community_report.dart';
import '../models/training_sample.dart';
import '../features/community/screens/community_screen.dart';
import '../features/community/screens/create_post_screen.dart';
import '../features/dashboard/screens/dashboard_screen.dart';
import '../features/dashboard/screens/notifications_screen.dart';
import '../features/disease_detection/screens/disease_detection_screen.dart';
import '../features/history/screens/diagnosis_history_screen.dart';
import '../features/onboarding/screens/admin_login_screen.dart';
import '../features/onboarding/screens/forgot_password_screen.dart';
import '../features/onboarding/screens/setup_profile_screen.dart';
import '../features/onboarding/screens/signup_screen.dart';
import '../features/pest_identification/screens/pest_identification_screen.dart';
import '../features/profile/screens/profile_screen.dart';
import '../features/settings/screens/settings_screen.dart';

/// App router — the dashboard at `/` is the home screen and other
/// features navigate via `context.push(...)`. A seed prompt can be
/// handed to the chatbot via `extra` so disease/pest results flow into
/// a Pasadee follow-up automatically.
///
/// (ภาษาไทย) Provider ของ GoRouter ตัวเดียวของแอป กำหนดเส้นทางทั้งหมด
/// หน้าแรกคือ "/" (แดชบอร์ด) และหน้าอื่นเปิดด้วย context.push(...)
final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authServiceProvider);
  final refresh = GoRouterRefreshStream(auth.authStateChanges);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    refreshListenable: Listenable.merge([refresh, auth.adminClaim]),
    // Auth guard: signed-out users only reach onboarding/login pages;
    // /admin/** additionally needs the `admin` token claim.
    // (ไทย) ยังไม่ล็อกอินเข้าได้เฉพาะหน้า onboarding/เข้าสู่ระบบ; หน้าแอดมินต้องมีสิทธิ์
    redirect: (context, state) {
      final path = state.uri.path;
      final signedIn = auth.currentUser != null;
      final isPublic = path == '/onboarding' ||
          path == '/onboarding/login' ||
          path == '/onboarding/forgot-password' ||
          path == '/admin/login';
      if (!signedIn) return isPublic ? null : '/onboarding';
      if (path.startsWith('/admin') && path != '/admin/login') {
        // Gate by the ID-token claim, not the locally stored role.
        if (!auth.adminClaim.value) return '/admin/login';
      }
      return null;
    },
    // เริ่มต้นที่แดชบอร์ด
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        name: 'dashboard',
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(
        // เส้นทางสมัคร/ตั้งค่าโปรไฟล์ครั้งแรก มีเส้นทางย่อย setup และ forgot-password
        path: '/onboarding',
        name: 'onboarding',
        builder: (context, state) => const SignupScreen(),
        routes: [
          GoRoute(
            path: 'setup',
            name: 'onboardingSetup',
            builder: (context, state) => const SetupProfileScreen(),
          ),
          GoRoute(
            path: 'login',
            name: 'onboardingLogin',
            builder: (context, state) =>
                const SignupScreen(initialSignIn: true),
          ),
          GoRoute(
            path: 'forgot-password',
            name: 'forgotPassword',
            builder: (context, state) => const ForgotPasswordScreen(),
          ),
        ],
      ),
      GoRoute(
        // ฟีเจอร์หลัก: ตรวจโรคข้าวจากรูปด้วยโมเดล TFLite บนเครื่อง
        path: '/disease-detection',
        name: 'diseaseDetection',
        builder: (context, state) => const DiseaseDetectionScreen(),
      ),
      GoRoute(
        // ระบุศัตรูพืชจากรูปด้วยโมเดล TFLite บนเครื่อง
        path: '/pest-identification',
        name: 'pestIdentification',
        builder: (context, state) => const PestIdentificationScreen(),
      ),
      GoRoute(
        // แชทบอทพัสดี — รับข้อความเริ่มต้น (seed prompt) ผ่าน extra ถ้าเป็น String
        // เพื่อต่อยอดจากผลตรวจโรค/ศัตรูพืชได้ทันที
        path: '/chatbot',
        name: 'chatbot',
        builder: (context, state) {
          final seed = state.extra is String ? state.extra as String : null;
          return ChatbotScreen(initialPrompt: seed);
        },
      ),
      GoRoute(
        // ฟีดชุมชนเกษตรกร และเส้นทางย่อยสร้างโพสต์ใหม่
        path: '/community',
        name: 'community',
        builder: (context, state) => const CommunityScreen(),
        routes: [
          GoRoute(
            path: 'new',
            name: 'communityNew',
            builder: (context, state) => const CreatePostScreen(),
          ),
        ],
      ),
      GoRoute(
        // หน้าการแจ้งเตือน (เช่น ประกาศการระบาด)
        path: '/notifications',
        name: 'notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        // ประวัติการวินิจฉัยของผู้ใช้
        path: '/history',
        name: 'history',
        builder: (context, state) => const DiagnosisHistoryScreen(),
      ),
      GoRoute(
        // โปรไฟล์เกษตรกร
        path: '/profile',
        name: 'profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        // หน้าวัดประสิทธิภาพ/เปรียบเทียบโมเดล
        path: '/benchmark',
        name: 'benchmark',
        builder: (context, state) => const BenchmarkScreen(),
      ),
      GoRoute(
        // การตั้งค่าแอป
        path: '/settings',
        name: 'settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      // ── Admin side (ควบคุมคุณภาพ + ติดป้ายข้อมูล) ──────────────────
      GoRoute(
        path: '/admin/login',
        name: 'adminLogin',
        builder: (context, state) => const AdminLoginScreen(),
      ),
      GoRoute(
        path: '/admin',
        name: 'admin',
        builder: (context, state) => const AdminDashboardScreen(),
      ),
      GoRoute(
        // คิวตรวจสอบภาพที่โมเดลไม่มั่นใจ (active learning)
        path: '/admin/review',
        name: 'adminReview',
        builder: (context, state) => const ReviewQueueScreen(),
      ),
      GoRoute(
        // หน้าติดป้ายกำกับข้อมูล
        path: '/admin/labeling',
        name: 'adminLabeling',
        builder: (context, state) => const DataLabelingScreen(),
      ),
      GoRoute(
        // จัดการผู้ใช้
        path: '/admin/users',
        name: 'adminUsers',
        builder: (context, state) => const UserManagementScreen(),
      ),
      GoRoute(
        // ชุดข้อมูลฝึกโมเดล; เส้นทางย่อย edit รับ TrainingSample ผ่าน extra (null = เพิ่มใหม่)
        path: '/admin/dataset',
        name: 'adminDataset',
        builder: (context, state) => const DatasetScreen(),
        routes: [
          GoRoute(
            path: 'edit',
            name: 'adminDatasetEdit',
            builder: (context, state) => DatasetEditScreen(
              existing: state.extra is TrainingSample
                  ? state.extra as TrainingSample
                  : null,
            ),
          ),
        ],
      ),
      GoRoute(
        // แผนที่การระบาด
        path: '/admin/map',
        name: 'adminMap',
        builder: (context, state) => const OutbreakMapScreen(),
      ),
      GoRoute(
        // รายละเอียดการระบาด รับ OutbreakCluster ผ่าน extra
        path: '/admin/outbreak',
        name: 'adminOutbreak',
        builder: (context, state) => OutbreakDetailScreen(
          cluster: state.extra is OutbreakCluster
              ? state.extra as OutbreakCluster
              : null,
        ),
      ),
    ],
  );
  // Push-notification taps land on the notifications inbox.
  // (ไทย) แตะ push แล้วเปิดหน้ากล่องแจ้งเตือน
  NotificationService.navigator = (route) => router.push(route);
  return router;
});

/// Bridges a [Stream] to a [Listenable] so go_router re-evaluates its
/// redirect whenever the stream emits (e.g. auth state changes).
/// (ไทย) แปลง Stream เป็น Listenable ให้ go_router ตรวจ redirect ใหม่เมื่อสถานะล็อกอินเปลี่ยน
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _sub = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
