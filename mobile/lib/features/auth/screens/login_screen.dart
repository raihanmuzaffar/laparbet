import 'package:flutter/material.dart';

import '../../../core/widgets/cat_logo.dart';
import '../../../core/widgets/reveal.dart';
import '../../../services/api_client.dart';
import '../auth_route.dart';
import '../widgets/auth_bits.dart';
import '../widgets/auth_button.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/auth_text_field.dart';
import 'role_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onAuthenticated, this.afterLogin});

  final AuthenticatedCallback onAuthenticated;
  final Future<String?> Function(Map<String, dynamic> user)? afterLogin;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _remember = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final user = await ApiClient.instance.login(
        email: _email.text.trim(),
        password: _password.text,
        remember: _remember,
      );
      if (widget.afterLogin != null) {
        final error = await widget.afterLogin!(user);
        if (error != null) {
          if (mounted) setState(() => _error = error);
          return;
        }
      }
      if (mounted) finishAuth(context, widget.onAuthenticated, user);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Tidak dapat terhubung ke server. Periksa koneksi API.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: Hero(tag: 'brand-logo', child: CatLogo(size: 76)),
          ),
          const SizedBox(height: 14),
          const Reveal(
            delay: Duration(milliseconds: 120),
            child: Text(
              'Masuk',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
          ),
          const SizedBox(height: 26),
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Reveal(
                  delay: const Duration(milliseconds: 200),
                  child: AuthTextField(
                    label: 'Email',
                    hint: 'Masukkan email Anda',
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.username],
                    validator: (value) {
                      final v = value?.trim() ?? '';
                      if (v.isEmpty) return 'Email wajib diisi.';
                      if (!isValidEmail(v)) {
                        return 'Masukkan alamat email yang valid.';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Reveal(
                  delay: const Duration(milliseconds: 270),
                  child: AuthTextField(
                    label: 'Password',
                    hint: 'Masukkan password Anda',
                    controller: _password,
                    password: true,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => _submit(),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Password wajib diisi.';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Reveal(
            delay: const Duration(milliseconds: 340),
            child: Row(
              children: [
                _RememberMe(
                  value: _remember,
                  onChanged: (v) => setState(() => _remember = v),
                ),
                const Spacer(),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => showAuthNotice(
                    context,
                    'Pemulihan password belum tersedia di versi ini.',
                  ),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      'Lupa password?',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        decoration: TextDecoration.underline,
                        decorationColor: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          AuthErrorBanner(message: _error),
          const SizedBox(height: 22),
          Reveal(
            delay: const Duration(milliseconds: 410),
            child: AuthButton(
              label: 'Masuk',
              loading: _loading,
              onPressed: _submit,
            ),
          ),
          const Spacer(),
          const SizedBox(height: 24),
          Reveal(
            delay: const Duration(milliseconds: 480),
            child: AuthFooterLink(
              prompt: 'Belum punya akun?',
              action: 'Daftar',
              onTap: () => Navigator.of(context).pushAndRemoveUntil(
                authRoute(
                  RoleScreen(onAuthenticated: widget.onAuthenticated),
                ),
                (route) => route.isFirst,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

bool isValidEmail(String value) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);

class _RememberMe extends StatelessWidget {
  const _RememberMe({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: value,
      label: 'Ingat saya',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 17,
                height: 17,
                decoration: BoxDecoration(
                  color: value ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: AnimatedScale(
                  scale: value ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutBack,
                  child: const Icon(
                    Icons.check_rounded,
                    size: 13,
                    color: Color(0xFF8F1117),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Ingat saya',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
