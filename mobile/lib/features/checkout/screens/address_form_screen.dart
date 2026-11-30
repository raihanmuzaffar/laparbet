import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../address/models/address.dart';
import '../../address/widgets/osm_route_map.dart';

class AddressFormScreen extends StatefulWidget {
  const AddressFormScreen({super.key, this.initial});

  final DeliveryAddress? initial;

  @override
  State<AddressFormScreen> createState() => _AddressFormScreenState();
}

/// Galat lokasi yang pesannya aman ditampilkan ke pengguna.
class _LocationException implements Exception {
  const _LocationException(this.message, {this.actionLabel, this.onAction});

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
}

class _AddressFormScreenState extends State<AddressFormScreen> {
  static const _labels = ['Rumah', 'Kantor', 'Kos', 'Lainnya'];

  final _form = GlobalKey<FormState>();
  late String _label = widget.initial?.label ?? 'Rumah';
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.recipientName ?? '',
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.initial?.phone ?? '',
  );
  late final TextEditingController _address = TextEditingController(
    text: widget.initial?.address ?? '',
  );
  late bool _primary = widget.initial?.isPrimary ?? true;
  double? _latitude;
  double? _longitude;
  bool _isLocating = false;

  @override
  void initState() {
    super.initState();
    _latitude = widget.initial?.latitude;
    _longitude = widget.initial?.longitude;
  }

  Future<void> _chooseMapPoint(LatLng point) async {
    setState(() {
      _latitude = point.latitude;
      _longitude = point.longitude;
    });
    final label = await _reverseViaNominatim(point.latitude, point.longitude);
    if (mounted && label.isNotEmpty) _address.text = label;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  void _showMessage(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: actionLabel == null
              ? null
              : SnackBarAction(
                  label: actionLabel,
                  onPressed: onAction ?? () {},
                ),
        ),
      );
  }

  Future<Position> _resolvePosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw _LocationException(
        'Aktifkan GPS/lokasi perangkat terlebih dahulu.',
        actionLabel: 'Buka',
        onAction: Geolocator.openLocationSettings,
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const _LocationException('Izin lokasi belum diberikan.');
    }
    if (permission == LocationPermission.deniedForever) {
      throw _LocationException(
        'Izin lokasi ditolak permanen. Aktifkan dari pengaturan aplikasi.',
        actionLabel: 'Pengaturan',
        onAction: Geolocator.openAppSettings,
      );
    }

    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
    } on TimeoutException {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return last;
      throw const _LocationException(
        'Lokasi terlalu lama didapat. Coba lagi di tempat terbuka.',
      );
    }
  }

  /// Coba geocoding bawaan perangkat dulu, lalu cadangan lewat HTTP.
  Future<String> _resolveAddress(Position position) async {
    try {
      final placemarks = await Geocoding().placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        final text =
            [
                  place.street,
                  place.subLocality,
                  place.locality,
                  place.subAdministrativeArea,
                  place.administrativeArea,
                  place.postalCode,
                ]
                .whereType<String>()
                .map((part) => part.trim())
                .where((part) => part.isNotEmpty)
                .toSet()
                .join(', ');
        if (text.isNotEmpty) return text;
      }
    } catch (e) {
      debugPrint('Geocoding bawaan gagal: $e');
    }

    try {
      return await _reverseViaNominatim(position.latitude, position.longitude);
    } catch (e) {
      debugPrint('Reverse geocoding cadangan gagal: $e');
    }
    return '';
  }

  Future<String> _reverseViaNominatim(double lat, double lng) async {
    final requestAt = DateTime.now();
    final wait =
        const Duration(seconds: 1) -
        requestAt.difference(
          _lastNominatimRequest ?? DateTime.fromMillisecondsSinceEpoch(0),
        );
    if (_lastNominatimRequest != null && wait > Duration.zero) {
      await Future<void>.delayed(wait);
    }
    _lastNominatimRequest = DateTime.now();
    final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
      'format': 'jsonv2',
      'lat': '$lat',
      'lon': '$lng',
      'zoom': '18',
      'accept-language': 'id',
    });
    final res = await http
        .get(uri, headers: {'User-Agent': 'laparbet-app/1.0'})
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return '';
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (data['display_name'] ?? '').toString().trim();
  }

  static DateTime? _lastNominatimRequest;

  Future<void> _useCurrentLocation() async {
    if (_isLocating) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLocating = true);

    try {
      final position = await _resolvePosition();
      final addressText = await _resolveAddress(position);
      if (!mounted) return;

      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        if (addressText.isNotEmpty) _address.text = addressText;
      });

      _showMessage(
        addressText.isEmpty
            ? 'Lokasi didapat. Alamat bisa diisi secara manual.'
            : 'Lokasi berhasil didapat.',
      );
    } on _LocationException catch (e) {
      if (!mounted) return;
      _showMessage(e.message, actionLabel: e.actionLabel, onAction: e.onAction);
    } catch (e) {
      debugPrint('Gagal mengambil lokasi: $e');
      if (!mounted) return;
      _showMessage('Tidak dapat mengambil lokasi. Coba lagi.');
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    if (!(_form.currentState?.validate() ?? false)) return;
    if (_latitude == null || _longitude == null) {
      _showMessage('Pilih titik alamat pada peta sebelum menyimpan.');
      return;
    }
    final initial = widget.initial;
    Navigator.of(context).pop(
      DeliveryAddress(
        id: initial?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        label: _label,
        recipientName: _name.text.trim(),
        phone: _phone.text.trim(),
        address: _address.text.trim(),
        isPrimary: _primary,
        latitude: _latitude ?? initial?.latitude,
        longitude: _longitude ?? initial?.longitude,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: CustomerAppBar(
        title: widget.initial == null ? 'Tambah Alamat' : 'Ubah Alamat',
      ),
      body: Form(
        key: _form,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
          children: [
            const Text(
              'Label alamat',
              style: TextStyle(
                color: ink,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 8,
              children: [
                for (final label in _labels)
                  ChoiceChip(
                    label: Text(label),
                    selected: _label == label,
                    selectedColor: burgundy,
                    labelStyle: TextStyle(
                      color: _label == label ? Colors.white : muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFFF0D9D9)),
                    onSelected: (_) => setState(() => _label = label),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _name,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.name],
              decoration: const InputDecoration(
                labelText: 'Nama penerima',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Nama penerima wajib diisi.'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.telephoneNumber],
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s-]')),
                LengthLimitingTextInputFormatter(20),
              ],
              decoration: const InputDecoration(
                labelText: 'Nomor telepon',
                prefixIcon: Icon(Icons.call_outlined),
              ),
              validator: (value) {
                final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
                if (digits.isEmpty) return 'Nomor telepon wajib diisi.';
                if (digits.length < 9 || digits.length > 15) {
                  return 'Nomor telepon tidak valid.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _isLocating ? null : _useCurrentLocation,
              icon: _isLocating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location_rounded),
              label: Text(
                _isLocating
                    ? 'Mengambil lokasi...'
                    : 'Gunakan lokasi saya sekarang',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: burgundy,
                side: const BorderSide(color: Color(0xFFF0D9D9)),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Geser peta atau ketuk titik alamat',
              style: TextStyle(color: ink, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            OsmRouteMap(
              center: LatLng(_latitude ?? -6.2, _longitude ?? 106.8),
              onTap: _chooseMapPoint,
              height: 230,
            ),
            if (_latitude != null && _longitude != null) ...[
              const SizedBox(height: 8),
              Text(
                'Koordinat: ${_latitude!.toStringAsFixed(6)}, '
                '${_longitude!.toStringAsFixed(6)}',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _address,
              keyboardType: TextInputType.streetAddress,
              textInputAction: TextInputAction.newline,
              maxLines: 4,
              autofillHints: const [AutofillHints.fullStreetAddress],
              decoration: const InputDecoration(
                labelText: 'Alamat lengkap',
                alignLabelWithHint: true,
                hintText: 'Nama jalan, nomor rumah, kelurahan, patokan',
                prefixIcon: Padding(
                  padding: EdgeInsets.only(bottom: 64),
                  child: Icon(Icons.place_outlined),
                ),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Alamat wajib diisi.'
                  : null,
            ),
            const SizedBox(height: 14),
            SwitchListTile.adaptive(
              value: _primary,
              onChanged: (value) => setState(() => _primary = value),
              contentPadding: EdgeInsets.zero,
              activeTrackColor: burgundy,
              title: const Text(
                'Jadikan alamat utama',
                style: TextStyle(
                  color: ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: const Text(
                'Dipakai otomatis saat checkout.',
                style: TextStyle(color: muted, fontSize: 11),
              ),
            ),
            const SizedBox(height: 18),
            AppButton(
              label: 'Simpan alamat',
              onPressed: _submit,
              icon: Icons.check_rounded,
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}
