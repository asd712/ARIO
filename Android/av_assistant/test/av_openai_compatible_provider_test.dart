import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:av_assistant/services/av_ai_provider_manager.dart';
import 'package:av_assistant/services/av_openai_compatible_provider.dart';

void main() {
  AVOpenAICompatibleProvider provider({
    required AVHttpTransport transport,
    String endpoint = 'https://api.example.test/v1/chat/completions',
    String? key = 'test-token',
  }) =>
      AVOpenAICompatibleProvider(
        id: 'test-provider',
        endpoint: Uri.parse(endpoint),
        model: 'test-model',
        loadApiKey: () async => key,
        transport: transport,
      );

  test('sends OpenAI-compatible request with injected credential', () async {
    var sentHeaders = <String, String>{};
    var sentBody = <String, dynamic>{};
    final client = provider(transport: (uri, headers, body) async {
      expect(uri.path, '/v1/chat/completions');
      sentHeaders = headers;
      sentBody = jsonDecode(body) as Map<String, dynamic>;
      return const AVHttpResponse(
        200,
        '{"choices":[{"message":{"content":"  پاسخ آماده است  "}}]}',
      );
    });

    expect(await client.generate('سلام'), 'پاسخ آماده است');
    expect(sentHeaders['authorization'], 'Bearer test-token');
    expect(sentBody['model'], 'test-model');
    expect(sentBody['messages'], [
      {'role': 'user', 'content': 'سلام'},
    ]);
  });

  test('maps rate limit and retry-after seconds', () async {
    final client = provider(
        transport: (uri, headers, body) async =>
            const AVHttpResponse(429, '{"retry_after":45}'));

    await expectLater(
      client.generate('test'),
      throwsA(
        isA<AVAIProviderException>()
            .having((e) => e.kind, 'kind', AVAIProviderFailureKind.rateLimited)
            .having(
                (e) => e.retryAfter, 'retryAfter', const Duration(seconds: 45)),
      ),
    );
  });

  test('maps authentication failure without exposing credential', () async {
    final client = provider(
      key: 'secret-value',
      transport: (uri, headers, body) async =>
          const AVHttpResponse(401, '{"error":"unauthorized"}'),
    );
    await expectLater(
      client.generate('test'),
      throwsA(isA<AVAIProviderException>().having(
        (e) => e.kind,
        'kind',
        AVAIProviderFailureKind.unauthorized,
      )),
    );
  });

  test('rejects non-TLS remote endpoints', () async {
    var called = false;
    final client = provider(
      endpoint: 'http://api.example.test/chat/completions',
      transport: (uri, headers, body) async {
        called = true;
        return const AVHttpResponse(200, '{}');
      },
    );
    await expectLater(
      client.generate('test'),
      throwsA(isA<AVAIProviderException>()),
    );
    expect(called, isFalse);
  });

  test('does not call transport for blank prompt or missing key', () async {
    var calls = 0;
    final client = provider(
      key: null,
      transport: (uri, headers, body) async {
        calls++;
        return const AVHttpResponse(200, '{}');
      },
    );
    expect(await client.generate('  '), isNull);
    await expectLater(
      client.generate('test'),
      throwsA(isA<AVAIProviderException>()),
    );
    expect(calls, 0);
  });

  test('rejects malformed successful response', () async {
    final client = provider(
        transport: (uri, headers, body) async =>
            const AVHttpResponse(200, '{"unexpected":true}'));
    await expectLater(
      client.generate('test'),
      throwsA(isA<AVAIProviderException>().having(
        (e) => e.kind,
        'kind',
        AVAIProviderFailureKind.invalid,
      )),
    );
  });
}
