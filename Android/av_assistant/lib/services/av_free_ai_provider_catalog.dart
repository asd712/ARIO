import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'av_ai_provider_manager.dart';
import 'av_openai_compatible_provider.dart';

abstract interface class AVProviderSecretStore {
  Future<String?> read(String providerId);
  Future<void> write(String providerId, String apiKey);
  Future<void> delete(String providerId);
}

class AVFlutterSecureProviderSecretStore implements AVProviderSecretStore {
  AVFlutterSecureProviderSecretStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  String _key(String providerId) => 'av.ai.provider.$providerId.api_key';

  @override
  Future<String?> read(String providerId) =>
      _storage.read(key: _key(providerId));

  @override
  Future<void> write(String providerId, String apiKey) async {
    final value = apiKey.trim();
    if (value.isEmpty) {
      await delete(providerId);
      return;
    }
    await _storage.write(key: _key(providerId), value: value);
  }

  @override
  Future<void> delete(String providerId) =>
      _storage.delete(key: _key(providerId));
}

/// Creates an ordered pool of free-tier providers. Each key is optional and
/// loaded only when that provider is attempted; missing keys trigger failover.
class AVFreeAIProviderCatalog {
  AVFreeAIProviderCatalog({
    required AVProviderSecretStore secrets,
    this.geminiModel = 'gemini-3.6-flash',
    this.groqModel = 'openai/gpt-oss-20b',
    this.openRouterModel = 'openrouter/free',
    AVHttpTransport? transport,
  })  : _secrets = secrets,
        _transport = transport;

  final AVProviderSecretStore _secrets;
  final AVHttpTransport? _transport;
  final String geminiModel;
  final String groqModel;
  final String openRouterModel;

  List<AVAIProvider> buildProviders() => [
        _provider(
          id: 'gemini',
          endpoint: Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions',
          ),
          model: geminiModel,
        ),
        _provider(
          id: 'groq',
          endpoint:
              Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
          model: groqModel,
        ),
        _provider(
          id: 'openrouter',
          endpoint: Uri.parse('https://openrouter.ai/api/v1/chat/completions'),
          model: openRouterModel,
        ),
      ];

  AVOpenAICompatibleProvider _provider({
    required String id,
    required Uri endpoint,
    required String model,
  }) =>
      AVOpenAICompatibleProvider(
        id: id,
        endpoint: endpoint,
        model: model,
        loadApiKey: () => _secrets.read(id),
        transport: _transport,
      );
}
