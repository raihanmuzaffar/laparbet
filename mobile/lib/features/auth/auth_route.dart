import 'package:flutter/material.dart';

/// Transisi antar layar autentikasi: fade + geser horizontal tipis.
/// Logo yang dibungkus Hero 'brand-logo' ikut meluncur di antara layar.
Route<T> authRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 520),
    reverseTransitionDuration: const Duration(milliseconds: 380),
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.05, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

typedef AuthenticatedCallback = void Function(Map<String, dynamic> user);

/// Layar yang berhasil login/daftar memanggil ini: tutup semua layar
/// autentikasi lalu serahkan user ke AuthGate.
void finishAuth(
  BuildContext context,
  AuthenticatedCallback onAuthenticated,
  Map<String, dynamic> user,
) {
  Navigator.of(context).popUntil((route) => route.isFirst);
  onAuthenticated(user);
}
