// ============================================================
// pest_inference_service.dart
// ------------------------------------------------------------
// ไฟล์นี้ทำอะไร: Service ชั้นล่างที่รันโมเดล TFLite (rice_pest.tflite) บนเครื่องเพื่อจำแนกแมลงศัตรูข้าว
//   รับ path รูป -> ย่อรูป 224x224 -> รันโมเดล -> เลือกคลาสที่คะแนนสูงสุด
//   แล้วจับคู่กับคำแนะนำจาก KnowledgeBase ส่งคืนเป็น PestResult
//   ถูกเรียกจาก PestDetectionController (pest_providers.dart)
// ============================================================
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../../../core/constants/canonical_labels.dart';
import '../../../data/knowledge_base.dart';
import '../../../models/pest_result.dart';

/// Rice-pest identifier backed by an on-device TFLite classifier.
///
/// Mirrors `DiseaseInferenceService`: an INT8 MobileNetV2 model with a baked-in
/// Rescaling layer, so the input is raw uint8 pixels [0,255] at 224×224. The
/// output is an N-class float32 softmax; argmax → label via
/// `assets/models/pest_labels.txt` (labels loaded at runtime, never hard-coded
/// by index). IP102 images are close-ups of the insect itself, so this runs in
/// the app's "identify insect" mode — one insect per photo (classification, not
/// multi-box detection).
///
/// If the model asset is not bundled yet (before the pest model has been
/// trained on Colab), [detect] degrades gracefully to an empty result instead
/// of throwing, so the rest of the app keeps working.
///
///
/// (ไทย) คลาสนี้เป็นชั้นบริการ ไม่ยุ่งกับ UI: โหลดโมเดลและ label จาก assets
/// แบบ lazy (โหลดเมื่อใช้ครั้งแรก) แล้วเก็บแคชไว้ใช้ซ้ำ
class PestInferenceService {
  /// Softmax below this returns an "unsure" (empty) result. Pests look alike
  /// (three planthoppers, two stem borers), so the floor is lower than disease.
  ///
  ///
  /// (ไทย) เกณฑ์ความมั่นใจขั้นต่ำ ต่ำกว่านี้ถือว่า "ไม่แน่ใจ" และไม่แสดงผล
  static const double confidenceFloor = 0.45;

  /// ขนาดด้านของรูปที่โมเดลต้องการ (224x224 พิกเซล)
  static const int _inputSize = 224;

  /// ที่อยู่ไฟล์โมเดลและไฟล์รายชื่อคลาสใน assets (โหลดจาก assets เท่านั้น ไม่โหลดจากเน็ต)
  static const String _modelAsset = 'assets/models/rice_pest.tflite';
  static const String _labelsAsset = 'assets/models/pest_labels.txt';

  /// ตัวรันโมเดล TFLite (null จนกว่าจะโหลดสำเร็จ)
  Interpreter? _interpreter;

  /// รายชื่อคลาสตามลำดับ index ของ output โมเดล (แคชไว้หลังโหลดครั้งแรก)
  List<String>? _labels;

  /// true เมื่อไม่พบไฟล์โมเดลใน assets จะได้ไม่พยายามโหลดซ้ำ
  bool _modelUnavailable = false;

  /// จำแนกศัตรูพืชจากรูปที่ path ที่ให้ แล้วประกอบเป็น [PestResult]
  /// พร้อมข้อความแนะนำภาษาไทย (ไม่ throw ถ้าโมเดลยังไม่ถูกติดตั้ง)
  Future<PestResult> detect({required String imagePath}) async {
    // รันโมเดล: ได้ null ถ้าความมั่นใจต่ำหรือไม่มีโมเดล
    final detection = await _runModel(imagePath);

    final detections = detection == null ? <PestDetection>[] : [detection];
    // ข้อความเริ่มต้นกรณีไม่พบศัตรูพืชชัดเจน
    String recommendation =
        'ไม่พบศัตรูพืชชัดเจน ลองถ่ายให้ใกล้ตัวแมลงมากขึ้นและให้เห็นตัวเต็มตัวครับ';
    // กรณีไม่มีโมเดล แจ้งผู้ใช้/ผู้พัฒนา; กรณีพบแมลง ดึงคำแนะนำจาก KnowledgeBase
    if (_modelUnavailable) {
      recommendation =
          'ยังไม่ได้ติดตั้งโมเดลจำแนกแมลง (ต้องเทรนแล้ววางไฟล์ rice_pest.tflite ก่อน)';
    } else if (detection != null) {
      final kbEntry = await KnowledgeBase.instance.pestById(detection.id);
      recommendation = (kbEntry?['recommendation'] as String?) ??
          'พบ ${detection.nameTh} ในแปลง ลองสำรวจรอบ ๆ กอเพิ่มเติมและจดบันทึกความเสียหายครับ';
    }

    // ห่อผลลัพธ์พร้อมเวลาที่ตรวจเพื่อใช้บันทึกประวัติ
    return PestResult(
      detections: detections,
      recommendation: recommendation,
      imagePath: imagePath,
      detectedAt: DateTime.now(),
    );
  }

