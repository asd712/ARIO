import 'dart:convert';

import 'av_skill_cache.dart';
import 'av_skill_definition.dart';

/// Provider-neutral contract. Implementations may call a hosted or local model,
/// but must return a structured skill proposal, never executable code.
abstract interface class AVSkillLearningProvider {
  Future<Map<String, Object?>?> proposeSkill(String utterance);
}

/// Validates model output against the app's allowlist before persisting it.
/// This class intentionally does not execute code, shell commands, or scripts.
class AVSkillLearningService {
  const AVSkillLearningService({
    required AVSkillLearningProvider provider,
    required AVSkillCache cache,
  })  : _provider = provider,
        _cache = cache;

  final AVSkillLearningProvider _provider;
  final AVSkillCache _cache;

  Future<AVSkillDefinition?> learn(String utterance) async {
    final input = utterance.trim();
    if (input.isEmpty || input.length > 500) return null;

    final proposal = await _provider.proposeSkill(input);
    if (proposal == null) return null;

    try {
      final skill = AVSkillDefinition.fromJson(proposal);
      skill.validateForStorage();
      if (skill.isExpired) return null;

      // A model may only propose an alias that matches the request it received.
      // This prevents unrelated or broad aliases from being silently installed.
      final requested = AVSkillDefinition.normalizeAlias(input);
      final aliases = skill.aliases
          .map(AVSkillDefinition.normalizeAlias)
          .where((alias) => alias == requested)
          .toList();
      if (aliases.isEmpty) return null;

      final safeSkill = AVSkillDefinition(
        id: skill.id,
        aliases: aliases,
        intentKind: skill.intentKind,
        appKey: skill.appKey,
        version: skill.version,
        createdAt: DateTime.now().toUtc(),
        expiresAt: skill.expiresAt?.toUtc(),
        validated: true,
      );
      safeSkill.validateForStorage();
      await _cache.save(safeSkill);
      return safeSkill;
    } on Object {
      return null;
    }
  }

  /// Strict JSON entry point for providers that return serialized content.
  Future<AVSkillDefinition?> learnFromJson(
    String utterance,
    String response,
  ) async {
    if (response.length > 8192) return null;
    try {
      final decoded = jsonDecode(response);
      if (decoded is! Map) return null;
      return await learnWithProposal(
        utterance,
        Map<String, Object?>.from(decoded),
      );
    } on FormatException {
      return null;
    }
  }

  Future<AVSkillDefinition?> learnWithProposal(
    String utterance,
    Map<String, Object?> proposal,
  ) async {
    final provider = _SingleProposalProvider(proposal);
    return AVSkillLearningService(provider: provider, cache: _cache)
        .learn(utterance);
  }
}

class _SingleProposalProvider implements AVSkillLearningProvider {
  const _SingleProposalProvider(this.proposal);

  final Map<String, Object?> proposal;

  @override
  Future<Map<String, Object?>?> proposeSkill(String utterance) async =>
      proposal;
}
