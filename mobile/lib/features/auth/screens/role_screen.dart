import 'package:flutter/material.dart';

import '../../../core/widgets/cat_logo.dart';
import '../../../core/widgets/reveal.dart';
import '../auth_route.dart';
import '../user_role.dart';
import '../widgets/auth_bits.dart';
import '../widgets/auth_button.dart';
import '../widgets/auth_scaffold.dart';
import 'login_screen.dart';
import 'register_screen.dart';

/// Onboarding: pengguna memilih peran sebelum mendaftar.
class RoleScreen extends StatelessWidget {
  const RoleScreen({super.key, required this.onAuthenticated});

  final AuthenticatedCallback onAuthenticated;

  void _pick(BuildContext context, UserRole role) {
    Navigator.of(context).push(
      authRoute(RegisterScreen(role: role, onAuthenticated: onAuthenticated)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      showBack: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(flex: 2),
          const Center(
            child: Hero(tag: 'brand-logo', child: CatLogo(size: 104)),
          ),
          const SizedBox(height: 30),
          const Reveal(
            delay: Duration(milliseconds: 150),
            child: Text(
              'Pertama, kami ingin tahu\njenis pengguna seperti apa Anda?',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Reveal(
            delay: const Duration(milliseconds: 260),
            child: AuthButton(
              label: UserRole.seller.label,
              style: AuthButtonStyle.white,
              onPressed: () => _pick(context, UserRole.seller),
            ),
          ),
          const SizedBox(height: 12),
          Reveal(
            delay: const Duration(milliseconds: 340),
            child: AuthButton(
              label: UserRole.customer.label,
              style: AuthButtonStyle.white,
              onPressed: () => _pick(context, UserRole.customer),
            ),
          ),
          const SizedBox(height: 14),
          Reveal(
            delay: const Duration(milliseconds: 420),
            child: Text(
              'Pilih salah satu untuk melanjutkan',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.7),
                fontSize: 11.5,
              ),
            ),
          ),
          const Spacer(flex: 3),
          Reveal(
            delay: const Duration(milliseconds: 500),
            child: AuthFooterLink(
              prompt: 'Sudah punya akun?',
              action: 'Masuk',
              onTap: () => Navigator.of(context).push(
                authRoute(LoginScreen(onAuthenticated: onAuthenticated)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
