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
class PestInferenceService {
  /// Softmax below this returns an "unsure" (empty) result. Pests look alike
  /// (three planthoppers, two stem borers), so the floor is lower than disease.
  static const double confidenceFloor = 0.45;

  static const int _inputSize = 224;
  static const String _modelAsset = 'assets/models/rice_pest.tflite';
  static const String _labelsAsset = 'assets/models/pest_labels.txt';

  Interpreter? _interpreter;
  List<String>? _labels;
  bool _modelUnavailable = false;

  Future<PestResult> detect({required String imagePath}) async {
    final detection = await _runModel(imagePath);

    final detections = detection == null ? <PestDetection>[] : [detection];
    String recommendation =
        'ไม่พบศัตรูพืชชัดเจน ลองถ่ายให้ใกล้ตัวแมลงมากขึ้นและให้เห็นตัวเต็มตัวครับ';
    if (_modelUnavailable) {
      recommendation =
          'ยังไม่ได้ติดตั้งโมเดลจำแนกแมลง (ต้องเทรนแล้ววางไฟล์ rice_pest.tflite ก่อน)';
    } else if (detection != null) {
      final kbEntry = await KnowledgeBase.instance.pestById(detection.id);
      recommendation = (kbEntry?['recommendation'] as String?) ??
          'พบ ${detection.nameTh} ในแปลง ลองสำรวจรอบ ๆ กอเพิ่มเติมและจดบันทึกความเสียหายครับ';
    }

    return PestResult(
      detections: detections,
      recommendation: recommendation,
      imagePath: imagePath,
      detectedAt: DateTime.now(),
    );
  }

  // ── Model ─────────────────────────────────────────────────────────
  Future<PestDetection?> _runModel(String imagePath) async {
    final interpreter = await _loadInterpreter();
    if (interpreter == null) return null; // model asset not bundled yet
    final labels = await _loadLabels();

    // Decode, apply EXIF orientation, resize to the model's 224×224 input.
    final bytes = await File(imagePath).readAsBytes();
    final rawDecoded = img.decodeImage(bytes);
    if (rawDecoded == null) {
      throw const FormatException('อ่านไฟล์รูปภาพไม่สำเร็จ');
    }
    final decoded = img.bakeOrientation(rawDecoded);
    final resized =
        img.copyResize(decoded, width: _inputSize, height: _inputSize);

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

    final output = List.generate(1, (_) => List.filled(labels.length, 0.0));
    interpreter.run(input, output);

    // argmax → label (index maps into pest_labels.txt).
    final scores = output[0];
    var best = 0;
    for (var i = 1; i < scores.length; i++) {
      if (scores[i] > scores[best]) best = i;
    }
    final confidence = scores[best].toDouble();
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
  void dispose() {
    _interpreter?.close();
    _interpreter = null;
  }
}
