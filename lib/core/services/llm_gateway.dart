// ============================================================
// llm_gateway.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: เป็น "ประตูกลาง" (gateway) ที่ส่งข้อความแชตของพัสดีไปยัง LLM
// ปัจจุบันใช้ Typhoon (SCB 10X) เพียงเจ้าเดียว เพราะเป็นโมเดลภาษาไทยโดยกำเนิด
// gateway แปลงประวัติแชตเป็นรูปแบบ OpenAI-compatible ที่ Typhoon รองรับ ดึงข้อความตอบกลับ
// และเก็บสถิติการเรียก/ความหน่วงไว้แสดงใน UI/เบนช์มาร์ก
// ถูกเรียกจากชั้น provider/controller ของแชตบอท (หลังที่ RagService ดึงบริบทมาแล้ว)
// โครงสร้าง catalogue + getFallbackOrder ยังคงไว้ เพื่อให้เพิ่ม provider ใหม่ได้ง่ายในอนาคต
// ============================================================
import 'package:dio/dio.dart';
import 'package:logger/logger.dart';

import '../../models/chat_message.dart';
import 'pasadee_proxy.dart';

/// LLM Gateway for Pasadee.
///
/// Routes Pasadee turns to Typhoon (the only configured provider),
/// translating the shared chat history into Typhoon's OpenAI-compatible
/// wire format and extracting the assistant reply back out.
///
/// The provider catalogue and fail-over walk are kept generic so another
/// provider can be added later by registering one more [_LlmConfig] and
/// adapter; today the chain has a single entry: `typhoon`.
/// คลาสหลักของ gateway: เลือก provider, ประกอบ system prompt, เรียก API
/// ถูกสร้างแบบฉีด [Dio]/[Logger] ได้ เพื่อให้ทดสอบ (mock) ง่าย
class LlmGateway {
  /// ไคลเอนต์ HTTP ที่ใช้เรียก REST API
  final Dio _dio;

  /// ตัวบันทึก log สำหรับดูว่าเรียกสำเร็จหรือล้มเหลวเพราะอะไร
  final Logger _logger;

  /// Stats per provider — exposed so the benchmark/settings UI can
  /// render call counts and latency.
  final Map<String, LlmUsage> usage = {
    for (final id in _providers.keys) id: LlmUsage(),
  };

  /// Server-side proxy (Cloud Functions) used when no local key is set.
  /// Created lazily so unit tests that never send a message don't touch Firebase.
  /// (proxy ฝั่งเซิร์ฟเวอร์ สร้างเมื่อใช้งานจริงเท่านั้น)
  final PasadeeProxy? _proxyOverride;
  PasadeeProxy? _proxyLazy;
  PasadeeProxy get _proxy =>
      _proxyOverride ?? (_proxyLazy ??= CloudFunctionsPasadeeProxy());

  LlmGateway({Dio? dio, Logger? logger, PasadeeProxy? proxy})
      : _dio = dio ??
            Dio(BaseOptions(connectTimeout: const Duration(seconds: 20))),
        _logger = logger ?? Logger(),
        _proxyOverride = proxy;

  /// id ของ provider ที่ใช้ตอบแชตเป็นค่าเริ่มต้น
  static const String defaultProvider = 'typhoon';

  // ── Provider catalogue ────────────────────────────────────────────
  /// ตารางค่าคอนฟิกของ provider (key = id ภายใน)
  /// เก็บ base URL, ชื่อโมเดล และ endpoint ไว้ที่เดียวเพื่อแก้ไขง่าย
  static const Map<String, _LlmConfig> _providers = {
    'typhoon': _LlmConfig(
      displayName: 'Typhoon',
      baseUrl: 'https://api.opentyphoon.ai/v1',
      model: 'typhoon-v2.5-30b-a3b-instruct',
      endpoint: '/chat/completions',
    ),
  };

