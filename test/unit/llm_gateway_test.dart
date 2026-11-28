import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/services/llm_gateway.dart';

void main() {
  group('LlmGateway', () {
    final gateway = LlmGateway();

    test('default provider is Typhoon', () {
      expect(LlmGateway.defaultProvider, 'typhoon');
    });

    test('getFallbackOrder returns Typhoon as the only provider', () {
      expect(gateway.getFallbackOrder('typhoon'), ['typhoon']);
    });

    test('throws ArgumentError on an unknown provider id', () {
      expect(
        () => gateway.getFallbackOrder('grok'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('retired providers are no longer part of the chain', () {
      for (final id in ['claude', 'gpt', 'gemini']) {
        expect(
          () => gateway.getFallbackOrder(id),
          throwsA(isA<ArgumentError>()),
          reason: '$id should have been removed from the gateway',
        );
      }
    });

    test('system prompt introduces Nong Khao Hom as a virtual farmer', () {
      const p = LlmGateway.pasadeeSystemPrompt;
      expect(p, contains('น้องข้าวหอม'));
      expect(p, contains('ชาวนาเสมือน'));
      expect(p, contains('ค่ะ'));
      expect(p, isNot(contains('พัสดี')));
    });

    test('provider catalogue exposes only Typhoon', () {
      final ids = LlmGateway.providers.map((p) => p.id).toSet();
      expect(ids, {'typhoon'});
    });

    test('provider catalogue includes Typhoon with the current model', () {
      final typhoon = LlmGateway.providers.firstWhere((p) => p.id == 'typhoon');
      expect(typhoon.displayName, 'Typhoon');
      expect(typhoon.model, 'typhoon-v2.5-30b-a3b-instruct');
    });

    test('sendMessage rejects a preferred provider that is not configured',
        () async {
      expect(
        () => gateway.sendMessage(
          userMessage: 'สวัสดี',
          preferredProvider: 'grok',
          apiKeys: const {},
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('sendMessage defaults to Typhoon when no provider is given', () async {
      // No key configured → the walk skips Typhoon and throws without
      // touching the network. Reaching LlmGatewayException (not
      // ArgumentError) proves the default id resolved to a known provider.
      await expectLater(
        () => gateway.sendMessage(
          userMessage: 'สวัสดี',
          apiKeys: const {'typhoon': ''},
        ),
        throwsA(isA<LlmGatewayException>()),
      );
    });

    test('sendMessage throws LlmGatewayException when no key is configured',
        () async {
      await expectLater(
        () => gateway.sendMessage(
          userMessage: 'สวัสดี',
          preferredProvider: 'typhoon',
          apiKeys: const {'typhoon': ''},
        ),
        throwsA(isA<LlmGatewayException>()),
      );
    });

    test('Pasadee prompt includes farming expertise keywords', () {
      const p = LlmGateway.pasadeeSystemPrompt;
      expect(p, contains('ข้าว'));
      expect(p, contains('โรค'));
      expect(p, contains('ศัตรูพืช'));
    });

    test('Pasadee prompt explicitly excludes financial advice', () {
      const p = LlmGateway.pasadeeSystemPrompt;
      expect(p, contains('ไม่ให้'));
      expect(p, contains('การเงิน'));
    });

    test('usage tracker is initialized for Typhoon only', () {
      expect(gateway.usage.keys, ['typhoon']);
    });

    test('usage entries start with zero calls', () {
      for (final usage in gateway.usage.values) {
        expect(usage.success, 0);
        expect(usage.failure, 0);
      }
    });
  });

  group('LlmResponse', () {
    test('LlmResponse stores content, provider, and latency', () {
      const response = LlmResponse(
        content: 'Test response',
        provider: 'typhoon',
        latencyMs: 250,
      );

      expect(response.content, 'Test response');
      expect(response.provider, 'typhoon');
      expect(response.latencyMs, 250);
    });
  });

  group('LlmUsage', () {
    test('LlmUsage initializes with zero calls', () {
      final usage = LlmUsage();
      expect(usage.success, 0);
      expect(usage.failure, 0);
      expect(usage.lastLatencyMs, 0);
    });

    test('LlmUsage tracks total calls', () {
      final usage = LlmUsage()
        ..success = 5
        ..failure = 2;

      expect(usage.success, 5);
      expect(usage.failure, 2);
    });
  });

  group('LlmProviderInfo', () {
    test('LlmProviderInfo stores id, displayName, and model', () {
      const info = LlmProviderInfo(
        id: 'test-provider',
        displayName: 'Test Provider',
        model: 'test-model-1.0',
      );

      expect(info.id, 'test-provider');
      expect(info.displayName, 'Test Provider');
      expect(info.model, 'test-model-1.0');
    });
  });

  group('LlmGatewayException', () {
    test('LlmGatewayException has correct string representation', () {
      const exception = LlmGatewayException('All providers failed');
      expect(exception.toString(), contains('All providers failed'));
    });
  });
}
