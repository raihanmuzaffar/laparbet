import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/reveal.dart';
import '../../../services/api_client.dart';
import '../auth_route.dart';
import '../user_role.dart';
import '../widgets/auth_bits.dart';
import '../widgets/auth_button.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/auth_text_field.dart';
import 'login_screen.dart';

/// Layar daftar. Isian menyesuaikan peran: penjual (nama depan/belakang)
/// atau pelanggan (email mahasiswa + nomor ponsel).
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    super.key,
    required this.role,
    required this.onAuthenticated,
  });

  final UserRole role;
  final AuthenticatedCallback onAuthenticated;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _loading = false;
  String? _error;

  bool get _isSeller => widget.role == UserRole.seller;

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String? _required(String? value, String message) =>
      (value == null || value.trim().isEmpty) ? message : null;

  String? _validateEmail(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Email wajib diisi.';
    if (!isValidEmail(v)) return 'Masukkan alamat email yang valid.';
    return null;
  }

  String? _validatePhone(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'[\s\-()]'), '');
    if (digits.isEmpty) return 'Nomor ponsel wajib diisi.';
    if (!RegExp(r'^\+?\d{9,15}$').hasMatch(digits)) {
      return 'Masukkan nomor ponsel yang valid.';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Password wajib diisi.';
    if (value.length < 8) return 'Password minimal 8 karakter.';
    return null;
  }

  String? _validateConfirm(String? value) {
    if (value == null || value.isEmpty) {
      return 'Konfirmasi password wajib diisi.';
    }
    if (value != _password.text) return 'Konfirmasi password tidak sama.';
    return null;
  }

  /// Server hanya meminta satu kolom `name`; untuk pelanggan (yang tidak
  /// mengisi nama) kita turunkan dari bagian depan email.
  String _nameFromEmail(String email) {
    final local = email.split('@').first;
    final words = local
        .split(RegExp(r'[._\-+0-9]+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
        .toList();
    final name = words.isEmpty ? 'Pelanggan' : words.join(' ');
    return name.length > 120 ? name.substring(0, 120) : name;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    if (_isSeller) {
      // Backend baru menyediakan pendaftaran pelanggan.
      showAuthNotice(
        context,
        'Pendaftaran penjual belum dibuka. Silakan daftar sebagai pelanggan.',
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final email = _email.text.trim();
      final user = await ApiClient.instance.register(
        name: _nameFromEmail(email),
        email: email,
        password: _password.text,
        passwordConfirmation: _confirm.text,
      );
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

  List<Widget> _fields() {
    final fields = <Widget>[
      if (_isSeller) ...[
        AuthTextField(
          label: 'Nama Depan',
          hint: 'Masukkan nama depan',
          controller: _firstName,
          autofillHints: const [AutofillHints.givenName],
          validator: (v) => _required(v, 'Nama depan wajib diisi.'),
        ),
        AuthTextField(
          label: 'Nama Belakang',
          hint: 'Masukkan nama belakang',
          controller: _lastName,
          autofillHints: const [AutofillHints.familyName],
          validator: (v) => _required(v, 'Nama belakang wajib diisi.'),
        ),
        AuthTextField(
          label: 'Email',
          hint: 'Masukkan email Anda',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          validator: _validateEmail,
        ),
      ] else ...[
        AuthTextField(
          label: 'Email Mahasiswa',
          hint: 'Masukkan email mahasiswa',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          validator: _validateEmail,
        ),
        AuthTextField(
          label: 'Nomor Ponsel',
          hint: 'Masukkan nomor ponsel',
          controller: _phone,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          validator: _validatePhone,
        ),
      ],
      AuthTextField(
        label: 'Password',
        hint: 'Minimal 8 karakter',
        controller: _password,
        password: true,
        autofillHints: const [AutofillHints.newPassword],
        validator: _validatePassword,
      ),
      AuthTextField(
        label: 'Konfirmasi Password',
        hint: 'Ulangi password Anda',
        controller: _confirm,
        password: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        validator: _validateConfirm,
      ),
    ];

    return [
      for (var i = 0; i < fields.length; i++) ...[
        if (i > 0) const SizedBox(height: 14),
        Reveal(
          delay: Duration(milliseconds: 200 + i * 65),
          child: fields[i],
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final fieldCount = _isSeller ? 5 : 4;
    final buttonDelay = Duration(milliseconds: 260 + fieldCount * 65);

    return AuthScaffold(
      trailing: RoleBadge(role: widget.role),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          const Reveal(
            child: Text(
              'Daftar',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
          ),
          const SizedBox(height: 6),
          const Reveal(
            delay: Duration(milliseconds: 80),
            child: Text(
              'Mari kita mulai',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 22),
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _fields(),
            ),
          ),
          AuthErrorBanner(message: _error),
          const SizedBox(height: 22),
          Reveal(
            delay: buttonDelay,
            child: AuthButton(
              label: _isSeller ? 'Lanjut' : 'Buat Akun',
              loading: _loading,
              onPressed: _submit,
            ),
          ),
          if (_isSeller) ...[
            const SizedBox(height: 16),
            Reveal(
              delay: buttonDelay + const Duration(milliseconds: 70),
              child: _SocialRow(
                onTap: () => showAuthNotice(
                  context,
                  'Daftar dengan Google atau Facebook belum tersedia.',
                ),
              ),
            ),
          ],
          const Spacer(),
          const SizedBox(height: 20),
          Reveal(
            delay: buttonDelay + const Duration(milliseconds: 120),
            child: AuthFooterLink(
              prompt: 'Sudah punya akun?',
              action: 'Masuk',
              onTap: () => Navigator.of(context).pushAndRemoveUntil(
                authRoute(
                  LoginScreen(onAuthenticated: widget.onAuthenticated),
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

class _SocialRow extends StatelessWidget {
  const _SocialRow({required this.onTap});

  final VoidCallback onTap;

  Widget _dot(String letter) {
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
      child: Text(
        letter,
        style: const TextStyle(
          color: authRed,
          fontSize: 14,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'Lanjutkan dengan',
            style: TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 10),
          _dot('G'),
          const SizedBox(width: 8),
          _dot('f'),
        ],
      ),
    );
  }
}
