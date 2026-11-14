import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/diagnosis_history_service.dart';
import '../../../models/diagnosis_record.dart';

/// Shared history store (singleton per ProviderScope).
final diagnosisHistoryServiceProvider =
    Provider<DiagnosisHistoryService>((ref) => DiagnosisHistoryService());

/// The farmer's saved diagnoses, newest first. Invalidated after each
/// new inference so the history screen refreshes.
final diagnosisHistoryProvider =
    FutureProvider<List<DiagnosisRecord>>((ref) async {
  return ref.watch(diagnosisHistoryServiceProvider).all();
});
