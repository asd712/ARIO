import 'dart:async';

/// A provider supplies text only. Provider adapters must keep credentials in
/// platform secure storage or a trusted backend, never in the app source.
abstract interface class AVAIProvider {
  String get id;
  Future<String?> generate(String prompt);
}

enum AVAIProviderFailureKind { unavailable, rateLimited, unauthorized, invalid }

/// Adapters should throw this when they know the HTTP/API failure category.
class AVAIProviderException implements Exception {
  const AVAIProviderException(this.kind, {this.retryAfter});

  final AVAIProviderFailureKind kind;
  final Duration? retryAfter;
}

class AVAIProviderAttempt {
  const AVAIProviderAttempt(this.providerId, this.success, this.reason);

  final String providerId;
  final bool success;
  final String reason;
}

class AVAIResponse {
  const AVAIResponse({
    required this.text,
    required this.providerId,
    required this.attempts,
  });

  final String text;
  final String providerId;
  final List<AVAIProviderAttempt> attempts;
}

/// Sequential provider failover with per-provider timeout, an overall
/// deadline, and temporary cooldown for unavailable/rate-limited providers.
/// It never blocks the Flutter UI isolate.
class AVAIProviderManager {
  AVAIProviderManager({
    required List<AVAIProvider> providers,
    this.providerTimeout = const Duration(seconds: 8),
    this.requestTimeout = const Duration(seconds: 24),
    this.defaultCooldown = const Duration(minutes: 1),
    DateTime Function()? clock,
  })  : _providers = List.unmodifiable(providers),
        _clock = clock ?? DateTime.now;

  final List<AVAIProvider> _providers;
  final Duration providerTimeout;
  final Duration requestTimeout;
  final Duration defaultCooldown;
  final DateTime Function() _clock;
  final Map<String, DateTime> _cooldowns = {};

  Future<AVAIResponse?> generate(String prompt) async {
    final input = prompt.trim();
    if (input.isEmpty || _providers.isEmpty) return null;

    final started = _clock();
    final deadline = started.add(requestTimeout);
    final attempts = <AVAIProviderAttempt>[];

    for (final provider in _providers) {
      final now = _clock();
      if (!now.isBefore(deadline)) break;

      final cooldownUntil = _cooldowns[provider.id];
      if (cooldownUntil != null && now.isBefore(cooldownUntil)) {
        attempts.add(AVAIProviderAttempt(provider.id, false, 'cooldown'));
        continue;
      }
      _cooldowns.remove(provider.id);

      final remaining = deadline.difference(now);
      final timeout = remaining < providerTimeout ? remaining : providerTimeout;
      if (timeout <= Duration.zero) break;

      try {
        final result = await provider.generate(input).timeout(timeout);
        final text = result?.trim() ?? '';
        if (text.isNotEmpty) {
          attempts.add(AVAIProviderAttempt(provider.id, true, 'ok'));
          return AVAIResponse(
            text: text,
            providerId: provider.id,
            attempts: List.unmodifiable(attempts),
          );
        }
        attempts.add(AVAIProviderAttempt(provider.id, false, 'empty_response'));
      } on TimeoutException {
        _cooldowns[provider.id] = _clock().add(defaultCooldown);
        attempts.add(AVAIProviderAttempt(provider.id, false, 'timeout'));
      } on AVAIProviderException catch (error) {
        if (error.kind == AVAIProviderFailureKind.rateLimited ||
            error.kind == AVAIProviderFailureKind.unavailable) {
          _cooldowns[provider.id] =
              _clock().add(error.retryAfter ?? defaultCooldown);
        }
        attempts.add(AVAIProviderAttempt(
          provider.id,
          false,
          error.kind.name,
        ));
      } on Object {
        _cooldowns[provider.id] = _clock().add(defaultCooldown);
        attempts.add(AVAIProviderAttempt(provider.id, false, 'provider_error'));
      }
    }
    return null;
  }

  /// Allows settings changes or an explicit user retry to clear cooldowns.
  void resetCooldowns() => _cooldowns.clear();

  Map<String, DateTime> get cooldowns => Map.unmodifiable(_cooldowns);
}
