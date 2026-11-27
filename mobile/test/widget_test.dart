import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:laparbet/features/auth/screens/login_screen.dart';
import 'package:laparbet/features/auth/screens/register_screen.dart';
import 'package:laparbet/features/auth/screens/role_screen.dart';
import 'package:laparbet/features/auth/user_role.dart';

void main() {
  testWidgets('Role screen offers seller and customer', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: RoleScreen(onAuthenticated: (_) {})),
    );
    await tester.pump(const Duration(seconds: 2));

    expect(find.text('PENJUAL'), findsOneWidget);
    expect(find.text('PELANGGAN'), findsOneWidget);
  });

  testWidgets('Login form validates empty fields', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onAuthenticated: (_) {})),
    );
    await tester.pump(const Duration(seconds: 2));

    expect(find.byType(TextFormField), findsNWidgets(2));

    await tester.tap(find.text('Masuk').last);
    await tester.pump();

    expect(find.text('Email wajib diisi.'), findsOneWidget);
    expect(find.text('Password wajib diisi.'), findsOneWidget);
  });

  testWidgets('Customer register validates mismatched password', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RegisterScreen(
          role: UserRole.customer,
          onAuthenticated: (_) {},
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));

    expect(find.byType(TextFormField), findsNWidgets(4));

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(2), 'password123');
    await tester.enterText(fields.at(3), 'beda12345');
    await tester.ensureVisible(find.text('Buat Akun'));
    await tester.tap(find.text('Buat Akun'));
    await tester.pump();

    expect(find.text('Konfirmasi password tidak sama.'), findsOneWidget);
  });
}
