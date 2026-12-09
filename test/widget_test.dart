import 'package:app402/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('tema gelap bisa dirender', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(body: Center(child: Text('402Company'))),
      ),
    );
    expect(find.text('402Company'), findsOneWidget);
  });

  testWidgets('tema terang bisa dirender', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: Center(child: Text('OK'))),
      ),
    );
    expect(find.text('OK'), findsOneWidget);
  });
}
