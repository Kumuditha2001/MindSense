import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindsense/main.dart';

void main() {
  testWidgets('Merged app starts without crashing', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MindSenseApp());
    await tester.pump();

    expect(find.byType(MaterialApp), findsWidgets);
  });
}