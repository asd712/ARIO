import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'av_skill_definition.dart';

abstract class AVSkillCache {
  Future<AVSkillDefinition?> findMatch(String input);
  Future<void> save(AVSkillDefinition skill);
  Future<void> clear();
}

class SecureStorageAVSkillCache implements AVSkillCache {
  SecureStorageAVSkillCache({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _storageKey = 'av.skill_cache.v1';
  static const _maxSkills = 500;

  final FlutterSecureStorage _storage;
  List<AVSkillDefinition>? _skills;

  Future<List<AVSkillDefinition>> _load() async {
    if (_skills != null) return _skills!;
    final raw = await _storage.read(key: _storageKey);
    if (raw == null || raw.isEmpty) {
      _skills = <AVSkillDefinition>[];
      return _skills!;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) throw const FormatException('Invalid skill cache');
      final loaded = <AVSkillDefinition>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final skill = AVSkillDefinition.fromJson(
            Map<String, Object?>.from(item),
          );
          skill.validateForStorage();
          if (!skill.isExpired) loaded.add(skill);
        } catch (_) {
          continue;
        }
      }
      _skills = loaded;
    } on FormatException {
      _skills = <AVSkillDefinition>[];
    }
    return _skills!;
  }

  @override
  Future<AVSkillDefinition?> findMatch(String input) async {
    final alias = AVSkillDefinition.normalizeAlias(input);
    if (alias.isEmpty) return null;
    for (final skill in await _load()) {
      if (!skill.isExpired &&
          skill.aliases.any(
            (candidate) => AVSkillDefinition.normalizeAlias(candidate) == alias,
          )) {
        return skill;
      }
    }
    return null;
  }

  @override
  Future<void> save(AVSkillDefinition skill) async {
    skill.validateForStorage();
    final skills = await _load();
    final updated = skills.where((item) => item.id != skill.id).toList()
      ..removeWhere((item) => item.aliases.any((existing) => skill.aliases.any(
          (incoming) =>
              AVSkillDefinition.normalizeAlias(existing) ==
              AVSkillDefinition.normalizeAlias(incoming))))
      ..add(skill);
    if (updated.length > _maxSkills) {
      updated.removeRange(0, updated.length - _maxSkills);
    }
    await _storage.write(
      key: _storageKey,
      value: AVSkillDefinition.encodeList(updated),
    );
    _skills = updated;
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _storageKey);
    _skills = <AVSkillDefinition>[];
  }
}

class InMemoryAVSkillCache implements AVSkillCache {
  final List<AVSkillDefinition> _skills = [];

  @override
  Future<AVSkillDefinition?> findMatch(String input) async {
    final alias = AVSkillDefinition.normalizeAlias(input);
    for (final skill in _skills) {
      if (!skill.isExpired &&
          skill.aliases.any(
            (candidate) => AVSkillDefinition.normalizeAlias(candidate) == alias,
          )) {
        return skill;
      }
    }
    return null;
  }

  @override
  Future<void> save(AVSkillDefinition skill) async {
    skill.validateForStorage();
    _skills.removeWhere((item) =>
        item.id == skill.id ||
        item.aliases.any((existing) => skill.aliases.any((incoming) =>
            AVSkillDefinition.normalizeAlias(existing) ==
            AVSkillDefinition.normalizeAlias(incoming))));
    _skills.add(skill);
  }

  @override
  Future<void> clear() async => _skills.clear();
}
