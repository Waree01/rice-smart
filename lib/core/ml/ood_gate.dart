// ============================================================
// core/ml/ood_gate.dart
// ------------------------------------------------------------
// ด่านตรวจ "นอกขอบเขต" (out-of-distribution) สำหรับผลลัพธ์ softmax ของโมเดลจำแนกโรค/ศัตรูข้าว
// ตัดสินว่าผลควรเชื่อ (accept), ไม่แน่ใจ (uncertain) หรือรูปไม่ใช่ใบข้าว/แมลงศัตรูข้าว (outOfScope)
// เป็น Dart ล้วน ไม่ import Flutter เพื่อให้ทดสอบหน่วยได้ง่าย
// ============================================================

import 'dart:math' as math;

/// Verdict of [OodGate.evaluate].
///
/// (ไทย) accept = เชื่อผลได้, uncertain = ไม่แน่ใจ, outOfScope = ไม่ใช่ภาพที่โมเดลรองรับ
enum OodVerdict { accept, uncertain, outOfScope }

/// Result of one gate evaluation, with the signals that drove it.
///
/// (ไทย) ผลตัดสินพร้อมค่าสัญญาณต่าง ๆ (ความมั่นใจ, คะแนน other, margin, entropy)
class OodDecision {
  final OodVerdict verdict;

  /// Winning in-domain label, or [OodGate.otherLabel] when out of scope.
  final String label;

  /// Score of [label] (for out-of-scope: the `other` score).
  final double confidence;

  /// Score assigned to the `other` class (0 when the model has none).
  final double otherScore;

  /// Top-1 minus top-2 among in-domain scores.
  final double margin;

  /// Shannon entropy of all scores divided by ln(N), in [0, 1].
  final double normalizedEntropy;

  const OodDecision({
    required this.verdict,
    required this.label,
    required this.confidence,
    required this.otherScore,
    required this.margin,
    required this.normalizedEntropy,
  });

  bool get isAccepted => verdict == OodVerdict.accept;
  bool get isOutOfScope => verdict == OodVerdict.outOfScope;
}

/// Decides whether a softmax output can be trusted.
///
/// Rules, in order: (1) an `other` class that wins or scores ≥ [otherFloor]
/// → out of scope; (2) best in-domain score < [confidenceFloor] → uncertain;
/// (3) top-1/top-2 margin < [marginFloor] → uncertain; (4) normalized entropy
/// > [entropyCeiling] → uncertain; otherwise accept. Works with models that
/// have no `other` class (rule 1 is then skipped).
///
/// (ไทย) ใช้ได้ทั้งโมเดล 5 คลาสเดิมและโมเดล 6 คลาสที่มี `other` ต่อท้าย
class OodGate {
  /// Label name of the "not a rice leaf / pest" class.
  static const String otherLabel = 'other';

  /// Minimum in-domain top score to accept.
  final double confidenceFloor;

  /// `other` score at or above this is treated as out of scope.
  final double otherFloor;

  /// Minimum top-1 minus top-2 gap to accept.
  final double marginFloor;

  /// Maximum normalized entropy to accept.
  final double entropyCeiling;

  const OodGate({
    required this.confidenceFloor,
    this.otherFloor = 0.30,
    this.marginFloor = 0.10,
    this.entropyCeiling = 0.80,
  });

  /// Evaluates [scores] aligned with [labels] (the shorter length wins).
  OodDecision evaluate(List<double> scores, List<String> labels) {
    final n = math.min(scores.length, labels.length);
    if (n == 0) {
      return const OodDecision(
        verdict: OodVerdict.uncertain,
        label: '',
        confidence: 0,
        otherScore: 0,
        margin: 0,
        normalizedEntropy: 0,
      );
    }

    final entropy = _normalizedEntropy(scores, n);
    final otherIdx = labels.take(n).toList().indexOf(otherLabel);
    final otherScore = otherIdx >= 0 ? scores[otherIdx] : 0.0;

    // Rule 1: explicit `other` class.
    if (otherIdx >= 0) {
      var argmax = 0;
      for (var i = 1; i < n; i++) {
        if (scores[i] > scores[argmax]) argmax = i;
      }
      if (argmax == otherIdx || otherScore >= otherFloor) {
        return OodDecision(
          verdict: OodVerdict.outOfScope,
          label: otherLabel,
          confidence: otherScore,
          otherScore: otherScore,
          margin: 0,
          normalizedEntropy: entropy,
        );
      }
    }

    // In-domain top-1 / top-2 (excluding `other`).
    var best = -1;
    var second = -1;
    for (var i = 0; i < n; i++) {
      if (i == otherIdx) continue;
      if (best < 0 || scores[i] > scores[best]) {
        second = best;
        best = i;
      } else if (second < 0 || scores[i] > scores[second]) {
        second = i;
      }
    }
    if (best < 0) {
      return OodDecision(
        verdict: OodVerdict.uncertain,
        label: '',
        confidence: 0,
        otherScore: otherScore,
        margin: 0,
        normalizedEntropy: entropy,
      );
    }
    final top = scores[best];
    final margin = top - (second < 0 ? 0.0 : scores[second]);

    OodVerdict verdict = OodVerdict.accept;
    if (scores.take(n).any((s) => s.isNaN)) {
      verdict = OodVerdict.uncertain; // corrupt output — never trust it
    } else if (top < confidenceFloor) {
      verdict = OodVerdict.uncertain; // Rule 2
    } else if (margin < marginFloor) {
      verdict = OodVerdict.uncertain; // Rule 3
    } else if (entropy > entropyCeiling) {
      verdict = OodVerdict.uncertain; // Rule 4
    }

    return OodDecision(
      verdict: verdict,
      label: labels[best],
      confidence: top,
      otherScore: otherScore,
      margin: margin,
      normalizedEntropy: entropy,
    );
  }

  /// H(scores) / ln(n); zeros contribute 0, single class gives 0.
  static double _normalizedEntropy(List<double> scores, int n) {
    if (n < 2) return 0;
    var h = 0.0;
    for (var i = 0; i < n; i++) {
      final p = scores[i];
      if (p > 0) h -= p * math.log(p);
    }
    return h / math.log(n);
  }
}
