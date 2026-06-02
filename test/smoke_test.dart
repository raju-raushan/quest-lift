import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest_lift/dashboard.dart';

void main() {
  testWidgets('Smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: MainNavigationWrapper()));
    // ProfileScreen needs ProviderScope
    // await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: ProfileScreen())));
  });
}
