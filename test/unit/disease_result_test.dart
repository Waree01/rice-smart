import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/theme/app_colors.dart';
import 'package:rice_smart/models/disease_result.dart';

void main() {
  DiseaseResult make(DiseaseSeverity s) => DiseaseResult(
        diseaseName: 'x',
        diseaseNameEn: 'x',
        confidence: 0.8,
        severity: s,
        recommendation: '',
        detectedAt: DateTime.now(),
      );

  group('DiseaseResult', () {
    test('severity colour matches the palette', () {
      expect(make(DiseaseSeverity.low).severityColor, AppColors.diseaseLow);
      expect(
        make(DiseaseSeverity.medium).severityColor,
        AppColors.diseaseMedium,
      );
      expect(make(DiseaseSeverity.high).severityColor, AppColors.diseaseHigh);
      expect(
        make(DiseaseSeverity.critical).severityColor,
        AppColors.diseaseCritical,
      );
    });

    test('Thai severity label is populated for every band', () {
      for (final s in DiseaseSeverity.values) {
        expect(make(s).severityLabelTh, isNotEmpty);
      }
    });

    test('status defaults to identified', () {
      final r = make(DiseaseSeverity.low);
      expect(r.status, DiseaseResultStatus.identified);
      expect(r.isUncertain, isFalse);
      expect(r.isOutOfScope, isFalse);
    });

    test('status getters reflect uncertain and outOfScope', () {
      DiseaseResult withStatus(DiseaseResultStatus st) => DiseaseResult(
            diseaseName: 'x',
            diseaseNameEn: 'x',
            confidence: 0.5,
            severity: DiseaseSeverity.low,
            recommendation: '',
            detectedAt: DateTime.now(),
            status: st,
          );
      expect(withStatus(DiseaseResultStatus.uncertain).isUncertain, isTrue);
      expect(withStatus(DiseaseResultStatus.uncertain).isOutOfScope, isFalse);
      expect(withStatus(DiseaseResultStatus.outOfScope).isOutOfScope, isTrue);
      expect(withStatus(DiseaseResultStatus.outOfScope).isUncertain, isFalse);
    });
  });
}
