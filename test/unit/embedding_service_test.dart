import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/services/embedding_service.dart';
import 'package:rice_smart/core/services/pasadee_proxy.dart';

class _FakeProxy implements PasadeeProxy {
  _FakeProxy({this.result, this.error});
  final List<double>? result;
  final Object? error;
  final List<String> backends = [];

  @override
  Future<List<double>?> embed({
    required String text,
    required String backend,
  }) async {
    backends.add(backend);
    if (error != null) throw error!;
    return result;
  }

  @override
  Future<ProxyChatReply> chat({
    required List<Map<String, String>> messages,
    int maxTokens = 1024,
    double temperature = 0.4,
  }) =>
      throw UnimplementedError();
}

void main() {
  group('EmbeddingService', () {
    test('proxy path normalises to unit length', () async {
      final proxy = _FakeProxy(result: [3.0, 4.0]);
      final v = await EmbeddingService(proxy: proxy).embed(
        text: 'ข้าว',
        backend: EmbeddingBackend.openai,
      );
      expect(v, isNotNull);
      expect(
        math.sqrt(v!.fold<double>(0, (a, x) => a + x * x)),
        closeTo(1, 1e-9),
      );
      expect(proxy.backends, ['openai']);
    });

    test('proxy returning null gives null', () async {
      final v = await EmbeddingService(proxy: _FakeProxy()).embed(
        text: 'ข้าว',
        backend: EmbeddingBackend.wangchanberta,
      );
      expect(v, isNull);
    });

    test('proxy throwing gives null', () async {
      final v = await EmbeddingService(
        proxy:
            _FakeProxy(error: const PasadeeProxyException('unavailable', 'x')),
      ).embed(text: 'ข้าว', backend: EmbeddingBackend.wangchanberta);
      expect(v, isNull);
    });

    test('empty text gives null without calling the proxy', () async {
      final proxy = _FakeProxy(result: [1.0]);
      final v = await EmbeddingService(proxy: proxy).embed(
        text: '  ',
        backend: EmbeddingBackend.openai,
      );
      expect(v, isNull);
      expect(proxy.backends, isEmpty);
    });

    test('a local key uses the direct path, not the proxy', () async {
      final proxy = _FakeProxy(result: [1.0]);
      // No network in tests: the direct call fails and yields null, but the
      // proxy must never be consulted.
      await EmbeddingService(proxy: proxy).embed(
        text: 'ข้าว',
        backend: EmbeddingBackend.openai,
        apiKey: 'sk-test',
      );
      expect(proxy.backends, isEmpty);
    });
  });
}
