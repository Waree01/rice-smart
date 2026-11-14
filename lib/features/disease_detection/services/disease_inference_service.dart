import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../../../data/knowledge_base.dart';
import '../../../models/disease_result.dart';

/// Rice-disease classifier backed by an on-device TFLite model.
///
/// Loads the INT8 MobileNetV2 model from assets and runs it on the captured
/// photo. The model has a Rescaling layer baked in, so the input is raw
/// uint8 pixels [0,255] at 224×224 — no normalization is done in Dart. The
/// output is a 5-class float32 softmax; argmax → label via
/// `assets/models/disease_labels.txt` (labels are loaded at runtime, never
/// hard-coded by index).
class DiseaseInferenceService {
  /// Confidence below this threshold returns a "not confident" result
  /// and recommends retrying the photo.
  static const double confidenceFloor = 0.55;

  /// Model input is 224×224×3 (MobileNetV2).
  static const int _inputSize = 224;
  static const String _modelAsset = 'assets/models/rice_disease.tflite';
  static const String _labelsAsset = 'assets/models/disease_labels.txt';

  // Loaded lazily on first inference and cached for the service's lifetime.
  Interpreter? _interpreter;
  List<String>? _labels;

  Future<DiseaseResult> classify({
    required String imagePath,
  }) async {
    final prediction = await _runModel(imagePath);

    // Below the confidence floor the top class is not trustworthy (this is the
    // main driver of the lab-to-field generalization gap: field photos land on
    // a weak, low-probability argmax). Return an explicit "unsure" result and
    // steer the farmer to retry / ask an expert instead of naming a disease we
    // don't actually believe in.
    if (prediction.confidence < confidenceFloor) {
      return DiseaseResult(
        diseaseName: 'ไม่แน่ใจ — ระบุโรคไม่ได้',
        diseaseNameEn: 'Uncertain',
        confidence: prediction.confidence,
        severity: DiseaseSeverity.low,
        recommendation: _fallbackRecommendation,
        imagePath: imagePath,
        detectedAt: DateTime.now(),
      );
    }

    final kbEntry = await KnowledgeBase.instance.diseaseById(prediction.id);
    // A healthy leaf has no disease severity.
    final severity = prediction.id == 'healthy'
        ? DiseaseSeverity.low
        : _deriveSeverity(prediction.confidence);

    return DiseaseResult(
      diseaseName: kbEntry?['nameTh'] as String? ?? prediction.id,
      diseaseNameEn: kbEntry?['nameEn'] as String? ?? prediction.id,
      confidence: prediction.confidence,
      severity: severity,
      recommendation:
          (kbEntry?['recommendation'] as String?) ?? _fallbackRecommendation,
      details: _composeDetails(kbEntry),
      imagePath: imagePath,
      detectedAt: DateTime.now(),
    );
  }

  // ── Model ─────────────────────────────────────────────────────────
  Future<_Prediction> _runModel(String imagePath) async {
    final interpreter = await _loadInterpreter();
    final labels = await _loadLabels();

    // 1. Decode the photo, apply EXIF orientation (phone cameras store rotation
    //    in metadata — without this the model sees a sideways leaf), then resize
    //    to the model's 224×224 input.
    final bytes = await File(imagePath).readAsBytes();
    final rawDecoded = img.decodeImage(bytes);
    if (rawDecoded == null) {
      throw const FormatException('อ่านไฟล์รูปภาพไม่สำเร็จ');
    }
    final decoded = img.bakeOrientation(rawDecoded);
    final resized =
        img.copyResize(decoded, width: _inputSize, height: _inputSize);

    // 2. Build the uint8 input tensor [1, 224, 224, 3] of raw RGB pixels.
    //    No normalization here — the model's Rescaling layer handles it.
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

    // 3. Output tensor [1, N] float32 softmax probabilities.
    final output = List.generate(1, (_) => List.filled(labels.length, 0.0));
    interpreter.run(input, output);

    // 4. argmax → label (index maps into disease_labels.txt).
    final scores = output[0];
    var best = 0;
    for (var i = 1; i < scores.length; i++) {
      if (scores[i] > scores[best]) best = i;
    }
    final label = best < labels.length ? labels[best] : labels.last;
    return _Prediction(label, scores[best].toDouble());
  }

  Future<Interpreter> _loadInterpreter() async {
    final existing = _interpreter;
    if (existing != null) return existing;
    final raw = await rootBundle.load(_modelAsset);
    final interpreter = Interpreter.fromBuffer(raw.buffer.asUint8List());
    _interpreter = interpreter;
    return interpreter;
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

  DiseaseSeverity _deriveSeverity(double confidence) {
    if (confidence < 0.6) return DiseaseSeverity.low;
    if (confidence < 0.75) return DiseaseSeverity.medium;
    if (confidence < 0.88) return DiseaseSeverity.high;
    return DiseaseSeverity.critical;
  }

  String? _composeDetails(Map<String, dynamic>? kb) {
    if (kb == null) return null;
    final parts = <String>[];
    final pathogen = kb['pathogen'];
    if (pathogen is String && pathogen.isNotEmpty) {
      parts.add('เชื้อก่อโรค: $pathogen');
    }
    final symptoms = kb['symptoms'];
    if (symptoms is List && symptoms.isNotEmpty) {
      parts.add('อาการเด่น:\n• ${symptoms.join('\n• ')}');
    }
    final tips = kb['preventiveTips'];
    if (tips is List && tips.isNotEmpty) {
      parts.add('การป้องกัน:\n• ${tips.join('\n• ')}');
    }
    return parts.isEmpty ? null : parts.join('\n\n');
  }

  static const String _fallbackRecommendation =
      'ไม่แน่ใจชนิดโรค ลองถ่ายภาพใหม่ให้ชัดและเห็นอาการเด่น หรือปรึกษาเจ้าหน้าที่เกษตรในพื้นที่ครับ';
}

class _Prediction {
  final String id;
  final double confidence;
  const _Prediction(this.id, this.confidence);
}