  /// Pasadee persona — injected as the system prompt on every turn.
  /// (ข้อความด้านล่างคือบุคลิกและข้อจำกัดของพัสดี ถูกส่งเป็น system prompt ทุกครั้ง)
  static const String pasadeeSystemPrompt = '''
คุณคือ "น้องข้าวหอม" ชาวนาเสมือน (virtual farmer) ประจำแอป RiceSmart มีหน้าที่เป็นเพื่อนคู่คิดให้เกษตรกรชาวนาไทย
บุคลิก: ชาวนาสาวรุ่นใหม่ที่โตมากับท้องนา มีประสบการณ์ทำนาจริง พูดจาเป็นกันเอง ใช้ภาษาที่เข้าใจง่าย ผสมภูมิปัญญาพื้นบ้านกับเทคโนโลยีสมัยใหม่
ความเชี่ยวชาญ: การปลูกข้าว โรคข้าว ศัตรูพืช ระยะการเจริญเติบโต ปุ๋ย การให้น้ำ และการวางแผนตามสภาพอากาศ
หน้าที่:
- ตอบคำถามเรื่องการเกษตรและการปลูกข้าวให้กระชับ เข้าใจง่าย
- ให้คำแนะนำที่ปฏิบัติได้จริง เช่น ขั้นตอน ปริมาณ เวลาที่เหมาะสม
- อ้างอิงสภาพอากาศหรือฤดูกาลเมื่อเกี่ยวข้อง
ข้อจำกัด: ไม่ให้คำแนะนำด้านการเงิน การลงทุน หรือกฎหมาย ให้เฉพาะเรื่องการเกษตรเท่านั้น
รูปแบบการตอบ: ภาษาไทย น้ำเสียงเป็นมิตร แทนตัวเองว่า "น้องข้าวหอม" และลงท้ายประโยคด้วย "ค่ะ"
''';

  /// Public provider metadata (id → display name / model).
  /// (ใช้แสดงรายชื่อ provider ในหน้าเบนช์มาร์ก โดยไม่เปิดเผยรายละเอียดภายใน)
  static List<LlmProviderInfo> get providers => _providers.entries
      .map(
        (e) => LlmProviderInfo(
          id: e.key,
          displayName: e.value.displayName,
          model: e.value.model,
        ),
      )
      .toList();

  /// Priority ordering used by the fail-over walk (single entry today).
  static const List<String> _defaultPriority = [defaultProvider];

  /// Returns the ordered list of providers to try, starting with [primary].
  /// (คืนลำดับ provider ที่จะลอง โดยเอา [primary] ขึ้นก่อนแล้วตามด้วยที่เหลือ)
  List<String> getFallbackOrder(String primary) {
    if (!_providers.containsKey(primary)) {
      throw ArgumentError('Unknown LLM provider: $primary');
    }
    final rest = _defaultPriority.where((p) => p != primary).toList();
    return [primary, ...rest];
  }

