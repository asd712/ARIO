import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:av_assistant/services/av_ai_provider_manager.dart';

class _FakeProvider implements AVAIProvider {
  _FakeProvider(this.id, this.action);

  @override
  final String id;
  final Future<String?> Function() action;

  @override
  Future<String?> generate(String prompt) => action();
}

void main() {
  test('falls through to next provider when first is unavailable', () async {
    final manager = AVAIProviderManager(providers: [
      _FakeProvider('primary', () async {
        throw const AVAIProviderException(AVAIProviderFailureKind.unavailable);
      }),
      _FakeProvider('secondary', () async => ' پاسخ دوم '),
    ]);

    final result = await manager.generate('سلام');
    expect(result?.text, 'پاسخ دوم');
    expect(result?.providerId, 'secondary');
    expect(result?.attempts.length, 2);
  });

  test('falls through after rate limit and records cooldown', () async {
    var firstCalls = 0;
    final manager = AVAIProviderManager(providers: [
      _FakeProvider('limited', () async {
        firstCalls++;
        throw const AVAIProviderException(
          AVAIProviderFailureKind.rateLimited,
          retryAfter: Duration(minutes: 5),
        );
      }),
      _FakeProvider('backup', () async => 'ready'),
    ]);

    expect((await manager.generate('test'))?.providerId, 'backup');
    expect(manager.cooldowns['limited'], isNotNull);
    expect((await manager.generate('test'))?.providerId, 'backup');
    expect(firstCalls, 1);
  });

  test('times out a stalled provider and continues', () async {
    final manager = AVAIProviderManager(
      providers: [
        _FakeProvider('stalled', () => Completer<String?>().future),
        _FakeProvider('fast', () async => 'ok'),
      ],
      providerTimeout: const Duration(milliseconds: 20),
      requestTimeout: const Duration(milliseconds: 200),
    );

    final result = await manager.generate('test');
    expect(result?.providerId, 'fast');
    expect(result?.attempts.first.reason, 'timeout');
  });

  test('returns null promptly when every provider fails', () async {
    final manager = AVAIProviderManager(
      providers: [
        _FakeProvider('one', () async => null),
        _FakeProvider('two', () async {
          throw StateError('offline');
        }),
      ],
      providerTimeout: const Duration(milliseconds: 30),
      requestTimeout: const Duration(milliseconds: 100),
    );

    expect(await manager.generate('test'), isNull);
  });

  test('empty prompt does not call providers', () async {
    var called = false;
    final manager = AVAIProviderManager(providers: [
      _FakeProvider('one', () async {
        called = true;
        return 'ok';
      }),
    ]);

    expect(await manager.generate('  '), isNull);
    expect(called, isFalse);
  });
}
