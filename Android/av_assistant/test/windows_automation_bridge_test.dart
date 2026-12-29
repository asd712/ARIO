import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:av_assistant/services/windows_automation_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('av/windows_automation');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('reads foreground app metadata and semantic controls', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'inspectForegroundWindow');
      return <String, Object?>{
        'processName': 'notepad.exe',
        'processId': 1234,
        'windowTitle': 'Untitled - Notepad',
        'automationAvailable': true,
        'controls': <Object?>[
          <String, Object?>{
            'name': 'Save',
            'automationId': 'SaveButton',
            'controlType': 'button',
            'enabled': true,
          },
        ],
      };
    });

    final result = await WindowsAutomationBridge.inspectForegroundWindow();

    expect(result['processName'], 'notepad.exe');
    expect(result['processId'], 1234);
    expect(result['automationAvailable'], isTrue);
    final controls = result['controls'] as List<dynamic>;
    expect(controls, hasLength(1));
    expect((controls.first as Map)['automationId'], 'SaveButton');
  });
}
