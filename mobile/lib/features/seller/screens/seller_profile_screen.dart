import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/reveal.dart';
import '../../address/widgets/osm_route_map.dart';
import '../../../services/api_client.dart';
import '../seller_controller.dart';
import '../seller_store.dart';
import '../widgets/seller_widgets.dart';

class SellerProfileScreen extends StatefulWidget {
  const SellerProfileScreen({
    super.key,
    required this.controller,
    required this.store,
  });

  final SellerController controller;
  final SellerStore store;

  @override
  State<SellerProfileScreen> createState() => _SellerProfileScreenState();
}

class _SellerProfileScreenState extends State<SellerProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _address;
  late final TextEditingController _province;
  late final TextEditingController _city;
  late final TextEditingController _district;
  late final TextEditingController _postalCode;

  String? _pickedLogoPath;
  String? _pickedCoverPath;
  double? _latitude;
  double? _longitude;

  String _str(Map<String, dynamic>? map, String key) {
    final value = map?[key]?.toString();
    if (value == null || value == 'null') return '';
    return value;
  }

  @override
  void initState() {
    super.initState();
    final r = widget.controller.restaurant;
    _latitude = (r?['latitude'] as num?)?.toDouble();
    _longitude = (r?['longitude'] as num?)?.toDouble();
    _name = TextEditingController(text: _str(r, 'name'));
    _description = TextEditingController(text: _str(r, 'description'));
    _phone = TextEditingController(text: _str(r, 'phone'));
    _email = TextEditingController(text: _str(r, 'email'));
    _address = TextEditingController(text: _str(r, 'address'));
    _province = TextEditingController(text: _str(r, 'province'));
    _city = TextEditingController(text: _str(r, 'city'));
    _district = TextEditingController(text: _str(r, 'district'));
    _postalCode = TextEditingController(text: _str(r, 'postal_code'));
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _description,
      _phone,
      _email,
      _address,
      _province,
      _city,
      _district,
      _postalCode,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickImage({required bool cover}) async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: cover ? 1920 : 1200,
        imageQuality: 85,
      );
      if (picked != null && mounted) {
        setState(() {
          if (cover) {
            _pickedCoverPath = picked.path;
          } else {
            _pickedLogoPath = picked.path;
          }
        });
      }
    } catch (_) {
      if (mounted) {
        showAppNotice(context, 'Tidak dapat membuka galeri foto.');
      }
    }
  }

  String? _required(String? v, String label) =>
      (v == null || v.trim().isEmpty) ? '$label wajib diisi.' : null;

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (widget.store.savingSettings) return;
    if (!_formKey.currentState!.validate()) {
      HapticFeedback.lightImpact();
      return;
    }

    final details = <String, dynamic>{
      'name': _name.text.trim(),
      'description': _description.text.trim().isEmpty
          ? null
          : _description.text.trim(),
      'phone': _phone.text.trim(),
      'email': _email.text.trim().isEmpty ? null : _email.text.trim(),
      'address': _address.text.trim(),
      'province': _province.text.trim(),
      'city': _city.text.trim(),
      'district': _district.text.trim().isEmpty ? null : _district.text.trim(),
      'postal_code': _postalCode.text.trim().isEmpty
          ? null
          : _postalCode.text.trim(),
      if (_latitude != null && _longitude != null) ...{
        'latitude': _latitude,
        'longitude': _longitude,
      },
    };

    final error = await widget.store.updateProfile(
      details,
      logoFilePath: _pickedLogoPath,
      coverFilePath: _pickedCoverPath,
    );

    if (!mounted) return;
    if (error != null) {
      showAppNotice(context, error);
      return;
    }
    Navigator.of(context).pop();
    showAppNotice(context, 'Profil warung berhasil diperbarui.');
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8, left: 2),
    child: Text(
      text,
      style: const TextStyle(
        color: ink,
        fontSize: 13.5,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final restaurant = widget.controller.restaurant;
    final logoUrl = ApiClient.storageUrl(restaurant?['logo_path']?.toString());
    final coverUrl = ApiClient.storageUrl(
      restaurant?['cover_image_path']?.toString(),
    );

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final busy = widget.store.savingSettings;
        return Scaffold(
          backgroundColor: cream,
          appBar: const CustomerAppBar(title: 'Profil warung'),
          body: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                Reveal(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label('Logo & foto sampul'),
                      GestureDetector(
                        onTap: busy ? null : () => _pickImage(cover: true),
                        child: Container(
                          height: 140,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: sellerBorder),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (_pickedCoverPath != null)
                                Image.file(
                                  File(_pickedCoverPath!),
                                  fit: BoxFit.cover,
                                )
                              else
                                AppImage(
                                  url: coverUrl,
                                  fallback: Container(
                                    color: dustyPink,
                                    child: const Center(
                                      child: Icon(
                                        Icons.panorama_outlined,
                                        color: burgundy,
                                        size: 36,
                                      ),
                                    ),
                                  ),
                                ),
                              Positioned(
                                right: 12,
                                bottom: 12,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.58),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.photo_camera_outlined,
                                        color: Colors.white,
                                        size: 15,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Ganti sampul',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      GestureDetector(
                        onTap: busy ? null : () => _pickImage(cover: false),
                        child: SellerCard(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: SizedBox.square(
                                  dimension: 58,
                                  child: _pickedLogoPath != null
                                      ? Image.file(
                                          File(_pickedLogoPath!),
                                          fit: BoxFit.cover,
                                        )
                                      : AppImage(
                                          url: logoUrl,
                                          fallback: Container(
                                            color: burgundy,
                                            alignment: Alignment.center,
                                            child: Text(
                                              widget.controller.restaurantName
                                                  .substring(0, 1)
                                                  .toUpperCase(),
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 22,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Logo warung',
                                      style: TextStyle(
                                        color: ink,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _pickedLogoPath != null
                                          ? 'Logo baru dipilih • ketuk untuk ganti'
                                          : 'Ketuk untuk memilih logo (maks 3 MB)',
                                      style: const TextStyle(
                                        color: muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: muted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _label('Nama warung'),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: (v) => _required(v, 'Nama warung'),
                  decoration: const InputDecoration(hintText: 'Nama warung'),
                ),
                const SizedBox(height: 14),
                _label('Deskripsi'),
                TextFormField(
                  controller: _description,
                  maxLines: 3,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Ceritakan menu andalan warungmu',
                  ),
                ),
                const SizedBox(height: 10),
                _label('Nomor telepon'),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  validator: (v) => _required(v, 'Nomor telepon'),
                  decoration: const InputDecoration(hintText: '08xxxxxxxxxx'),
                ),
                const SizedBox(height: 14),
                _label('Email warung (opsional)'),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  validator: (v) {
                    final value = v?.trim() ?? '';
                    if (value.isEmpty) return null;
                    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                        .hasMatch(value);
                    return ok ? null : 'Format email tidak valid.';
                  },
                  decoration: const InputDecoration(
                    hintText: 'warung@contoh.com',
                  ),
                ),
                const SizedBox(height: 14),
                _label('Alamat lengkap'),
                TextFormField(
                  controller: _address,
                  maxLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) => _required(v, 'Alamat'),
                  decoration: const InputDecoration(hintText: 'Jl. ...'),
                ),
                const SizedBox(height: 14),
                _label('Lokasi warung pada peta'),
                OsmRouteMap(
                  center: LatLng(_latitude ?? -6.2, _longitude ?? 106.8),
                  onTap: (point) => setState(() {
                    _latitude = point.latitude;
                    _longitude = point.longitude;
                  }),
                  height: 210,
                ),
                const SizedBox(height: 6),
                Text(
                  _latitude == null
                      ? 'Ketuk peta untuk menentukan koordinat warung.'
                      : 'Koordinat: ${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)}',
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label('Provinsi'),
                          TextFormField(
                            controller: _province,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            validator: (v) => _required(v, 'Provinsi'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label('Kota/Kabupaten'),
                          TextFormField(
                            controller: _city,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            validator: (v) => _required(v, 'Kota'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label('Kecamatan (opsional)'),
                          TextFormField(
                            controller: _district,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label('Kode pos (opsional)'),
                          TextFormField(
                            controller: _postalCode,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            maxLength: 10,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: sellerBorder)),
              ),
              child: AppButton(
                label: 'Simpan profil',
                loading: busy,
                onPressed: busy ? null : _save,
              ),
            ),
          ),
        );
      },
    );
  }
}
