// ============================================================
// voice_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: ตัวห่อบริการเสียงภาษาไทย ทั้งแปลงเสียงเป็นข้อความ (STT) และอ่านข้อความออกเสียง (TTS)
// ใช้ engine ของระบบปฏิบัติการ (iOS/Android) ไม่เรียกบริการคลาวด์ จึงเป็นมิตรกับความเป็นส่วนตัว
// ให้ผู้ใช้พูดคุยกับแชตบอทพัสดีได้ ถูกเรียกจากหน้าจอแชต โดยเริ่มระบบแบบ lazy เมื่อใช้งานครั้งแรก
// ============================================================
import 'package:flutter_tts/flutter_tts.dart';
import 'package:logger/logger.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Speech-to-text + text-to-speech wrapper, locked to Thai.
///
/// Both libraries delegate to the OS: on iOS it's Siri's recognizer,
/// on Android it's Google's offline/online recognizer. No cloud STT
/// service is called — privacy-friendly and works without network on
/// most devices.
/// บริการเสียง: จัดการการเริ่มระบบ STT/TTS และการฟัง/พูดแบบภาษาไทย
class VoiceService {
  VoiceService({Logger? logger}) : _logger = logger ?? Logger();

  final Logger _logger;

  /// engine แปลงเสียงพูดเป็นข้อความ
  final SpeechToText _stt = SpeechToText();

  /// engine อ่านข้อความออกเสียง
  final FlutterTts _tts = FlutterTts();

  /// STT พร้อมใช้งานแล้วหรือยัง (ผ่านการ initialize)
  bool _sttReady = false;

  /// TTS พร้อมใช้งานแล้วหรือยัง
  bool _ttsReady = false;

  /// เริ่มระบบ STT (ทำครั้งเดียว) คืน true ถ้าพร้อม เช่น ผู้ใช้อนุญาตไมโครโฟนแล้ว
  Future<bool> initStt() async {
    if (_sttReady) return true;
    try {
      _sttReady = await _stt.initialize(
        onError: (e) => _logger.w('STT error', error: e),
        onStatus: (s) => _logger.d('STT status: $s'),
      );
    } catch (e) {
      _logger.w('STT init failed', error: e);
      _sttReady = false;
    }
    return _sttReady;
  }

  /// ตั้งค่า TTS เป็นภาษาไทย ความเร็วพูด 0.5 และระดับเสียงปกติ
  Future<void> initTts() async {
    if (_ttsReady) return;
    try {
      await _tts.setLanguage('th-TH');
      await _tts.setSpeechRate(0.5);
      await _tts.setPitch(1.0);
      _ttsReady = true;
    } catch (e) {
      _logger.w('TTS init failed', error: e);
      _ttsReady = false;
    }
  }

  /// กำลังฟังเสียงอยู่หรือไม่
  bool get isListening => _stt.isListening;

  /// Start recognition; the callback fires for every partial and the
  /// final result. Returns false if STT couldn't start.
  /// (เปิดโหมดบอกตามเสียง และรับผลบางส่วนระหว่างพูดด้วย)
  Future<bool> startListening({
    required void Function(String text, bool finalResult) onResult,
  }) async {
    if (!await initStt()) return false;
    try {
      await _stt.listen(
        localeId: 'th_TH',
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
        ),
        onResult: (r) => onResult(r.recognizedWords, r.finalResult),
      );
      return true;
    } catch (e) {
      _logger.w('STT listen failed', error: e);
      return false;
    }
  }

  /// หยุดฟังเสียง (กลืนข้อผิดพลาดเพราะไม่กระทบการทำงานหลัก)
  Future<void> stopListening() async {
    try {
      await _stt.stop();
    } catch (_) {}
  }

  /// อ่านข้อความออกเสียง โดยหยุดเสียงเดิมก่อนเพื่อไม่ให้ซ้อนกัน
  Future<void> speak(String text) async {
    await initTts();
    if (!_ttsReady) return;
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (e) {
      _logger.w('TTS speak failed', error: e);
    }
  }

  /// หยุดการอ่านออกเสียงทันที
  Future<void> stopSpeaking() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
