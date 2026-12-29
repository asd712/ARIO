import 'dart:io';

import 'package:flutter/services.dart';

import 'windows_voice_bridge.dart';

class VoiceBridge {
  static const MethodChannel _methods = MethodChannel('av/voice');
  static const EventChannel _events = EventChannel('av/voice_events');

  static Stream<Map<String, dynamic>> get events => Platform.isWindows
      ? WindowsVoiceBridge.events
      : _events
          .receiveBroadcastStream()
          .map((event) => Map<String, dynamic>.from(event as Map));

  static Future<void> initialize() => Platform.isWindows
      ? WindowsVoiceBridge.initialize()
      : _methods.invokeMethod<void>('initialize');

  static Future<bool> canListenOffline() async {
    if (Platform.isWindows) {
      return await WindowsVoiceBridge.canListenOffline();
    }
    return await _methods.invokeMethod<bool>('canListenOffline') ?? false;
  }

  static Future<void> startListening() => Platform.isWindows
      ? WindowsVoiceBridge.startListening()
      : _methods.invokeMethod<void>('startListening');

  static Future<void> stopListening() => Platform.isWindows
      ? WindowsVoiceBridge.stopListening()
      : _methods.invokeMethod<void>('stopListening');

  static Future<bool> speak(String text) async {
    final normalizedText = text.trim();
    if (normalizedText.isEmpty) return false;
    if (Platform.isWindows) {
      return await WindowsVoiceBridge.speak(normalizedText);
    }
    return await _methods.invokeMethod<bool>(
          'speak',
          <String, Object?>{'text': normalizedText},
        ) ??
        false;
  }

  static Future<bool> openTtsSettings() async {
    if (Platform.isWindows) {
      return await WindowsVoiceBridge.openTtsSettings();
    }
    return await _methods.invokeMethod<bool>('openTtsSettings') ?? false;
  }

  static Future<Map<String, dynamic>> getTtsStatus() async {
    if (Platform.isWindows) {
      return await WindowsVoiceBridge.getTtsStatus();
    }
    return await _methods.invokeMapMethod<String, dynamic>('getTtsStatus') ??
        {};
  }

  static Future<void> stopSpeaking() => Platform.isWindows
      ? WindowsVoiceBridge.stopSpeaking()
      : _methods.invokeMethod<void>('stopSpeaking');

  static Future<Map<String, int>> getStorageStats() async {
    if (Platform.isWindows) return <String, int>{};
    final result =
        await _methods.invokeMapMethod<String, dynamic>('getStorageStats') ??
            {};
    return result.map((key, value) => MapEntry(key, (value as num).toInt()));
  }

  static Future<List<Map<String, dynamic>>> scanStorage() async {
    if (Platform.isWindows) return <Map<String, dynamic>>[];
    final result = await _methods.invokeMethod<List<dynamic>>('scanStorage');
    return result
            ?.map((item) => Map<String, dynamic>.from(item as Map))
            .toList() ??
        [];
  }

  static Future<Map<String, dynamic>> findDuplicateMedia(
    List<Map<String, dynamic>> files,
  ) async {
    if (Platform.isWindows) return <String, dynamic>{};
    return await _methods.invokeMapMethod<String, dynamic>(
          'findDuplicateMedia',
          <String, Object?>{'files': files},
        ) ??
        {};
  }

  static Future<int> deleteMediaFiles(List<String> uris) async {
    if (Platform.isWindows) return 0;
    return await _methods.invokeMethod<int>(
          'deleteMediaFiles',
          <String, Object?>{'uris': uris},
        ) ??
        0;
  }

  static Future<bool> openMediaFile(String uri) async {
    if (Platform.isWindows) return false;
    return await _methods.invokeMethod<bool>(
          'openMediaFile',
          <String, Object?>{'uri': uri},
        ) ??
        false;
  }

  static Future<bool> launchApp(String appKey) async {
    if (Platform.isWindows) return false;
    return await _methods.invokeMethod<bool>(
          'launchApp',
          <String, Object?>{'appKey': appKey},
        ) ??
        false;
  }

  static Future<List<Map<String, dynamic>>?> pickDownloadsFolder() async {
    if (Platform.isWindows) return null;
    final result =
        await _methods.invokeMethod<List<dynamic>>('pickDownloadsFolder');
    return result
        ?.map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  static Future<List<Map<String, dynamic>>> listPickedFiles() async {
    if (Platform.isWindows) return <Map<String, dynamic>>[];
    final result =
        await _methods.invokeMethod<List<dynamic>>('listPickedFiles');
    return result
            ?.map((item) => Map<String, dynamic>.from(item as Map))
            .toList() ??
        [];
  }

  static Future<int> deletePickedFiles(List<String> uris) async {
    if (Platform.isWindows) return 0;
    return await _methods.invokeMethod<int>(
          'deletePickedFiles',
          <String, Object?>{'uris': uris},
        ) ??
        0;
  }
}
