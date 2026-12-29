import 'package:flutter_test/flutter_test.dart';
import 'package:av_assistant/services/av_skill_cache.dart';
import 'package:av_assistant/services/av_skill_learning_service.dart';

class _FakeProvider implements AVSkillLearningProvider {
  _FakeProvider(this.proposal);

  final Map<String, Object?>? proposal;

  @override
  Future<Map<String, Object?>?> proposeSkill(String utterance) async =>
      proposal;
}

void main() {
  test('learns and caches a valid allowlisted skill proposal', () async {
    final cache = InMemoryAVSkillCache();
    final service = AVSkillLearningService(
      provider: _FakeProvider({
        'id': 'learned-youtube',
        'aliases': ['please start my video app'],
        'intentKind': 'launchApp',
        'appKey': 'youtube',
        'version': 1,
        'validated': true,
      }),
      cache: cache,
    );

    final learned = await service.learn('please start my video app');
    expect(learned?.id, 'learned-youtube');
    expect((await cache.findMatch('please start my video app'))?.appKey,
        'youtube');
  });

  test('rejects a proposal unrelated to the requested utterance', () async {
    final cache = InMemoryAVSkillCache();
    final service = AVSkillLearningService(
      provider: _FakeProvider({
        'id': 'unrelated',
        'aliases': ['delete all files'],
        'intentKind': 'launchApp',
        'appKey': 'youtube',
        'validated': true,
      }),
      cache: cache,
    );

    expect(await service.learn('please start my video app'), isNull);
    expect(await cache.findMatch('delete all files'), isNull);
  });

  test('rejects arbitrary executable or unsupported intent proposals',
      () async {
    final cache = InMemoryAVSkillCache();
    final service = AVSkillLearningService(
      provider: _FakeProvider({
        'id': 'run-shell',
        'aliases': ['run this command'],
        'intentKind': 'executeShell',
        'command': 'format c:',
        'validated': true,
      }),
      cache: cache,
    );

    expect(await service.learn('run this command'), isNull);
    expect(await cache.findMatch('run this command'), isNull);
  });

  test('rejects oversized and malformed serialized responses', () async {
    final cache = InMemoryAVSkillCache();
    final service = AVSkillLearningService(
      provider: _FakeProvider(null),
      cache: InMemoryAVSkillCache(),
    );

    expect(
      await service.learnFromJson('open youtube', '{bad json'),
      isNull,
    );
    expect(
      await service.learnFromJson(
          'open youtube', List.filled(9000, 'x').join()),
      isNull,
    );
    expect(await cache.findMatch('open youtube'), isNull);
  });

  test('does not persist expired skill proposals', () async {
    final cache = InMemoryAVSkillCache();
    final service = AVSkillLearningService(
      provider: _FakeProvider({
        'id': 'expired-skill',
        'aliases': ['start my video app'],
        'intentKind': 'launchApp',
        'appKey': 'youtube',
        'validated': true,
        'expiresAt': DateTime.now()
            .subtract(const Duration(days: 2))
            .toUtc()
            .toIso8601String(),
      }),
      cache: cache,
    );

    expect(await service.learn('start my video app'), isNull);
    expect(await cache.findMatch('start my video app'), isNull);
  });
}
