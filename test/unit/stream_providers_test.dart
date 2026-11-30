import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/services/auth_service.dart';
import 'package:rice_smart/features/admin/providers/admin_providers.dart';
import 'package:rice_smart/features/community/providers/community_providers.dart';

void main() {
  test('activeAlerts / outbreakClusters are empty when signed out', () async {
    final auth = StreamController<User?>();
    final container = ProviderContainer(
      overrides: [authStateProvider.overrideWith((ref) => auth.stream)],
    );
    addTearDown(() {
      container.dispose();
      auth.close();
    });
    container.listen(activeAlertsProvider, (_, __) {});
    container.listen(outbreakClustersProvider, (_, __) {});
    auth.add(null);
    final alerts = await container.read(activeAlertsProvider.future);
    final clusters = await container.read(outbreakClustersProvider.future);
    expect(alerts, isEmpty);
    expect(clusters, isEmpty);
  });
}
