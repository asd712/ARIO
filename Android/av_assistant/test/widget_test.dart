import 'package:flutter_test/flutter_test.dart';
import 'package:av_assistant/main_core.dart';

void main() {
  testWidgets('AV core assistant screen renders', (tester) async {
    await tester.pumpWidget(const AVCoreApp());
    expect(find.byType(AVAssistantHome), findsOneWidget);
  });
}
