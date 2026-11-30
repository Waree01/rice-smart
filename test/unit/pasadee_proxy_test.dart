import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rice_smart/core/services/pasadee_proxy.dart';

void main() {
  test('chat parses a Map<Object?, Object?> response', () async {
    String? name;
    Map<String, dynamic>? sent;
    final proxy = CloudFunctionsPasadeeProxy(
      call: (n, d) async {
        name = n;
        sent = d;
        return <Object?, Object?>{
          'content': 'hi',
          'model': 'm',
          'latencyMs': 12,
        };
      },
    );
    final r = await proxy.chat(
      messages: const [
        {'role': 'user', 'content': 'x'},
      ],
    );
    expect(name, 'pasadeeChat');
    expect(sent!['maxTokens'], 1024);
    expect((r.content, r.model, r.latencyMs), ('hi', 'm', 12));
  });

  test('FirebaseFunctionsException maps to PasadeeProxyException', () async {
    final proxy = CloudFunctionsPasadeeProxy(
      call: (n, d) async => throw FirebaseFunctionsException(
        code: 'unauthenticated',
        message: 'no',
      ),
    );
    await expectLater(
      proxy.chat(messages: const []),
      throwsA(
        isA<PasadeeProxyException>()
            .having((e) => e.code, 'code', 'unauthenticated'),
      ),
    );
  });

  test('embed returns doubles; failed-precondition gives null', () async {
    final ok = CloudFunctionsPasadeeProxy(
      call: (n, d) async => {
        'embedding': [1, 2.5],
        'backend': 'openai',
        'dim': 2,
      },
    );
    expect(await ok.embed(text: 't', backend: 'openai'), [1.0, 2.5]);
    final none = CloudFunctionsPasadeeProxy(
      call: (n, d) async => throw FirebaseFunctionsException(
        code: 'failed-precondition',
        message: 'no key',
      ),
    );
    expect(await none.embed(text: 't', backend: 'openai'), isNull);
  });
}
