import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../services/api_client.dart';

class SellerCourierScreen extends StatefulWidget {
  const SellerCourierScreen({
    super.key,
    required this.restaurantId,
    required this.restaurantName,
  });

  final int restaurantId;
  final String restaurantName;

  @override
  State<SellerCourierScreen> createState() => _SellerCourierScreenState();
}

class _SellerCourierScreenState extends State<SellerCourierScreen> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<Map<String, dynamic>> _applications = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ApiClient.instance.sellerCourierApplications(
        widget.restaurantId,
      );
      if (mounted) {
        setState(() {
          _applications = rows;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Daftar kurir tidak dapat dimuat.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _add() async {
    final data = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => const _CourierFormDialog(),
    );
    if (data == null) return;
    setState(() => _saving = true);
    try {
      final result = await ApiClient.instance.createSellerCourierApplication(
        restaurantId: widget.restaurantId,
        candidateName: data['candidate_name']!,
        phone: data['phone']!,
        email: data['email'],
        address: data['address']!,
        vehicleType: data['vehicle_type']!,
        vehiclePlate: data['vehicle_plate'],
        notes: data['notes'],
      );
      if (mounted) {
        final token = result['onboarding_token']?.toString();
        await showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Pengajuan dibuat'),
            content: Text(
              token == null || token.isEmpty
                  ? 'Kode onboarding tidak tersedia. Hubungi administrator sebelum melanjutkan.'
                  : 'Kode ini hanya ditampilkan sekali. Bagikan secara pribadi melalui kanal aman kepada calon kurir dan jangan mencatatnya di chat grup atau log:\n\n$token',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Selesai'),
              ),
            ],
          ),
        );
      }
      await _load();
    } on ApiException catch (e) {
      if (mounted) showAppNotice(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _cancel(Map<String, dynamic> application) async {
    final id = (application['id'] as num?)?.toInt();
    if (id == null) return;
    try {
      await ApiClient.instance.cancelSellerCourierApplication(
        widget.restaurantId,
        id,
      );
      await _load();
      if (mounted) showAppNotice(context, 'Pengajuan dibatalkan.');
    } on ApiException catch (e) {
      if (mounted) showAppNotice(context, e.message);
    }
  }

  String _status(String? value) => switch (value) {
    'approved' => 'Disetujui',
    'rejected' => 'Ditolak',
    'cancelled' => 'Dibatalkan',
    _ => 'Menunggu',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: cream,
    appBar: const CustomerAppBar(title: 'Manajemen Kurir'),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _saving ? null : _add,
      backgroundColor: burgundy,
      icon: const Icon(Icons.person_add_alt_1),
      label: const Text('Tambah Kurir'),
    ),
    body: RefreshIndicator(
      color: burgundy,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Text(
            widget.restaurantName,
            style: const TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(36),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_error != null)
            EmptyPanel(
              icon: Icons.cloud_off,
              title: 'Gagal memuat',
              body: _error!,
              actionLabel: 'Coba lagi',
              onAction: _load,
            )
          else if (_applications.isEmpty)
            EmptyPanel(
              icon: Icons.delivery_dining_outlined,
              title: 'Belum ada pengajuan',
              body: 'Tambahkan calon kurir untuk toko ini.',
              actionLabel: 'Tambah Kurir',
              onAction: _add,
            )
          else ...[
            const Text(
              'Daftar Kurir',
              style: TextStyle(
                color: ink,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            for (final application in _applications)
              _ApplicationCard(
                application: application,
                status: _status(application['status']?.toString()),
                onCancel: application['status'] == 'pending'
                    ? () => _cancel(application)
                    : null,
              ),
          ],
          const SizedBox(height: 18),
          const Text(
            'Riwayat Pengajuan',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({
    required this.application,
    required this.status,
    this.onCancel,
  });
  final Map<String, dynamic> application;
  final String status;
  final VoidCallback? onCancel;
  @override
  Widget build(BuildContext context) {
    final applicant = application['applicant'] is Map
        ? Map<String, dynamic>.from(application['applicant'] as Map)
        : const <String, dynamic>{};
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: dustyPink,
          child: Icon(Icons.delivery_dining, color: burgundy),
        ),
        title: Text(
          application['candidate_name']?.toString() ??
              applicant['name']?.toString() ??
              'Calon kurir',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text('${application['phone'] ?? '-'}\n$status'),
        isThreeLine: true,
        trailing: onCancel == null
            ? null
            : IconButton(
                icon: const Icon(Icons.close, color: coral),
                tooltip: 'Batalkan',
                onPressed: onCancel,
              ),
      ),
    );
  }
}

class _CourierFormDialog extends StatefulWidget {
  const _CourierFormDialog();
  @override
  State<_CourierFormDialog> createState() => _CourierFormDialogState();
}

class _CourierFormDialogState extends State<_CourierFormDialog> {
  final key = GlobalKey<FormState>();
  final name = TextEditingController();
  final phone = TextEditingController();
  final email = TextEditingController();
  final address = TextEditingController();
  final plate = TextEditingController();
  final notes = TextEditingController();
  String vehicle = 'motorcycle';
  @override
  void dispose() {
    for (final c in [name, phone, email, address, plate, notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tambah Calon Kurir'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(name, 'Nama lengkap'),
              _field(phone, 'Nomor telepon', type: TextInputType.phone),
              _field(
                email,
                'Email (opsional)',
                type: TextInputType.emailAddress,
                required: false,
              ),
              _field(address, 'Alamat'),
              DropdownButtonFormField<String>(
                initialValue: vehicle,
                decoration: const InputDecoration(labelText: 'Jenis kendaraan'),
                items: const [
                  DropdownMenuItem(value: 'motorcycle', child: Text('Motor')),
                  DropdownMenuItem(value: 'car', child: Text('Mobil')),
                  DropdownMenuItem(value: 'bicycle', child: Text('Sepeda')),
                ],
                onChanged: (v) => setState(() => vehicle = v ?? vehicle),
              ),
              _field(plate, 'Nomor polisi (opsional)', required: false),
              _field(notes, 'Catatan (opsional)', required: false, maxLines: 2),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () {
          if (key.currentState!.validate()) {
            Navigator.pop(context, {
              'candidate_name': name.text,
              'phone': phone.text,
              'email': email.text,
              'address': address.text,
              'vehicle_type': vehicle,
              'vehicle_plate': plate.text,
              'notes': notes.text,
            });
          }
        },
        child: const Text('Lanjutkan'),
      ),
    ],
  );
  Widget _field(
    TextEditingController c,
    String label, {
    TextInputType? type,
    bool required = true,
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextFormField(
      controller: c,
      keyboardType: type,
      maxLines: maxLines,
      decoration: InputDecoration(labelText: label),
      validator: required
          ? (v) {
              if (v == null || v.trim().isEmpty) return '$label wajib diisi.';
              if (label == 'Nomor telepon' &&
                  !RegExp(r'^\+?[0-9\s\-()]{9,20}$').hasMatch(v.trim())) {
                return 'Nomor telepon tidak valid.';
              }
              return null;
            }
          : null,
    ),
  );
}
