// ============================================================
// chatbot_providers.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: Riverpod providers และ ChatbotController ของแชตบอต "พัสดี" (Pasadee)
// เก็บประวัติแชต สถานะการตั้งค่า (อ่านออกเสียง, backend ของ embedding, RAG พร้อมหรือยัง)
// และประสานงาน LlmGateway (เรียก Typhoon) กับ RagService (ดึงความรู้เสริม) เพื่อสร้างคำตอบ
// ถูกใช้โดย chatbot_screen.dart และ benchmark_screen.dart
// ============================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';
import 'package:uuid/uuid.dart';

import '../../../config/env.dart';
import '../../../core/services/embedding_service.dart';
import '../../../core/services/llm_gateway.dart';
import '../../../core/services/pasadee_proxy.dart';
import '../../../core/services/rag_service.dart';
import '../../../models/chat_message.dart';
import '../../../models/farmer_profile.dart';
import '../../profile/providers/profile_providers.dart';

/// Cloud Functions proxy that holds the LLM/embedding keys server-side.
/// ตัวกลางเรียก Cloud Functions (คีย์อยู่ที่เซิร์ฟเวอร์ ไม่อยู่ในแอป)
final pasadeeProxyProvider =
    Provider<PasadeeProxy>((ref) => CloudFunctionsPasadeeProxy());

/// Shared singleton — wraps Dio + provider adapters.
/// LlmGateway คือประตูกลางที่ส่งคำถามไปยัง Typhoon (LLM ภาษาไทย)
final llmGatewayProvider = Provider<LlmGateway>(
  (ref) => LlmGateway(proxy: ref.watch(pasadeeProxyProvider)),
);

/// Embedding + RAG singletons.
/// Embedding แปลงข้อความเป็นเวกเตอร์ ใช้ค้นหาเอกสารที่เกี่ยวข้อง
/// (RAG = Retrieval-Augmented Generation: ค้นความรู้มาแนบ prompt ก่อนถามโมเดล)
final embeddingServiceProvider = Provider<EmbeddingService>(
  (ref) => EmbeddingService(proxy: ref.watch(pasadeeProxyProvider)),
);

/// RagService ใช้ embedder ที่เลือกไว้สร้างดัชนีและค้นเอกสารความรู้เกษตร
final ragServiceProvider = Provider<RagService>(
  (ref) => RagService(
    embedder: ref.watch(embeddingServiceProvider),
  ),
);

/// Whether Pasadee should speak replies aloud (TTS).
/// ค่าเริ่มต้นปิดไว้ ผู้ใช้เปิดได้จากไอคอนลำโพงบน AppBar ของหน้าแชต
final autoSpeakProvider = StateProvider<bool>((ref) => false);

/// UI-selected embedding backend (for RAG thesis comparison).
final embeddingBackendProvider =
    StateProvider<EmbeddingBackend>((ref) => EmbeddingBackend.wangchanberta);

/// True once the RAG index is built (one-time per app launch).
/// หน้าจอใช้ค่านี้โชว์ไอคอน "RAG พร้อมใช้" บน AppBar
final ragReadyProvider = StateProvider<bool>((ref) => false);

/// Chat history + loading state.
/// state คือรายการข้อความทั้งหมดในบทสนทนา (ข้อความแรกคือคำทักทายของพัสดี)
class ChatbotController extends StateNotifier<List<ChatMessage>> {
  /// รับ gateway, rag และ ref (ไว้อ่านค่าตั้งค่า/โปรไฟล์ตอนส่งข้อความ) แล้วเริ่มด้วยคำทักทาย
  ChatbotController(this._gateway, this._rag, this._ref) : super([_greeting()]);

  final LlmGateway _gateway;
  final RagService _rag;
  final Ref _ref;
  final _logger = Logger();
  final _uuid = const Uuid();

  /// สร้างข้อความทักทายเริ่มต้นของพัสดี (id คงที่ 'greeting' เพื่อกรองออกจากประวัติที่ส่งให้ LLM)
  static ChatMessage _greeting() => ChatMessage(
        id: 'greeting',
        role: ChatRole.assistant,
        content:
            'สวัสดีค่ะ หนูชื่อน้องข้าวหอม ชาวนาเสมือนประจำแอป RiceSmart 🌾\n'
            'มีเรื่องข้าวอะไรสงสัย ถามได้เลยค่ะ ไม่ว่าจะเป็นการปลูกข้าว โรคข้าว '
            'แมลงศัตรูพืช ปุ๋ย การให้น้ำ หรือวางแผนตามสภาพอากาศ',
        timestamp: DateTime.now(),
        // ไม่ระบุ provider เพื่อไม่ให้ขึ้นป้าย "via ..." ใต้คำทักทาย
      );

  /// Append a user turn and request a Pasadee reply.
  /// ขั้นตอน: ตัดช่องว่าง -> เพิ่มข้อความผู้ใช้ + ข้อความ "กำลังคิด..." (placeholder)
  /// -> ประกอบ context -> ถาม LLM gateway -> แทนที่ placeholder ด้วยคำตอบหรือข้อความผิดพลาด
  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    // ข้อความของผู้ใช้
    final userMsg = ChatMessage(
      id: _uuid.v4(),
      role: ChatRole.user,
      content: trimmed,
      timestamp: DateTime.now(),
    );
    // ข้อความ placeholder ของพัสดี แสดงจุดไข่ปลาเคลื่อนไหวระหว่างรอ LLM
    final loadingMsg = ChatMessage(
      id: _uuid.v4(),
      role: ChatRole.assistant,
      content: 'กำลังคิด...',
      timestamp: DateTime.now(),
      isLoading: true,
    );
    state = [...state, userMsg, loadingMsg];

