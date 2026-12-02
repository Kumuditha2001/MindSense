import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindsense_burnout/main.dart';

void main() {
  testWidgets('App basic smoke test', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MindSenseApp());
    await tester.pump();
    expect(find.byType(MindSenseApp), findsOneWidget);
  });
}