  // ── Model ─────────────────────────────────────────────────────────
  /// ขั้นตอนหลักของโมเดล: โหลด -> เตรียมรูป -> รัน -> argmax
  /// คืน null ถ้าไม่มีโมเดลหรือคะแนนสูงสุดต่ำกว่า [confidenceFloor]
  Future<PestDetection?> _runModel(String imagePath) async {
    // โหลดโมเดล TFLite และรายชื่อ label จาก assets
    final interpreter = await _loadInterpreter();
    if (interpreter == null) return null; // model asset not bundled yet
    final labels = await _loadLabels();

    // (ไทย) ถอดรหัสรูป หมุนตามข้อมูล EXIF แล้วปรับขนาดเป็น 224x224 ก่อนส่งเข้าโมเดล
    // Decode, apply EXIF orientation, resize to the model's 224×224 input.
    final bytes = await File(imagePath).readAsBytes();
    final rawDecoded = img.decodeImage(bytes);
    if (rawDecoded == null) {
      throw const FormatException('อ่านไฟล์รูปภาพไม่สำเร็จ');
    }
    final decoded = img.bakeOrientation(rawDecoded);
    final resized =
        img.copyResize(decoded, width: _inputSize, height: _inputSize);

    // (ไทย) สร้าง input tensor [1,224,224,3] จากค่า pixel RGB (0-255)
    // ไม่ต้อง normalize เองเพราะโมเดลมี Rescaling อยู่ในตัวแล้ว
    // uint8 input tensor [1, 224, 224, 3] — the model's Rescaling layer
    // normalizes internally, so no division here.
    final input = List.generate(
      1,
      (_) => List.generate(
        _inputSize,
        (y) => List.generate(_inputSize, (x) {
          final p = resized.getPixel(x, y);
          return [p.r.toInt(), p.g.toInt(), p.b.toInt()];
        }),
      ),
    );

    // เตรียมที่เก็บ output (คะแนน softmax ต่อคลาส) แล้วสั่งโมเดลรัน
    final output = List.generate(1, (_) => List.filled(labels.length, 0.0));
    interpreter.run(input, output);

    // (ไทย) เลือกคลาสที่ได้คะแนนสูงสุด (argmax) แล้วแปลง index เป็นชื่อ label
    // argmax → label (index maps into pest_labels.txt).
    final scores = output[0];
    var best = 0;
    for (var i = 1; i < scores.length; i++) {
      if (scores[i] > scores[best]) best = i;
    }
    final confidence = scores[best].toDouble();
    // ถ้าไม่มั่นใจพอ ถือว่าไม่พบ เพื่อลดการแจ้งผิด
    if (confidence < confidenceFloor) return null;

    final id = best < labels.length ? labels[best] : labels.last;
    return PestDetection(
      id: id,
      nameEn: CanonicalLabels.nameEnFor(id),
      nameTh: CanonicalLabels.nameThFor(id),
      confidence: confidence,
      // Whole-frame box: this is a classifier, not a localizer. The UI lists
      // the result rather than drawing the box, so this is just a placeholder.
      bbox: const [0.0, 0.0, 1.0, 1.0],
    );
  }

  /// Loads the interpreter once. Returns null (and latches [_modelUnavailable])
  /// if the model asset is not bundled yet — the pest .tflite is produced by
  /// `ml/pest_model/train_pest_colab.ipynb` and dropped into assets/models/.
  ///
  ///
  /// (ไทย) โหลดโมเดลแบบ lazy และแคชไว้; ถ้าโหลดไม่ได้จะตั้งธง [_modelUnavailable]
  Future<Interpreter?> _loadInterpreter() async {
    if (_modelUnavailable) return null;
    final existing = _interpreter;
    if (existing != null) return existing;
    try {
      final raw = await rootBundle.load(_modelAsset);
      final interpreter = Interpreter.fromBuffer(raw.buffer.asUint8List());
      _interpreter = interpreter;
      return interpreter;
    } catch (_) {
      _modelUnavailable = true;
      return null;
    }
  }

  /// โหลดรายชื่อคลาสจาก pest_labels.txt (บรรทัดละหนึ่งคลาส ตัดบรรทัดว่างทิ้ง)
  /// ลำดับต้องตรงกับ index ของ output โมเดล
  Future<List<String>> _loadLabels() async {
    final existing = _labels;
    if (existing != null) return existing;
    final raw = await rootBundle.loadString(_labelsAsset);
    final labels = raw
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList(growable: false);
    _labels = labels;
    return labels;
  }

  /// Releases the native interpreter. Call when the service is disposed.
  ///
  ///
  /// (ไทย) ปิด interpreter เพื่อคืนหน่วยความจำฝั่ง native
  void dispose() {
    _interpreter?.close();
    _interpreter = null;
  }
}