    try {
      // อ่านโปรไฟล์ชาวนา (ใช้ปรับคำตอบให้ตรงบริบท)
      final profile = _ref.read(profileControllerProvider);
      // History = state minus greeting, just-added user turn, and the
      // loading placeholder we're about to fill.
      final history = state
          .where(
            (m) =>
                m.id != loadingMsg.id &&
                m.id != userMsg.id &&
                m.id != 'greeting' &&
                !m.isLoading &&
                !m.isError,
          )
          .toList();

      // ประกอบข้อความเสริม system prompt (โปรไฟล์ + ความรู้จาก RAG) แล้วส่งคำถามไป LLM gateway
      final suffix = await _buildSystemPromptSuffix(trimmed, profile);
      final response = await _gateway.sendMessage(
        userMessage: trimmed,
        apiKeys: Env.providerKeys,
        history: history,
        systemPromptSuffix: suffix,
      );
      // สำเร็จ: แทนที่ placeholder ด้วยคำตอบจริง พร้อมระบุเจ้า LLM ที่ตอบ (response.provider)
      state = [
        for (final m in state)
          if (m.id == loadingMsg.id)
            m.copyWith(
              content: response.content,
              isLoading: false,
              provider: response.provider,
            )
          else
            m,
      ];
    } catch (e, s) {
      // ล้มเหลว: บันทึก log และแสดงข้อความผิดพลาดที่อ่านเข้าใจง่ายแทน placeholder
      _logger.e('Pasadee reply failed', error: e, stackTrace: s);
      state = [
        for (final m in state)
          if (m.id == loadingMsg.id)
            m.copyWith(
              content: _friendlyError(e),
              isLoading: false,
              isError: true,
            )
          else
            m,
      ];
    }
  }

  /// Compose the per-turn system prompt suffix from profile + RAG hits.
  /// คืน null ถ้าไม่มีบริบทใดเลย
  Future<String?> _buildSystemPromptSuffix(
    String query,
    FarmerProfile? profile,
  ) async {
    // ส่วนที่ 1: บริบทชาวนาจากโปรไฟล์ (ชื่อ จังหวัด ขนาดแปลงนา)
    final parts = <String>[];
    if (profile != null) {
      final buf = StringBuffer('บริบทของชาวนา:');
      buf.write(' ชื่อ "${profile.name}"');
      if (profile.provinceTh != null && profile.provinceTh!.isNotEmpty) {
        buf.write(' จังหวัด ${profile.provinceTh}');
      }
      if (profile.farmSizeRai != null) {
        buf.write(' แปลงนา ${profile.farmSizeRai!.toStringAsFixed(1)} ไร่');
      }
      parts.add(buf.toString());
    }

    // ส่วนที่ 2: ถ้า RAG สร้างดัชนีแล้ว (คีย์ในเครื่องเป็นเพียง override ของนักพัฒนา ไม่ใช่เงื่อนไข) ให้ค้นความรู้ที่เกี่ยวกับคำถามมาแนบ
    if (_rag.isIndexed) {
      final apiKey = _embeddingApiKey(_rag.activeBackend);
      final suffix = await _rag.buildPromptSuffix(query: query, apiKey: apiKey);
      if (suffix != null) parts.add(suffix);
    }

    if (parts.isEmpty) return null;
    return parts.join('\n\n');
  }

  /// คีย์ override ของนักพัฒนา (ว่าง = เรียกผ่านเซิร์ฟเวอร์) ให้ตรงกับ backend ของ embedding ที่ใช้อยู่ (WangchanBERTa ผ่าน HuggingFace หรือ OpenAI)
  String _embeddingApiKey(EmbeddingBackend backend) {
    switch (backend) {
      case EmbeddingBackend.wangchanberta:
        return Env.huggingFaceApiKey;
      case EmbeddingBackend.openai:
        return Env.openaiApiKey;
    }
  }

  /// แปลงข้อผิดพลาดดิบเป็นข้อความภาษาไทยที่ชาวนาอ่านเข้าใจ
  /// (กรณี LLM ใช้ไม่ได้ มักเกิดจากไม่มีอินเทอร์เน็ตหรือเซิร์ฟเวอร์ขัดข้อง)
  String _friendlyError(Object e) {
    final raw = e.toString();
    if (raw.contains('LlmGatewayException')) {
      return 'ขออภัยค่ะ ตอนนี้น้องข้าวหอมติดต่อเครื่องช่วยคิดไม่ได้ '
          'กรุณาลองใหม่อีกครั้งหลังจากเช็คสัญญาณอินเทอร์เน็ต';
    }
    return 'ขออภัยค่ะ เกิดข้อผิดพลาด: $raw';
  }

  /// Wipe history back to the greeting.
  void clear() => state = [_greeting()];
}

/// Provider หลักที่หน้าจอแชต watch เพื่อรับรายการข้อความ และเรียก .notifier เพื่อ send/clear
final chatbotControllerProvider =
    StateNotifierProvider<ChatbotController, List<ChatMessage>>((ref) {
  return ChatbotController(
    ref.watch(llmGatewayProvider),
    ref.watch(ragServiceProvider),
    ref,
  );
});
