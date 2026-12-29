import 'package:flutter_test/flutter_test.dart';
import 'package:av_assistant/services/av_intent_router.dart';
import 'package:av_assistant/services/av_skill_cache.dart';
import 'package:av_assistant/services/av_skill_definition.dart';

void main() {
  test('stores and finds a validated skill using normalized aliases', () async {
    final cache = InMemoryAVSkillCache();
    await cache.save(const AVSkillDefinition(
      id: 'open-youtube-alias',
      aliases: ['لطفاً یوتیوب را باز کن'],
      intentKind: 'launchApp',
      appKey: 'youtube',
      validated: true,
    ));
    final found = await cache.findMatch('لطفا يوتيوب را باز کن');
    expect(found?.id, 'open-youtube-alias');
  });

  test('rejects unvalidated skills', () async {
    final cache = InMemoryAVSkillCache();
    expect(
      () => cache.save(const AVSkillDefinition(
        id: 'unsafe',
        aliases: ['do something'],
        intentKind: 'launchApp',
        appKey: 'youtube',
      )),
      throwsArgumentError,
    );
  });

  test('does not cache unsupported or destructive intent kinds', () async {
    final cache = InMemoryAVSkillCache();
    expect(
      () => cache.save(const AVSkillDefinition(
        id: 'cleanup',
        aliases: ['clean all files'],
        intentKind: 'storageCleanup',
        validated: true,
      )),
      throwsArgumentError,
    );
  });

  test('uses cached skill only when deterministic routing has no match',
      () async {
    final cache = InMemoryAVSkillCache();
    await cache.save(const AVSkillDefinition(
      id: 'cached-youtube',
      aliases: ['please start my video app'],
      intentKind: 'launchApp',
      appKey: 'youtube',
      validated: true,
    ));
    final router = AVIntentRouter();
    final cached = await router.classifyWithMemory(
      'please start my video app',
      cache,
    );
    expect(cached.kind, AVIntentKind.launchApp);
    expect(cached.appKey, 'youtube');
    final deterministic = await router.classifyWithMemory('open chrome', cache);
    expect(deterministic.kind, AVIntentKind.launchApp);
    expect(deterministic.appKey, 'chrome');
  });

  test('does not use expired cached skills', () async {
    final cache = InMemoryAVSkillCache();
    await cache.save(AVSkillDefinition(
      id: 'expired',
      aliases: const ['start my video app'],
      intentKind: 'launchApp',
      appKey: 'youtube',
      validated: true,
      expiresAt: DateTime.now().subtract(const Duration(days: 1)),
    ));
    final result = await AVIntentRouter().classifyWithMemory(
      'start my video app',
      cache,
    );
    expect(result.kind, AVIntentKind.general);
  });
}