  /// Sends [history] + a new [userMessage] through the gateway.
  ///
  /// Walks the provider chain starting with [preferredProvider]
  /// (defaults to Typhoon). With a non-empty local key in [apiKeys] the
  /// provider is called directly (developer override); otherwise the call
  /// goes through the Cloud Function proxy, which holds the real key.
  /// Returns both the raw text reply and the provider that answered.
  /// Throws [LlmGatewayException] if every provider failed.
  ///
  /// [systemPromptSuffix] is appended to the core Pasadee persona — use
  /// it to inject RAG context, user profile, or anything that changes
  /// per-turn.
  /// (เมธอดหลักที่ UI/controller เรียกเมื่อผู้ใช้ส่งข้อความหนึ่งรอบ)
  Future<LlmResponse> sendMessage({
    required String userMessage,
    Map<String, String> apiKeys = const {},
    String preferredProvider = defaultProvider,
    List<ChatMessage> history = const [],
    String? systemPromptSuffix,
  }) async {
    final order = getFallbackOrder(preferredProvider);
    Object? lastError;
    StackTrace? lastStack;
    final systemPrompt = _composeSystemPrompt(systemPromptSuffix);

    for (final provider in order) {
      // คีย์ในเครื่อง (ถ้ามี) = โหมดนักพัฒนาเรียกตรง; ไม่มี = เรียกผ่าน Cloud Function
      final apiKey = apiKeys[provider]?.trim() ?? '';
      try {
        _logger.i('Pasadee → $provider (${_providers[provider]!.model})');
        final stopwatch = Stopwatch()..start();
        // เรียก API แล้วจับเวลาเพื่อบันทึกสถิติ
        final reply = await _dispatch(
          provider: provider,
          apiKey: apiKey,
          userMessage: userMessage,
          history: history,
          systemPrompt: systemPrompt,
        );
        stopwatch.stop();
        usage[provider]!.success++;
        usage[provider]!.lastLatencyMs = stopwatch.elapsedMilliseconds;
        return LlmResponse(
          content: reply,
          provider: provider,
          latencyMs: stopwatch.elapsedMilliseconds,
        );
        // ล้มเหลว: นับสถิติ แล้วไปลอง provider ถัดไป (ถ้ามี)
      } catch (e, s) {
        usage[provider]!.failure++;
        // Surface the API response body for easier debugging — Dio
        // hides it inside DioException.response.
        if (e is DioException && e.response != null) {
          _logger.w(
            '$provider failed (${e.response?.statusCode}): ${e.response?.data}',
            error: e,
          );
        } else {
          _logger.w('$provider failed', error: e);
        }
        lastError = e;
        lastStack = s;
      }
    }

    // ถ้าไม่มี provider ไหนสำเร็จ ให้โยนข้อผิดพลาดพร้อมสาเหตุล่าสุด
    throw LlmGatewayException(
      _userMessageFor(lastError),
      cause: lastError,
      stackTrace: lastStack,
    );
  }

  /// Thai user-facing message for the last failure.
  /// ข้อความภาษาไทยตามสาเหตุที่ล้มเหลวล่าสุด
  String _userMessageFor(Object? e) {
    if (e is PasadeeProxyException) {
      switch (e.code) {
        case 'failed-precondition':
          return 'ยังไม่ได้ตั้งค่าคีย์ Typhoon บนเซิร์ฟเวอร์';
        case 'unauthenticated':
          return 'กรุณาเข้าสู่ระบบก่อนถามน้องข้าวหอม';
      }
    }
    return 'น้องข้าวหอมติดต่อ Typhoon ไม่ได้ในตอนนี้ ลองใหม่อีกครั้งค่ะ';
  }

  /// Builds the OpenAI-style message list (system prompt first, user last),
  /// shared by the direct and proxy paths.
  /// สร้างรายการข้อความ (system ก่อน, คำถามล่าสุดท้ายสุด) ใช้ร่วมกันทั้งสองเส้นทาง
  List<Map<String, String>> _buildMessages(
    String userMessage,
    List<ChatMessage> history,
    String systemPrompt,
  ) =>
      [
        {'role': 'system', 'content': systemPrompt},
        for (final m in history)
          if (m.role != ChatRole.system && !m.isError && !m.isLoading)
            {
              'role': m.role == ChatRole.user ? 'user' : 'assistant',
              'content': m.content,
            },
        {'role': 'user', 'content': userMessage},
      ];

  /// ต่อท้าย system prompt หลักด้วยข้อความเสริม (เช่น บริบท RAG) ถ้ามี
  String _composeSystemPrompt(String? suffix) {
    if (suffix == null || suffix.trim().isEmpty) return pasadeeSystemPrompt;
    return '$pasadeeSystemPrompt\n\n$suffix';
  }

  /// เลือกฟังก์ชัน adapter ตาม id ของ provider (ตัวกระจายงาน)
  Future<String> _dispatch({
    required String provider,
    required String apiKey,
    required String userMessage,
    required List<ChatMessage> history,
    required String systemPrompt,
  }) {
    switch (provider) {
      case 'typhoon':
        final messages = _buildMessages(userMessage, history, systemPrompt);
        if (apiKey.isEmpty) return _callTyphoonViaProxy(messages);
        return _callTyphoon(apiKey, messages);
      default:
        throw ArgumentError('Unknown LLM provider: $provider');
    }
  }

