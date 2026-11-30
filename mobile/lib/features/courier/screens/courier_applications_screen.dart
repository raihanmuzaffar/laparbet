import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../services/api_client.dart';
import '../../auth/auth_route.dart';

class CourierApplicationsScreen extends StatefulWidget {
  const CourierApplicationsScreen({super.key, this.onActivated});

  final AuthenticatedCallback? onActivated;

  @override
  State<CourierApplicationsScreen> createState() =>
      _CourierApplicationsScreenState();
}

class _CourierApplicationsScreenState extends State<CourierApplicationsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await ApiClient.instance.courierApplications();
      if (mounted) {
        setState(() {
          _rows = result;
          _loading = false;
        });
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Status pengajuan tidak dapat dimuat.';
          _loading = false;
        });
      }
    }
  }

  String _status(String? value) => switch (value) {
    'approved' => 'Diterima',
    'rejected' => 'Ditolak',
    'cancelled' => 'Dibatalkan',
    _ => 'Menunggu persetujuan',
  };

  Future<void> _confirm(Map<String, dynamic> row) async {
    final id = (row['id'] as num?)?.toInt();
    if (id == null) return;
    try {
      await ApiClient.instance.confirmCourierApplication(
        applicationId: id,
        candidateName: row['candidate_name']?.toString() ?? '',
        address: row['address']?.toString() ?? '',
        vehicleType: row['vehicle_type']?.toString() ?? 'motorcycle',
        vehiclePlate: row['vehicle_plate']?.toString(),
      );
      await _load();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _activate(Map<String, dynamic> row) async {
    final id = (row['id'] as num?)?.toInt();
    if (id == null) return;
    Map<String, dynamic> user;
    try {
      user = await ApiClient.instance.me();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
      return;
    }
    if (!mounted) return;
    final roles = user['roles_list'];
    final existingAccount =
        roles is List &&
        roles.any(
          (role) => const {
            'customer',
            'seller',
            'restaurant',
            'admin',
            'courier',
          }.contains(role),
        );
    final accepted = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _ActivationDialog(existingAccount: existingAccount),
    );
    if (accepted == null || !mounted) return;
    try {
      final user = await ApiClient.instance.activateCourierApplication(
        applicationId: id,
        activationToken: accepted['activation_token'] ?? '',
        password: existingAccount ? '' : (accepted['password'] ?? ''),
        passwordConfirmation: existingAccount
            ? ''
            : (accepted['password_confirmation'] ?? ''),
      );
      if (widget.onActivated != null && mounted) {
        finishAuth(context, widget.onActivated!, user);
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password tersimpan. Akun kurir aktif.'),
          ),
        );
      }
      await _load();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: const CustomerAppBar(title: 'Pengajuan Kurir'),
      body: RefreshIndicator(
        color: burgundy,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(20),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (_loading)
              const SkeletonBox(height: 120, radius: 20)
            else if (_error != null)
              EmptyPanel(
                icon: Icons.cloud_off,
                title: 'Gagal memuat',
                body: _error!,
                actionLabel: 'Coba lagi',
                onAction: _load,
              )
            else if (_rows.isEmpty)
              const EmptyPanel(
                icon: Icons.delivery_dining_outlined,
                title: 'Belum ada pengajuan',
                body: 'Pengajuan kurir dari toko akan tampil di sini.',
              )
            else
              for (final row in _rows) _card(row),
          ],
        ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> row) {
    final restaurant = row['restaurant'] is Map
        ? Map<String, dynamic>.from(row['restaurant'] as Map)
        : const <String, dynamic>{};
    final rejection = row['rejection_reason']?.toString();
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Icon(
          row['status'] == 'approved'
              ? Icons.check_circle
              : Icons.hourglass_top,
          color: burgundy,
        ),
        title: Text(
          restaurant['name']?.toString() ?? '-',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          '${_status(row['status']?.toString())}${rejection == null ? '' : '\nAlasan: $rejection'}\n${row['candidate_name'] ?? ''} • ${row['vehicle_type'] ?? 'Kendaraan belum diisi'}\nDiajukan: ${row['created_at'] ?? '-'}',
        ),
        trailing: row['status'] == 'approved' && row['activated_at'] == null
            ? TextButton(
                onPressed: () => _activate(row),
                child: const Text('Aktifkan akun'),
              )
            : row['status'] == 'pending' &&
                  row['candidate_confirmed_at'] == null
            ? TextButton(
                onPressed: () => _confirm(row),
                child: const Text('Konfirmasi'),
              )
            : null,
      ),
    );
  }
}

class _ActivationDialog extends StatefulWidget {
  const _ActivationDialog({required this.existingAccount});

  final bool existingAccount;

  @override
  State<_ActivationDialog> createState() => _ActivationDialogState();
}

class _ActivationDialogState extends State<_ActivationDialog> {
  final _form = GlobalKey<FormState>();
  final _token = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();

  @override
  void dispose() {
    _token.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_form.currentState?.validate() ?? false)) return;
    Navigator.pop(context, {
      'activation_token': _token.text.trim(),
      'password': _password.text,
      'password_confirmation': _confirmation.text,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Aktifkan akun kurir'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _token,
              decoration: const InputDecoration(labelText: 'Token aktivasi'),
              validator: (v) => (v?.trim().length ?? 0) == 64
                  ? null
                  : 'Token aktivasi tidak valid.',
            ),
            const SizedBox(height: 12),
            if (widget.existingAccount)
              const Text(
                'Akun pelanggan yang sedang masuk akan menerima akses kurir. Password dan identitas akun tidak diubah.',
              )
            else ...[
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password baru'),
                validator: (v) =>
                    (v?.length ?? 0) < 10 ? 'Minimal 10 karakter.' : null,
              ),
              TextFormField(
                controller: _confirmation,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Konfirmasi password',
                ),
                validator: (v) =>
                    v != _password.text ? 'Password tidak sama.' : null,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Aktifkan')),
      ],
    );
  }
}
