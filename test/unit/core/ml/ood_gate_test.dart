import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/ml/ood_gate.dart';

void main() {
  const gate = OodGate(confidenceFloor: 0.55);
  const labels5 = ['a', 'b', 'c', 'd', 'e'];
  const labels6 = ['a', 'b', 'c', 'd', 'e', 'other'];

  group('OodGate', () {
    test('other as argmax -> outOfScope', () {
      final d = gate.evaluate([0.05, 0.05, 0.05, 0.05, 0.05, 0.75], labels6);
      expect(d.verdict, OodVerdict.outOfScope);
      expect(d.label, 'other');
      expect(d.confidence, 0.75);
      expect(d.isOutOfScope, isTrue);
    });

    test('other >= 0.30 but not argmax -> outOfScope', () {
      final d = gate.evaluate([0.6, 0.02, 0.02, 0.03, 0.03, 0.30], labels6);
      expect(d.verdict, OodVerdict.outOfScope);
      expect(d.confidence, 0.30);
      expect(d.otherScore, 0.30);
    });

    test('small other + confident in-domain -> accept', () {
      final d = gate.evaluate([0.9, 0.02, 0.02, 0.02, 0.02, 0.02], labels6);
      expect(d.verdict, OodVerdict.accept);
      expect(d.label, 'a');
      expect(d.confidence, 0.9);
      expect(d.isAccepted, isTrue);
    });

    test('no other label and max below floor -> uncertain', () {
      final d = gate.evaluate([0.4, 0.15, 0.15, 0.15, 0.15], labels5);
      expect(d.verdict, OodVerdict.uncertain);
      expect(d.label, 'a');
    });

    test('confident with good margin -> accept with label and confidence', () {
      final d = gate.evaluate([0.05, 0.8, 0.05, 0.05, 0.05], labels5);
      expect(d.verdict, OodVerdict.accept);
      expect(d.label, 'b');
      expect(d.confidence, 0.8);
      expect(d.margin, closeTo(0.75, 1e-9));
    });

    test('small margin -> uncertain', () {
      final d = gate.evaluate([0.58, 0.5, 0.0, 0.0, 0.0], labels5);
      expect(d.verdict, OodVerdict.uncertain);
      expect(d.margin, lessThan(0.10));
    });

    test('flat distribution -> uncertain via entropy', () {
      const flatGate = OodGate(confidenceFloor: 0.1, marginFloor: 0.0);
      final d = flatGate.evaluate([0.2, 0.2, 0.2, 0.2, 0.2], labels5);
      expect(d.normalizedEntropy, closeTo(1.0, 1e-9));
      expect(d.verdict, OodVerdict.uncertain);
    });

    test('labels shorter than scores uses the shorter length', () {
      final d = gate.evaluate([0.9, 0.05, 0.05, 0.9], const ['a', 'b', 'c']);
      expect(d.verdict, OodVerdict.accept);
      expect(d.label, 'a');
    });

    test('scores shorter than labels does not throw', () {
      final d = gate.evaluate([0.9, 0.1], labels6);
      expect(d.label, 'a');
    });

    test('all-zero scores -> uncertain', () {
      final d = gate.evaluate([0, 0, 0, 0, 0], labels5);
      expect(d.verdict, OodVerdict.uncertain);
      expect(d.normalizedEntropy, 0);
    });

    test('single class above floor -> accept', () {
      final d = gate.evaluate([0.9], const ['a']);
      expect(d.verdict, OodVerdict.accept);
      expect(d.normalizedEntropy, 0);
    });

    test('empty input -> uncertain', () {
      final d = gate.evaluate([], []);
      expect(d.verdict, OodVerdict.uncertain);
    });
  });
}
