// ============================================================
// config/env.dart
// ------------------------------------------------------------
// ตัวอ่านค่าตั้งค่าสภาพแวดล้อม (environment) เช่น API key ของ LLM แต่ละเจ้า, TMD, HuggingFace
// จากไฟล์ .env ผ่านแพ็กเกจ flutter_dotenv ใช้โดยชั้น service/gateway ของแชทบอท
// และ main.dart; ถ้าไม่มีคีย์จะคืนสตริงว่าง เพื่อให้แอปทำงานต่อได้แบบลดความสามารถ
// ============================================================

import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Runtime environment — loads secrets from an asset-bundled `.env` file.
///
/// Setup:
/// 1. Copy `.env.example` to `.env` at the project root.
/// 2. Optionally populate keys. They are developer overrides for direct
///    provider calls; production chat and embeddings go through the
///    `pasadeeChat` / `pasadeeEmbed` Cloud Functions, which hold the keys.
/// 3. Call `await Env.load()` from `main()` before `runApp`.
///
/// Security notes:
/// * `.env` is bundled as an asset; this is NOT a strong secret store.
///   Production builds should ship with no provider keys at all: LLM and
///   embedding calls are routed through the Cloud Function proxy.
/// * Treat API keys as semi-public — rotate on any suspected leak.
// abstract: ป้องกันการสร้างอินสแตนซ์ — ใช้เป็นกลุ่ม static เท่านั้น
abstract class Env {
  /// ธงกันโหลดซ้ำ — ทำให้ load() เรียกกี่ครั้งก็ปลอดภัย
  static bool _loaded = false;

  /// Loads environment variables. Tries `.env` first (developer local
  /// override, gitignored), then `.env.example` (bundled default with
  /// empty values). Safe to call multiple times.
  static Future<void> load() async {
    if (_loaded) return;
    // ลองโหลด .env (ของนักพัฒนา) ก่อน ถ้าไม่มีค่อยถอยไปใช้ .env.example
    for (final candidate in const ['.env', '.env.example']) {
      try {
        await dotenv.load(fileName: candidate);
        break;
      } catch (_) {
        // Try next candidate.
      }
    }
    _loaded = true;
  }

  /// อ่านค่าตาม key; ถ้าไม่มีให้คืน '' (ไม่ throw) เพื่อให้แอปไม่ล่มเมื่อขาดคีย์
  static String _get(String key) => dotenv.maybeGet(key) ?? '';

  // คีย์ของผู้ให้บริการแต่ละราย อ่านจาก .env ตามชื่อตัวแปร
  static String get claudeApiKey => _get('CLAUDE_API_KEY');
  static String get openaiApiKey => _get('OPENAI_API_KEY');
  static String get geminiApiKey => _get('GEMINI_API_KEY');
  static String get typhoonApiKey => _get('TYPHOON_API_KEY');
  static String get tmdApiKey => _get('TMD_API_KEY');
  static String get huggingFaceApiKey => _get('HUGGINGFACE_API_KEY');

  /// True once `load()` has completed (or silently failed).
  static bool get isLoaded => _loaded;

  /// Map of chat provider id → optional local api key (developer override).
  /// An empty value makes `LlmGateway.sendMessage` use the Cloud Function proxy.
  /// Only Typhoon answers Pasadee chat. The Claude/Gemini keys above are
  /// currently unused (the cloud vision second opinion was removed; image
  /// analysis is on-device only) and the OpenAI key serves the optional
  /// embedding backend, not the chat gateway.
  ///
  /// (ภาษาไทย) แผนที่ id ผู้ให้บริการแชต -> API key ในเครื่อง (ไม่บังคับ; ว่าง = เรียกผ่านเซิร์ฟเวอร์)
  static Map<String, String> get providerKeys => {
        'typhoon': typhoonApiKey,
      };
}
