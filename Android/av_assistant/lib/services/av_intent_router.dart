import 'av_skill_cache.dart';
import 'file_search_engine.dart';
import 'local_command_engine.dart';

enum AVIntentKind {
  duplicateSearch,
  fileSearch,
  largeFileSearch,
  storageBrowse,
  storageCleanup,
  launchApp,
  general,
}

class AVIntent {
  const AVIntent(this.kind, {this.appKey});

  final AVIntentKind kind;
  final String? appKey;
}

class AVIntentRouter {
  AVIntentRouter(
      {LocalCommandEngine? commandEngine, FileSearchEngine? fileSearchEngine})
      : _commandEngine = commandEngine ?? LocalCommandEngine(),
        _fileSearchEngine = fileSearchEngine ?? FileSearchEngine();

  final LocalCommandEngine _commandEngine;
  final FileSearchEngine _fileSearchEngine;

  AVIntent classify(String input) {
    if (_commandEngine.isDuplicateSearchCommand(input)) {
      return const AVIntent(AVIntentKind.duplicateSearch);
    }
    if (_commandEngine.isLargeFileSearchCommand(input)) {
      return const AVIntent(AVIntentKind.largeFileSearch);
    }
    if (_fileSearchEngine.isFileSearchCommand(input)) {
      return const AVIntent(AVIntentKind.fileSearch);
    }
    if (_commandEngine.isStorageBrowseCommand(input)) {
      return const AVIntent(AVIntentKind.storageBrowse);
    }
    if (_commandEngine.isStorageCleanupCommand(input)) {
      return const AVIntent(AVIntentKind.storageCleanup);
    }
    final appKey = _commandEngine.appKeyForCommand(input);
    if (appKey != null) {
      return AVIntent(AVIntentKind.launchApp, appKey: appKey);
    }
    return const AVIntent(AVIntentKind.general);
  }

  Future<AVIntent> classifyWithMemory(
    String input,
    AVSkillCache skillCache,
  ) async {
    final deterministic = classify(input);
    if (deterministic.kind != AVIntentKind.general) return deterministic;

    final skill = await skillCache.findMatch(input);
    if (skill == null || !skill.validated || skill.isExpired) {
      return deterministic;
    }
    final kind = AVIntentKind.values.where(
      (candidate) => candidate.name == skill.intentKind,
    );
    if (kind.isEmpty ||
        kind.first == AVIntentKind.general ||
        kind.first == AVIntentKind.storageCleanup ||
        kind.first == AVIntentKind.duplicateSearch) {
      return deterministic;
    }
    return AVIntent(
      kind.first,
      appKey: kind.first == AVIntentKind.launchApp ? skill.appKey : null,
    );
  }
}
