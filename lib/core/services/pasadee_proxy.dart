// ============================================================
// pasadee_proxy.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: ตัวกลางเรียก Cloud Functions (`pasadeeChat`, `pasadeeEmbed`) แทนการเรียก LLM/embedding ตรงจากแอป
//   เพื่อไม่ให้คีย์ของผู้ให้บริการ (Typhoon, HuggingFace, OpenAI) อยู่ในแอป คีย์เก็บไว้ที่เซิร์ฟเวอร์เท่านั้น
//   แปลงข้อผิดพลาดของ FirebaseFunctionsException เป็น PasadeeProxyException ให้ชั้นบนจัดการง่าย
//   ใช้โดย LlmGateway (แชต) และ EmbeddingService (RAG); ฉีดฟังก์ชัน call แทนได้เพื่อทดสอบโดยไม่ต้องใช้ Firebase
// ============================================================
import 'package:cloud_functions/cloud_functions.dart';

/// Reply of the `pasadeeChat` callable.
/// ผลตอบกลับจาก Cloud Function แชต: ข้อความ โมเดล และเวลาที่ใช้ฝั่งเซิร์ฟเวอร์
class ProxyChatReply {
  final String content;
  final String model;
  final int latencyMs;
  const ProxyChatReply({
    required this.content,
    required this.model,
    required this.latencyMs,
  });
}

/// Error from the proxy; [code] mirrors the Firebase Functions error code
/// (e.g. `unauthenticated`, `failed-precondition`, `resource-exhausted`).
/// ข้อผิดพลาดจาก proxy พร้อมรหัส (code) ตามของ Firebase Functions
class PasadeeProxyException implements Exception {
  final String code;
  final String message;
  const PasadeeProxyException(this.code, this.message);

  @override
  String toString() => 'PasadeeProxyException($code): $message';
}

/// Server-side gateway to the LLM and embedding providers.
/// ช่องทางเรียก LLM/embedding ผ่านเซิร์ฟเวอร์ (คีย์ไม่อยู่ในแอป)
abstract class PasadeeProxy {
  /// Chat completion through the `pasadeeChat` callable.
  Future<ProxyChatReply> chat({
    required List<Map<String, String>> messages,
    int maxTokens = 1024,
    double temperature = 0.4,
  });

  /// Raw (not normalised) embedding. Returns null when the backend is not
  /// configured on the server (`failed-precondition`).
  Future<List<double>?> embed({required String text, required String backend});
}

/// Production implementation backed by Firebase callable functions.
/// ตัวจริงที่เรียก callable ใน region asia-southeast1
class CloudFunctionsPasadeeProxy implements PasadeeProxy {
  /// [call] can be injected in tests; by default the real callable is used.
  CloudFunctionsPasadeeProxy({
    Future<dynamic> Function(String name, Map<String, dynamic> data)? call,
  }) : _call = call ?? _defaultCall;

  final Future<dynamic> Function(String name, Map<String, dynamic> data) _call;

  static Future<dynamic> _defaultCall(
    String name,
    Map<String, dynamic> data,
  ) async {
    final result =
        await FirebaseFunctions.instanceFor(region: 'asia-southeast1')
            .httpsCallable(name)
            .call<dynamic>(data);
    return result.data;
  }

  Future<Map<String, Object?>> _invoke(
    String name,
    Map<String, dynamic> data,
  ) async {
    try {
      final raw = await _call(name, data);
      if (raw is! Map) {
        throw const PasadeeProxyException(
          'internal',
          'Unexpected response shape from server',
        );
      }
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } on FirebaseFunctionsException catch (e) {
      throw PasadeeProxyException(e.code, e.message ?? e.code);
    }
  }

  @override
  Future<ProxyChatReply> chat({
    required List<Map<String, String>> messages,
    int maxTokens = 1024,
    double temperature = 0.4,
  }) async {
    final m = await _invoke('pasadeeChat', {
      'messages': messages,
      'maxTokens': maxTokens,
      'temperature': temperature,
    });
    final content = m['content'];
    if (content is! String || content.isEmpty) {
      throw const PasadeeProxyException('internal', 'Empty reply from server');
    }
    return ProxyChatReply(
      content: content,
      model: (m['model'] as String?) ?? '',
      latencyMs: (m['latencyMs'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<List<double>?> embed({
    required String text,
    required String backend,
  }) async {
    try {
      final m = await _invoke('pasadeeEmbed', {
        'text': text,
        'backend': backend,
      });
      final e = m['embedding'];
      if (e is! List || e.isEmpty) {
        throw const PasadeeProxyException('internal', 'Empty embedding');
      }
      return [for (final x in e) (x as num).toDouble()];
    } on PasadeeProxyException catch (e) {
      if (e.code == 'failed-precondition') return null;
      rethrow;
    }
  }
}
