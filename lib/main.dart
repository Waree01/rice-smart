// ============================================================
// main.dart
// ------------------------------------------------------------
// จุดเริ่มต้นของแอป RiceSmart (entry point) ทำหน้าที่เตรียมระบบพื้นฐาน
// ได้แก่ โหลดค่า .env, เริ่ม Firebase, เตรียมรูปแบบวันที่ภาษาไทย
// แล้วสร้าง ProviderContainer ของ Riverpod และเปิดวิดเจ็ตราก RiceSmartApp (app.dart)
// พร้อมอุ่นเครื่องดัชนี RAG ของแชทบอทพัสดีไว้ล่วงหน้าเบื้องหลัง
// ============================================================

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:logger/logger.dart';

import 'app.dart';
import 'config/env.dart';
import 'core/services/embedding_service.dart';
import 'core/services/notification_service.dart';
import 'firebase_options.dart';
import 'features/chatbot/providers/chatbot_providers.dart';

/// ฟังก์ชันหลักของแอป — ถูกเรียกเป็นอันดับแรกเมื่อเปิดแอป
/// ทำงานแบบ async เพราะต้องรอการเตรียมระบบก่อนวาดหน้าจอแรก
Future<void> main() async {
  // จำเป็นต้องเรียกก่อนใช้ plugin ใดๆ ที่คุยกับ native ก่อน runApp
  WidgetsFlutterBinding.ensureInitialized();

  // Runtime setup — keep this list small and forgiving. Anything that
  // requires a network or a user-provided key is initialized lazily
  // in its own Riverpod provider so a missing key never blocks boot.
  // โหลดค่าคอนฟิก/API key จากไฟล์ .env เข้าหน่วยความจำ
  // เริ่ม Hive สำหรับเก็บข้อมูลในเครื่อง และเตรียมข้อมูลวันที่ภาษาไทย (พ.ศ./ชื่อเดือน)
  await Env.load();
  await initializeDateFormatting('th', null);

  // Firebase is required (auth, Firestore, FCM). If it cannot initialize
  // (e.g. placeholder firebase_options.dart) show a clear error screen
  // instead of booting a half-working app.
  // ถ้า Firebase เริ่มไม่ได้ ให้แสดงหน้าแจ้งข้อผิดพลาดแทนการเปิดแอปแบบครึ่งๆ กลางๆ
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FirebaseFirestore.instance.settings =
        const Settings(persistenceEnabled: true);
    await NotificationService.instance.initialize();
  } catch (e, s) {
    Logger().e('Firebase initialization failed', error: e, stackTrace: s);
    runApp(const _FirebaseErrorApp());
    return;
  }

  // สร้าง ProviderContainer เอง (แทนการใช้ ProviderScope ปกติ) เพื่อให้เรียกอ่าน provider
  // ได้ตั้งแต่ก่อน runApp เช่น การอุ่นเครื่อง RAG ด้านล่าง
  final container = ProviderContainer();
  _warmUpRagIndex(container);

  // เปิดแอป โดยส่ง container เดิมเข้าไปผ่าน UncontrolledProviderScope เพื่อให้ใช้ state ชุดเดียวกัน
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const RiceSmartApp(),
    ),
  );
}

/// Fire-and-forget: build the RAG embedding index in the background so
/// Pasadee's first reply already has retrieval working.
///
/// If the embedding backend isn't configured on the server the index stays
/// empty — the chatbot still answers, just without knowledge-base grounding.
///
/// (ภาษาไทย) ฟังก์ชันอุ่นเครื่องระบบ RAG: สร้างดัชนี embedding ของฐานความรู้ล่วงหน้าเบื้องหลัง
/// เพื่อให้คำตอบแรกของพัสดีค้นข้อมูลอ้างอิงได้ทันที ไม่ต้องรอตอนผู้ใช้ถามครั้งแรก
Future<void> _warmUpRagIndex(ProviderContainer container) async {
  // ใช้ try/catch ครอบไว้ เพราะความล้มเหลวของ RAG ต้องไม่ทำให้แอปล่มหรือบูตไม่ขึ้น
  final logger = Logger();
  try {
    // ดึง service และ backend ของ embedding ที่ผู้ใช้เลือก (WangchanBERTa ผ่าน HuggingFace หรือ OpenAI)
    final rag = container.read(ragServiceProvider);
    final backend = container.read(embeddingBackendProvider);
    // คีย์ในเครื่องเป็นแค่ override ของนักพัฒนา (ว่าง = เรียกผ่าน Cloud Function)
    final apiKey = backend == EmbeddingBackend.wangchanberta
        ? Env.huggingFaceApiKey
        : Env.openaiApiKey;
    // สร้างดัชนี แล้วแจ้งสถานะพร้อมใช้งานผ่าน ragReadyProvider ให้ UI/แชทบอทรับรู้
    final ok = await rag.buildIndex(backend: backend, apiKey: apiKey);
    container.read(ragReadyProvider.notifier).state = ok;
  } catch (e, s) {
    logger.w('RAG warm-up failed', error: e, stackTrace: s);
  }
}

/// Shown when Firebase fails to initialize.
/// (ไทย) หน้าแจ้งข้อผิดพลาดเมื่อเริ่มระบบ Firebase ไม่สำเร็จ
class _FirebaseErrorApp extends StatelessWidget {
  const _FirebaseErrorApp();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'ไม่สามารถเชื่อมต่อระบบหลังบ้านได้\n'
              'กรุณาตรวจสอบการเชื่อมต่ออินเทอร์เน็ตแล้วเปิดแอปใหม่อีกครั้ง',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16),
            ),
          ),
        ),
      ),
    );
  }
}
