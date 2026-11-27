import 'package:flutter/material.dart';

import '../../app/main_shell.dart';
import '../../services/api_client.dart';
import '../../services/cart_badge_store.dart';
import '../../services/profile_store.dart';
import '../address/address_store.dart';
import '../seller/screens/seller_dashboard_screen.dart';
import 'screens/intro_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  Map<String, dynamic>? _user;
  bool _checkingSession = true;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      final token = await ApiClient.instance.readToken();

      if (token != null && token.isNotEmpty) {
        final user = await ApiClient.instance.me().timeout(
          const Duration(seconds: 8),
        );

        _user = await ProfileStore.instance.applyTo(user);
      }
    } on ApiException catch (error) {
      // Token ditolak server: hapus. Galat lain (mis. server mati) tidak
      // boleh membuat pengguna keluar dari sesinya.
      if (error.statusCode == 401) {
        await ApiClient.instance.clearToken();
        await AddressStore.instance.clear();
      }
    } catch (_) {
      // Tanpa koneksi: lanjut ke layar awal.
    } finally {
      if (mounted) {
        setState(() => _checkingSession = false);
      }
    }
  }

  Future<void> _onAuthenticated(Map<String, dynamic> user) async {
    final merged = await ProfileStore.instance.applyTo(user);

    if (mounted) {
      setState(() => _user = merged);
    }
  }

  Future<void> _logout() async {
    try {
      await ApiClient.instance.logout();
    } catch (_) {
      await ApiClient.instance.clearToken();
    }

    CartBadgeStore.instance.reset();
    await AddressStore.instance.clear();

    if (mounted) {
      setState(() => _user = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final roles = _user?['roles_list'];
    final isSeller = roles is List && roles.contains('restaurant');

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOut,
      child: _user != null
          ? isSeller
                ? SellerDashboardScreen(
                    key: const ValueKey('seller'),
                    onLogout: _logout,
                  )
                : MainShell(
                    key: const ValueKey('home'),
                    user: _user!,
                    onLogout: _logout,
                  )
          : IntroScreen(
              key: const ValueKey('intro'),
              ready: !_checkingSession,
              onAuthenticated: _onAuthenticated,
            ),
    );
  }
}
