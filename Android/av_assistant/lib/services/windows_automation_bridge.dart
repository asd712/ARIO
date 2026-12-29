import 'package:flutter/services.dart';

class WindowsAutomationBridge {
  static const MethodChannel _channel = MethodChannel('av/windows_automation');

  static Future<Map<String, dynamic>> inspectForegroundWindow() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'inspectForegroundWindow',
    );
    return result ?? <String, dynamic>{};
  }
}
