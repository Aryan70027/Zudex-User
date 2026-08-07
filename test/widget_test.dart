// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:zudex_user_app/features/auth/login_phone_page.dart';

void main() {
  testWidgets('Login phone page renders primary copy', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: LoginPhonePage()),
      ),
    );

    expect(find.text('Login to Zudex'), findsOneWidget);
    expect(find.text('Get OTP'), findsOneWidget);
  });
}
