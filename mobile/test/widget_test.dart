import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:laparbet/features/auth/screens/login_screen.dart';

void main() {
  testWidgets('Login screen renders its main controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(MaterialApp(home: LoginScreen(onLoggedIn: (_) {})));

    expect(find.text('Masuk ke akun Anda'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Masuk'), findsOneWidget);
  });

  testWidgets('Login form validates empty fields', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: LoginScreen(onLoggedIn: (_) {})));

    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();

    expect(find.text('Email wajib diisi.'), findsOneWidget);
    expect(find.text('Password wajib diisi.'), findsOneWidget);
  });
}
