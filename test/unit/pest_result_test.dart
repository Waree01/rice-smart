import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/models/pest_result.dart';

void main() {
  const detection = PestDetection(
    id: 'brown_planthopper',
    nameEn: 'Brown Planthopper',
    nameTh: 'เพลี้ยกระโดดสีน้ำตาล',
    confidence: 0.9,
    bbox: [0, 0, 1, 1],
  );

  PestResult make({
    List<PestDetection> detections = const [],
    PestResultStatus? status,
  }) =>
      status == null
          ? PestResult(
              detections: detections,
              recommendation: 'r',
              detectedAt: DateTime.now(),
            )
          : PestResult(
              detections: detections,
              recommendation: 'r',
              detectedAt: DateTime.now(),
              status: status,
            );

  group('PestResult', () {
    test('status defaults to identified', () {
      final r = make(detections: [detection]);
      expect(r.status, PestResultStatus.identified);
      expect(r.isOutOfScope, isFalse);
      expect(r.isUncertain, isFalse);
    });

    test('status getters reflect uncertain and outOfScope', () {
      expect(make(status: PestResultStatus.uncertain).isUncertain, isTrue);
      expect(make(status: PestResultStatus.uncertain).isOutOfScope, isFalse);
      expect(make(status: PestResultStatus.outOfScope).isOutOfScope, isTrue);
      expect(make(status: PestResultStatus.outOfScope).isUncertain, isFalse);
    });

    test('isEmpty and primary are unchanged', () {
      expect(make().isEmpty, isTrue);
      expect(make().primary, isNull);
      final r = make(detections: [detection]);
      expect(r.isEmpty, isFalse);
      expect(r.primary, detection);
    });
  });
}
