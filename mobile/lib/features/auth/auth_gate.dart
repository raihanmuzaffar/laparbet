import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../services/api_client.dart';
import '../home/screens/home_screen.dart';
import 'screens/login_screen.dart';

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
        _user = await ApiClient.instance.me();
      }
    } catch (_) {
      await ApiClient.instance.clearToken();
    } finally {
      if (mounted) setState(() => _checkingSession = false);
    }
  }

  void _onLoggedIn(Map<String, dynamic> user) {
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
    if (_checkingSession) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: burgundy)),
      );
    }

    if (_user != null) {
      return HomeScreen(user: _user!, onLogout: _logout);
    }

    return LoginScreen(onLoggedIn: _onLoggedIn);
  }
}
