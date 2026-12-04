import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindsense_burnout/main.dart';

void main() {
  testWidgets('App starts without crashing', (WidgetTester tester) async {
    await tester.pumpWidget(MindSenseApp());
    await tester.pump();
    expect(find.byType(MaterialApp), findsWidgets);
  });
}

