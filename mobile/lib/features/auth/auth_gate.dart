import 'package:flutter/material.dart';

import '../../services/api_client.dart';
import '../home/screens/home_screen.dart';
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
        _user = await ApiClient.instance.me().timeout(
          const Duration(seconds: 8),
        );
      }
    } on ApiException catch (error) {
      // Token ditolak server: hapus. Galat lain (mis. server mati) tidak
      // boleh membuat pengguna keluar dari sesinya.
      if (error.statusCode == 401) await ApiClient.instance.clearToken();
    } catch (_) {
      // Tanpa koneksi: lanjut ke layar awal.
    } finally {
      if (mounted) setState(() => _checkingSession = false);
    }
  }

  void _onAuthenticated(Map<String, dynamic> user) {
    setState(() => _user = user);
  }

  Future<void> _logout() async {
    try {
      await ApiClient.instance.logout();
    } catch (_) {
      await ApiClient.instance.clearToken();
    }
    if (mounted) setState(() => _user = null);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOut,
      child: _user != null
          ? HomeScreen(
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
