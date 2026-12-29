import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'av_ai_provider_manager.dart';

typedef AVApiKeyLoader = FutureOr<String?> Function();
typedef AVHttpTransport = Future<AVHttpResponse> Function(
  Uri uri,
  Map<String, String> headers,
  String body,
);

class AVHttpResponse {
  const AVHttpResponse(this.statusCode, this.body);

  final int statusCode;
  final String body;
}

/// OpenAI-compatible chat-completions adapter. Credentials are injected at
/// runtime and are never stored in this class or embedded in application code.
class AVOpenAICompatibleProvider implements AVAIProvider {
  AVOpenAICompatibleProvider({
    required this.id,
    required this.endpoint,
    required this.model,
    required this.loadApiKey,
    AVHttpTransport? transport,
    this.requestTimeout = const Duration(seconds: 20),
  }) : _transport = transport ?? _ioTransport;

  @override
  final String id;
  final Uri endpoint;
  final String model;
  final AVApiKeyLoader loadApiKey;
  final Duration requestTimeout;
  final AVHttpTransport _transport;

  @override
  Future<String?> generate(String prompt) async {
    final input = prompt.trim();
    if (input.isEmpty) return null;
    if (endpoint.host.isEmpty ||
        !(endpoint.scheme == 'https' ||
            (endpoint.scheme == 'http' && _isLoopback(endpoint.host)))) {
      throw const AVAIProviderException(AVAIProviderFailureKind.invalid);
    }
    if (model.trim().isEmpty) {
      throw const AVAIProviderException(AVAIProviderFailureKind.invalid);
    }

    final key = (await loadApiKey())?.trim();
    if (key == null || key.isEmpty) {
      throw const AVAIProviderException(AVAIProviderFailureKind.unauthorized);
    }

    final payload = jsonEncode({
      'model': model,
      'messages': [
        {'role': 'user', 'content': input},
      ],
    });

    late final AVHttpResponse response;
    try {
      response = await _transport(
        endpoint,
        {
          HttpHeaders.authorizationHeader: 'Bearer $key',
          HttpHeaders.contentTypeHeader: 'application/json',
          HttpHeaders.acceptHeader: 'application/json',
        },
        payload,
      ).timeout(requestTimeout);
    } on TimeoutException {
      rethrow;
    } on SocketException {
      throw const AVAIProviderException(AVAIProviderFailureKind.unavailable);
    } on AVAIProviderException {
      rethrow;
    } on Object {
      throw const AVAIProviderException(AVAIProviderFailureKind.unavailable);
    }

    if (response.statusCode == 429) {
      throw AVAIProviderException(
        AVAIProviderFailureKind.rateLimited,
        retryAfter: _retryAfter(response.body),
      );
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const AVAIProviderException(AVAIProviderFailureKind.unauthorized);
    }
    if (response.statusCode == 400 ||
        response.statusCode == 404 ||
        response.statusCode == 422) {
      throw const AVAIProviderException(AVAIProviderFailureKind.invalid);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const AVAIProviderException(AVAIProviderFailureKind.unavailable);
    }

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid response object');
      }
      final choices = decoded['choices'];
      if (choices is! List ||
          choices.isEmpty ||
          choices.first is! Map<String, dynamic>) {
        throw const FormatException('Missing choices');
      }
      final message = (choices.first as Map<String, dynamic>)['message'];
      if (message is! Map<String, dynamic>) {
        throw const FormatException('Missing message');
      }
      final content = message['content'];
      if (content is String) {
        return content.trim().isEmpty ? null : content.trim();
      }
      if (content is List) {
        final text = content
            .whereType<Map>()
            .where((part) => part['type'] == 'text' && part['text'] is String)
            .map((part) => part['text'] as String)
            .join();
        return text.trim().isEmpty ? null : text.trim();
      }
      throw const FormatException('Unsupported message content');
    } on FormatException {
      throw const AVAIProviderException(AVAIProviderFailureKind.invalid);
    }
  }

  static bool _isLoopback(String host) =>
      host == 'localhost' || host == '127.0.0.1' || host == '::1';

  static Duration? _retryAfter(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final value = decoded['retry_after'] ?? decoded['retryAfter'];
        if (value is num && value > 0) {
          return Duration(seconds: value.round());
        }
        if (value is String) {
          final seconds = int.tryParse(value);
          if (seconds != null && seconds > 0) {
            return Duration(seconds: seconds);
          }
        }
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  static Future<AVHttpResponse> _ioTransport(
    Uri uri,
    Map<String, String> headers,
    String body,
  ) async {
    final client = HttpClient();
    try {
      final request = await client.postUrl(uri);
      headers.forEach(request.headers.set);
      request.write(body);
      final response = await request.close();
      final responseBody = await utf8.decoder.bind(response).join();
      return AVHttpResponse(response.statusCode, responseBody);
    } finally {
      client.close(force: true);
    }
  }
}
