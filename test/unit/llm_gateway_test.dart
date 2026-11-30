import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/services/llm_gateway.dart';
import 'package:rice_smart/core/services/pasadee_proxy.dart';
import 'package:rice_smart/models/chat_message.dart';

class _FakeProxy implements PasadeeProxy {
  _FakeProxy({this.error});
  final PasadeeProxyException? error;
  int calls = 0;
  List<Map<String, String>>? lastMessages;

  @override
  Future<ProxyChatReply> chat({
    required List<Map<String, String>> messages,
    int maxTokens = 1024,
    double temperature = 0.4,
  }) async {
    calls++;
    lastMessages = messages;
    if (error != null) throw error!;
    return const ProxyChatReply(
      content: 'ตอบจากเซิร์ฟเวอร์',
      model: 'm',
      latencyMs: 5,
    );
  }

  @override
  Future<List<double>?> embed({
    required String text,
    required String backend,
  }) =>
      throw UnimplementedError();
}

class _CannedAdapter implements HttpClientAdapter {
  _CannedAdapter(this.body);
  final Map<String, dynamic> body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(
        jsonEncode(body),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );

  @override
  void close({bool force = false}) {}
}

final _t = DateTime(2026, 1, 1);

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
      // A throwing proxy proves the default id resolved to a known provider
      // (LlmGatewayException, not ArgumentError) without touching Firebase.
      final gw = LlmGateway(
        proxy: _FakeProxy(
          error: const PasadeeProxyException('unavailable', 'down'),
        ),
      );
      await expectLater(
        () => gw.sendMessage(userMessage: 'สวัสดี'),
        throwsA(isA<LlmGatewayException>()),
      );
    });

    test('no local key: uses proxy with system first, user last, clean history',
        () async {
      final proxy = _FakeProxy();
      final gw = LlmGateway(proxy: proxy);
      final res = await gw.sendMessage(
        userMessage: 'คำถามใหม่',
        apiKeys: const {'typhoon': ''},
        systemPromptSuffix: 'บริบท',
        history: [
          ChatMessage(
            timestamp: _t,
            id: '1',
            role: ChatRole.user,
            content: 'ถามก่อน',
          ),
          ChatMessage(
            timestamp: _t,
            id: '2',
            role: ChatRole.assistant,
            content: 'ตอบก่อน',
          ),
          ChatMessage(
            timestamp: _t,
            id: '3',
            role: ChatRole.assistant,
            content: 'พัง',
            isError: true,
          ),
          ChatMessage(
            timestamp: _t,
            id: '4',
            role: ChatRole.assistant,
            content: '',
            isLoading: true,
          ),
        ],
      );
      expect(proxy.calls, 1);
      final m = proxy.lastMessages!;
      expect(m.first['role'], 'system');
      expect(m.first['content'], contains('บริบท'));
      expect(m.skip(1).map((e) => e['role']), ['user', 'assistant', 'user']);
      expect(m.last, {'role': 'user', 'content': 'คำถามใหม่'});
      expect(res.content, 'ตอบจากเซิร์ฟเวอร์');
      expect(res.provider, 'typhoon');
    });

    test('local key present: proxy is not called (direct Typhoon path)',
        () async {
      final proxy = _FakeProxy();
      final dio = Dio()
        ..httpClientAdapter = _CannedAdapter({
          'choices': [
            {
              'message': {'content': 'ตอบตรง'},
            },
          ],
        });
      final gw = LlmGateway(dio: dio, proxy: proxy);
      final res = await gw.sendMessage(
        userMessage: 'hi',
        apiKeys: const {'typhoon': 'sk-test'},
      );
      expect(res.content, 'ตอบตรง');
      expect(proxy.calls, 0);
    });

    test('proxy failed-precondition maps to the Thai server-key message',
        () async {
      final gw = LlmGateway(
        proxy: _FakeProxy(
          error: const PasadeeProxyException('failed-precondition', 'no key'),
        ),
      );
      await expectLater(
        () => gw.sendMessage(userMessage: 'hi'),
        throwsA(
          isA<LlmGatewayException>().having(
            (e) => e.message,
            'message',
            'ยังไม่ได้ตั้งค่าคีย์ Typhoon บนเซิร์ฟเวอร์',
          ),
        ),
      );
    });

    test('proxy unauthenticated maps to the sign-in message', () async {
      final gw = LlmGateway(
        proxy: _FakeProxy(
          error: const PasadeeProxyException('unauthenticated', 'x'),
        ),
      );
      await expectLater(
        () => gw.sendMessage(userMessage: 'hi'),
        throwsA(
          isA<LlmGatewayException>().having(
            (e) => e.message,
            'message',
            'กรุณาเข้าสู่ระบบก่อนถามน้องข้าวหอม',
          ),
        ),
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
