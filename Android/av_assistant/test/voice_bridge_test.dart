import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:av_assistant/services/voice_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final channel = MethodChannel(Platform.isWindows ? 'av/windows_voice' : 'av/voice');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('speak forwards text and returns native success', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'speak');
      expect(call.arguments, {'text': 'سلام'});
      return true;
    });

    expect(await VoiceBridge.speak('سلام'), isTrue);
  });

  test('speak preserves native failure', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => false);

    expect(await VoiceBridge.speak('آزمایش'), isFalse);
  });

  test('speak treats a null native response as unavailable', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);

    expect(await VoiceBridge.speak('آزمایش'), isFalse);
  });

  test('speak trims surrounding whitespace before sending text', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      expect(call.arguments, {'text': 'سلام'});
      return true;
    });

    expect(await VoiceBridge.speak('  سلام  \n'), isTrue);
  });

  test('speak rejects blank text without calling the platform', () async {
    var invoked = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      invoked = true;
      return true;
    });

    expect(await VoiceBridge.speak('  \n\t  '), isFalse);
    expect(invoked, isFalse);
  });

  test('stopSpeaking forwards stop request to Android', () async {
    var invoked = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'stopSpeaking');
      invoked = true;
      return null;
    });

    await VoiceBridge.stopSpeaking();
    expect(invoked, isTrue);
  });
}
