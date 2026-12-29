import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:av_assistant/main.dart';

void main() {
  testWidgets('AV assistant chat interface renders', (tester) async {
    await tester.pumpWidget(const AVAssistantApp());
    expect(find.text('AV'), findsWidgets);
    expect(find.byType(TextField), findsOneWidget);
  });
}
