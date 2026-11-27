import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../services/api_client.dart';

class RestaurantApplicationScreen extends StatefulWidget {
  const RestaurantApplicationScreen({super.key});

  @override
  State<RestaurantApplicationScreen> createState() =>
      _RestaurantApplicationScreenState();
}

class _RestaurantApplicationScreenState
    extends State<RestaurantApplicationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _province = TextEditingController();
  final _city = TextEditingController();
  final _district = TextEditingController();
  final _postalCode = TextEditingController();
  final _description = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    for (final controller in [
      _name,
      _phone,
      _email,
      _address,
      _province,
      _city,
      _district,
      _postalCode,
      _description,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Wajib diisi' : null;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);

    final details = <String, dynamic>{
      'name': _name.text.trim(),
      'phone': _phone.text.trim(),
      'address': _address.text.trim(),
      'province': _province.text.trim(),
      'city': _city.text.trim(),
      if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
      if (_district.text.trim().isNotEmpty) 'district': _district.text.trim(),
      if (_postalCode.text.trim().isNotEmpty)
        'postal_code': _postalCode.text.trim(),
      if (_description.text.trim().isNotEmpty)
        'description': _description.text.trim(),
    };

    try {
      await ApiClient.instance.submitRestaurantApplication(details: details);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Pengajuan terkirim'),
          content: const Text(
            'Pengajuan restoran berhasil dikirim dan menunggu verifikasi admin. '
            'Kamu tetap bisa menggunakan akun pelanggan selama proses ini.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pengajuan gagal. Coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    bool required = false,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboardType,
        validator: required ? _required : null,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFF2E6E2)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFF2E6E2)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(
        title: const Text('Ajukan sebagai penjual'),
        backgroundColor: cream,
        foregroundColor: ink,
        elevation: 0,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Informasi restoran',
              style: TextStyle(
                color: ink,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Lengkapi data restoran. Pengajuan akan diperiksa admin sebelum '
              'akun penjual diaktifkan.',
              style: TextStyle(color: muted, height: 1.45),
            ),
            const SizedBox(height: 20),
            _field('Nama restoran *', _name, required: true),
            _field(
              'Nomor telepon *',
              _phone,
              required: true,
              keyboardType: TextInputType.phone,
            ),
            _field(
              'Email restoran (opsional)',
              _email,
              keyboardType: TextInputType.emailAddress,
            ),
            _field('Alamat lengkap *', _address, required: true, maxLines: 3),
            _field('Provinsi *', _province, required: true),
            _field('Kota/Kabupaten *', _city, required: true),
            _field('Kecamatan (opsional)', _district),
            _field(
              'Kode pos (opsional)',
              _postalCode,
              keyboardType: TextInputType.number,
            ),
            _field('Deskripsi (opsional)', _description, maxLines: 3),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: burgundy,
                minimumSize: const Size.fromHeight(50),
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Kirim pengajuan'),
            ),
          ],
        ),
      ),
    );
  }
}
