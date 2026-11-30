import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../services/api_client.dart';
import '../../auth/auth_route.dart';
import '../../auth/screens/login_screen.dart';
import '../../auth/widgets/auth_bits.dart';
import '../../auth/widgets/auth_button.dart';
import '../../auth/widgets/auth_scaffold.dart';
import '../../auth/widgets/auth_text_field.dart';

class CourierOnboardingScreen extends StatefulWidget {
  const CourierOnboardingScreen({super.key, required this.onAuthenticated});

  final AuthenticatedCallback onAuthenticated;

  @override
  State<CourierOnboardingScreen> createState() =>
      _CourierOnboardingScreenState();
}

class _CourierOnboardingScreenState extends State<CourierOnboardingScreen> {
  final _form = GlobalKey<FormState>();
  final _token = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  bool _loading = false;
  String? _error;
  Map<String, dynamic>? _claimed;
  Map<String, dynamic>? _user;
  bool _showClaimForm = false;
  bool _existingAccount = false;
  bool _recoveryAvailable = false;

  @override
  void initState() {
    super.initState();
    _checkRecovery();
  }

  Future<void> _checkRecovery() async {
    final token = await ApiClient.instance.readCourierRecoveryToken();
    if (mounted && token != null && token.isNotEmpty) {
      setState(() => _recoveryAvailable = true);
    }
  }

  Future<void> _resume() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiClient.instance.resumeCourierApplication();
      if (mounted) {
        setState(() {
          _claimed = data['application'] is Map
              ? Map<String, dynamic>.from(data['application'] as Map)
              : const {};
          _user = data['user'] is Map
              ? Map<String, dynamic>.from(data['user'] as Map)
              : const {};
        });
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Pengajuan tidak dapat dilanjutkan. Coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    for (final controller in [_token, _name, _phone, _email]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _required(String? value, String label) =>
      value == null || value.trim().isEmpty ? '$label wajib diisi.' : null;

  bool _validEmail(String value) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value);

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiClient.instance.claimCourierApplication(
        token: _token.text,
        phone: _phone.text,
        candidateName: _name.text,
        email: _email.text,
      );
      if (mounted) {
        setState(() {
          _claimed = data['application'] is Map
              ? Map<String, dynamic>.from(data['application'] as Map)
              : const {};
          _user = data['user'] is Map
              ? Map<String, dynamic>.from(data['user'] as Map)
              : const {};
          _recoveryAvailable = true;
        });
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Onboarding gagal. Periksa koneksi lalu coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<String?> _claimAfterLogin(Map<String, dynamic> user) async {
    try {
      await ApiClient.instance.claimCourierApplicationForExisting(
        token: _token.text,
        phone: _phone.text,
      );
      return null;
    } on ApiException catch (error) {
      return error.message;
    } catch (_) {
      return 'Claim undangan gagal. Periksa kode dan nomor telepon.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = _claimed != null;
    return AuthScaffold(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            const Text(
              'Onboarding Kurir',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              done
                  ? 'Pengajuan kamu sudah terhubung.'
                  : 'Gunakan kode undangan dari toko pengaju.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 22),
            if (done)
              _statusCard()
            else if (_showClaimForm)
              ..._fields()
            else
              _invitationInfo(),
          ],
        ),
      ),
    );
  }

  Widget _statusCard() => Column(
    children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: cream,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Icon(
              _claimed?['status'] == 'approved'
                  ? Icons.verified_rounded
                  : Icons.hourglass_top_rounded,
              color: burgundy,
              size: 42,
            ),
            const SizedBox(height: 12),
            Text(
              _claimed?['status'] == 'approved'
                  ? 'Disetujui, selesaikan aktivasi'
                  : 'Menunggu verifikasi admin',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: ink,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Toko: ${_claimed?['restaurant'] is Map ? (_claimed?['restaurant'] as Map)['name'] : '-'}',
              style: const TextStyle(color: muted),
            ),
            const SizedBox(height: 14),
            Text(
              _claimed?['status'] == 'approved'
                  ? 'Buka status pengajuan untuk memasukkan token aktivasi dari admin.'
                  : 'Tunggu persetujuan sebelum mengaktifkan status online.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted, height: 1.4),
            ),
          ],
        ),
      ),
      const SizedBox(height: 22),
      AuthButton(
        label: 'Lanjut ke aplikasi',
        onPressed: () => widget.onAuthenticated(_user ?? const {}),
      ),
    ],
  );

  Widget _invitationInfo() => Column(
    children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: cream,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          'Pendaftaran kurir memerlukan undangan dari seller. Setelah kode diklaim dan profil dikonfirmasi, permohonan menunggu persetujuan admin. Aktivasi akun baru tersedia setelah disetujui.',
          style: TextStyle(color: ink, height: 1.5),
        ),
      ),
      const SizedBox(height: 18),
      AuthButton(
        label: 'Saya Memiliki Kode Undangan',
        onPressed: () => setState(() => _showClaimForm = true),
      ),
      if (_recoveryAvailable) ...[
        const SizedBox(height: 8),
        TextButton(
          onPressed: _loading ? null : _resume,
          child: const Text('Lanjutkan pengajuan yang tersimpan'),
        ),
      ],
      if (_error != null) ...[
        const SizedBox(height: 12),
        AuthErrorBanner(message: _error),
      ],
    ],
  );

  List<Widget> _fields() => [
    AuthTextField(
      label: 'Kode undangan',
      hint: 'Tempel kode dari toko',
      controller: _token,
      validator: (value) => value == null || value.trim().length != 64
          ? 'Kode undangan tidak valid.'
          : null,
    ),
    const SizedBox(height: 12),
    AuthTextField(
      label: 'Nomor telepon',
      hint: 'Nomor yang didaftarkan toko',
      controller: _phone,
      keyboardType: TextInputType.phone,
      validator: (value) {
        final required = _required(value, 'Nomor telepon');
        if (required != null) return required;
        return RegExp(r'^\+?[0-9\s\-()]{9,20}$').hasMatch(value!.trim())
            ? null
            : 'Nomor telepon tidak valid.';
      },
    ),
    if (!_existingAccount) ...[
      const SizedBox(height: 12),
      AuthTextField(
        label: 'Nama lengkap',
        hint: 'Nama sesuai identitas',
        controller: _name,
        validator: (value) => _required(value, 'Nama lengkap'),
      ),
      const SizedBox(height: 12),
      AuthTextField(
        label: 'Email',
        hint: 'Email untuk login',
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        validator: (value) => value == null || !_validEmail(value.trim())
            ? 'Email tidak valid.'
            : null,
      ),
    ],
    const SizedBox(height: 12),
    if (_error != null) AuthErrorBanner(message: _error),
    const SizedBox(height: 20),
    AuthButton(
      label: _existingAccount ? 'Masuk dan klaim undangan' : 'Klaim undangan',
      loading: _loading,
      onPressed: _loading
          ? null
          : () {
              if (!(_form.currentState?.validate() ?? false)) return;
              if (_existingAccount) {
                Navigator.of(context).push(
                  authRoute(
                    LoginScreen(
                      onAuthenticated: widget.onAuthenticated,
                      afterLogin: _claimAfterLogin,
                    ),
                  ),
                );
              } else {
                _submit();
              }
            },
    ),
    const SizedBox(height: 8),
    TextButton(
      onPressed: _loading
          ? null
          : () => setState(() => _existingAccount = !_existingAccount),
      child: Text(
        _existingAccount
            ? 'Saya belum punya akun'
            : 'Saya sudah punya akun pelanggan',
      ),
    ),
  ];
}