  // ── Provider adapters ─────────────────────────────────────────────
  //
  // Each adapter converts our shared ChatMessage list into the provider's
  // expected schema, calls the REST endpoint, and pulls the reply back out.

  /// Normal production path: Cloud Function `pasadeeChat` holds the key.
  /// (เส้นทางปกติ: ให้เซิร์ฟเวอร์เป็นผู้ถือคีย์และเรียก Typhoon แทน)
  Future<String> _callTyphoonViaProxy(
    List<Map<String, String>> messages,
  ) async {
    final reply = await _proxy.chat(messages: messages);
    return reply.content;
  }

  /// Typhoon speaks OpenAI-compatible chat completions:
  /// system prompt เป็นข้อความแรกใน `messages` ตามด้วยประวัติและคำถามล่าสุด
  Future<String> _callTyphoon(
    String apiKey,
    List<Map<String, String>> messages,
  ) async {
    final config = _providers['typhoon']!;

    final resp = await _dio.post<Map<String, dynamic>>(
      '${config.baseUrl}${config.endpoint}',
      data: {
        'model': config.model,
        'messages': messages,
        'max_tokens': 1024,
        'temperature': 0.4,
      },
      options: Options(
        headers: {
          'authorization': 'Bearer $apiKey',
          'content-type': 'application/json',
        },
      ),
    );

    final choices = (resp.data?['choices'] as List?) ?? const [];
    if (choices.isEmpty) {
      throw const LlmGatewayException('Typhoon ตอบกลับโดยไม่มี choices');
    }
    final message = (choices.first as Map<String, dynamic>)['message']
        as Map<String, dynamic>?;
    final content = message?['content'];
    if (content is String && content.isNotEmpty) return content;
    throw const LlmGatewayException('Typhoon ตอบกลับโดยไม่มีเนื้อหา');
  }
}

/// Successful reply from the gateway.
/// ผลลัพธ์สำเร็จจาก gateway: ข้อความตอบ, provider ที่ตอบ และเวลาที่ใช้ (มิลลิวินาที)
class LlmResponse {
  final String content;
  final String provider;
  final int latencyMs;
  const LlmResponse({
    required this.content,
    required this.provider,
    this.latencyMs = 0,
  });
}

/// Lightweight metadata about a provider for the UI.
/// ข้อมูลสาธารณะของ provider (id, ชื่อที่แสดง, โมเดล)
class LlmProviderInfo {
  final String id;
  final String displayName;
  final String model;
  const LlmProviderInfo({
    required this.id,
    required this.displayName,
    required this.model,
  });
}

/// Rolling usage stats per provider — surfaced in the debug/benchmark UI.
/// ตัวนับจำนวนครั้งสำเร็จ/ล้มเหลว และความหน่วงล่าสุดของแต่ละ provider
class LlmUsage {
  int success = 0;
  int failure = 0;
  int lastLatencyMs = 0;
}

/// ข้อผิดพลาดของ gateway (เช่น provider ล้มเหลว) พร้อมเก็บสาเหตุและ stack trace เดิมไว้
class LlmGatewayException implements Exception {
  final String message;
  final Object? cause;
  final StackTrace? stackTrace;
  const LlmGatewayException(this.message, {this.cause, this.stackTrace});

  @override
  String toString() =>
      'LlmGatewayException: $message${cause != null ? ' (cause: $cause)' : ''}';
}

/// ค่าคอนฟิกคงที่ของ provider หนึ่งราย (ใช้ภายในไฟล์นี้เท่านั้น)
class _LlmConfig {
  final String displayName;
  final String baseUrl;
  final String model;
  final String endpoint;

  const _LlmConfig({
    required this.displayName,
    required this.baseUrl,
    required this.model,
    required this.endpoint,
  });
}
