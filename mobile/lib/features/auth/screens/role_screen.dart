import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/cat_logo.dart';
import '../../../core/widgets/reveal.dart';
import '../auth_route.dart';
import '../user_role.dart';
import '../widgets/auth_bits.dart';
import '../widgets/auth_scaffold.dart';
import 'login_screen.dart';
import 'register_screen.dart';
import '../../courier/screens/courier_onboarding_screen.dart';

/// Memilih peran sebelum mendaftar. Dua pilihan ditampilkan sebagai kartu
/// yang menjelaskan apa yang bisa dilakukan tiap peran.
class RoleScreen extends StatelessWidget {
  const RoleScreen({super.key, required this.onAuthenticated});

  final AuthenticatedCallback onAuthenticated;

  void _pick(BuildContext context, UserRole role) {
    if (role == UserRole.courier) {
      Navigator.of(context).push(
        authRoute(CourierOnboardingScreen(onAuthenticated: onAuthenticated)),
      );
      return;
    }
    Navigator.of(context).push(
      authRoute(RegisterScreen(role: role, onAuthenticated: onAuthenticated)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          const Align(
            alignment: Alignment.centerLeft,
            child: Hero(tag: 'brand-logo', child: CatLogo(size: 64)),
          ),
          const SizedBox(height: 26),
          const Reveal(
            delay: Duration(milliseconds: 120),
            child: Text(
              'Kamu mau pakai LAPARBET sebagai apa?',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                height: 1.15,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Reveal(
            delay: const Duration(milliseconds: 200),
            child: Text(
              'Peran ini menentukan tampilan aplikasi yang kamu dapat.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: 13.5,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 28),
          Reveal(
            delay: const Duration(milliseconds: 300),
            child: _RoleCard(
              icon: Icons.restaurant_menu_rounded,
              color: authCustomerGreen,
              title: 'Pelanggan',
              body: 'Cari menu, pesan, dan pantau pesananmu sampai tiba.',
              onTap: () => _pick(context, UserRole.customer),
            ),
          ),
          const SizedBox(height: 14),
          Reveal(
            delay: const Duration(milliseconds: 390),
            child: _RoleCard(
              icon: Icons.storefront_rounded,
              color: authSellerBlue,
              title: 'Penjual',
              body: 'Terima pesanan, atur menu dan stok, lihat pendapatan.',
              onTap: () => _pick(context, UserRole.seller),
            ),
          ),
          const SizedBox(height: 14),
          Reveal(
            delay: const Duration(milliseconds: 450),
            child: _RoleCard(
              icon: Icons.delivery_dining_rounded,
              color: authCustomerGreen,
              title: 'Kurir',
              body:
                  'Daftar melalui undangan toko dan antar pesanan dengan aman.',
              onTap: () => _pick(context, UserRole.courier),
            ),
          ),
          const Spacer(),
          Reveal(
            delay: const Duration(milliseconds: 480),
            child: AuthFooterLink(
              prompt: 'Sudah punya akun?',
              action: 'Masuk',
              onTap: () => Navigator.of(
                context,
              ).push(authRoute(LoginScreen(onAuthenticated: onAuthenticated))),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleCard extends StatefulWidget {
  const _RoleCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  State<_RoleCard> createState() => _RoleCardState();
}

class _RoleCardState extends State<_RoleCard> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${widget.title}. ${widget.body}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? 0.975 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cream,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: widget.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(widget.icon, color: widget.color, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: const TextStyle(
                          color: ink,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        widget.body,
                        style: const TextStyle(
                          color: muted,
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right_rounded, color: muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
