import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

class WindowsVoiceBridge {
  static const MethodChannel _methods = MethodChannel('av/windows_voice');
  static const EventChannel _eventChannel =
      EventChannel('av/windows_voice_events');

  static String _committedText = '';
  static String _partialText = '';

  static final Stream<Map<String, dynamic>> events = _eventChannel
      .receiveBroadcastStream()
      .asyncExpand(_translateEvent)
      .asBroadcastStream();

  static Future<void> initialize() => _methods.invokeMethod<void>('initialize');

  static Future<bool> canListenOffline() async =>
      await _methods.invokeMethod<bool>('canListenOffline') ?? false;

  static Future<void> startListening() =>
      _methods.invokeMethod<void>('startListening');

  static Future<void> stopListening() =>
      _methods.invokeMethod<void>('stopListening');

  static Future<bool> speak(String text) async {
    final normalized = text.trim();
    if (normalized.isEmpty) return false;
    return await _methods.invokeMethod<bool>(
          'speak',
          <String, Object?>{'text': normalized},
        ) ??
        false;
  }

  static Future<bool> openTtsSettings() async =>
      await _methods.invokeMethod<bool>('openTtsSettings') ?? false;

  static Future<Map<String, dynamic>> getTtsStatus() async =>
      await _methods.invokeMapMethod<String, dynamic>('getTtsStatus') ?? {};

  static Future<void> stopSpeaking() =>
      _methods.invokeMethod<void>('stopSpeaking');

  static Stream<Map<String, dynamic>> _translateEvent(dynamic raw) async* {
    final event = Map<String, dynamic>.from(raw as Map);
    final type = event['type']?.toString() ?? '';

    if (type == 'listening') {
      _committedText = '';
      _partialText = '';
      yield event;
      return;
    }

    if (type != 'asr_events' && type != 'asr_finished') {
      yield event;
      return;
    }

    final payload = event['payload']?.toString() ?? '';
    if (payload.isNotEmpty) {
      try {
        final decoded = jsonDecode(payload);
        if (decoded is List) {
          for (final rawItem in decoded) {
            if (rawItem is! Map) continue;
            final item = Map<String, dynamic>.from(rawItem);
            final itemType = item['type']?.toString();

            if (itemType == 'commit') {
              final committed = _joinWords(item['words']);
              _committedText = _joinText(_committedText, committed);
              _partialText = '';
            } else if (itemType == 'replace') {
              _committedText = _joinWords(item['words']);
              _partialText = '';
            } else if (itemType == 'partial') {
              final open = _joinWords(item['open']);
              final tail = _joinWords(item['tail']);
              _partialText = _joinText(open, tail);
            }
          }
        }
      } catch (_) {
        // Ignore malformed model events; the capture session can continue.
      }
    }

    if (type == 'asr_finished') {
      final finalText = _joinText(_committedText, _partialText).trim();
      _committedText = '';
      _partialText = '';
      if (finalText.isNotEmpty) {
        yield <String, dynamic>{'type': 'result', 'text': finalText};
      }
      return;
    }

    final currentText = _joinText(_committedText, _partialText).trim();
    if (currentText.isNotEmpty) {
      yield <String, dynamic>{'type': 'partial', 'text': currentText};
    }
  }

  static String _joinWords(dynamic rawWords) {
    if (rawWords is! List) return '';
    final buffer = StringBuffer();
    for (final rawWord in rawWords) {
      if (rawWord is! Map) continue;
      final word = Map<String, dynamic>.from(rawWord);
      final text = word['text']?.toString() ?? '';
      if (text.isEmpty) continue;
      if (buffer.isNotEmpty && word['join'] != true) {
        buffer.write(' ');
      }
      buffer.write(text);
    }
    return buffer.toString();
  }

  static String _joinText(String first, String second) {
    if (first.isEmpty) return second;
    if (second.isEmpty) return first;
    return '$first $second';
  }
}
