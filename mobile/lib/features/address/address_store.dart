import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'models/address.dart';
import '../../services/api_client.dart';

class AddressStorageException implements Exception {
  const AddressStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AddressStore extends ChangeNotifier {
  AddressStore._();

  static final AddressStore instance = AddressStore._();

  static const _key = 'laparbet_delivery_addresses';
  static const _storage = FlutterSecureStorage();

  List<DeliveryAddress> _items = const [];
  bool _loaded = false;

  List<DeliveryAddress> get items => List.unmodifiable(_items);

  DeliveryAddress? get primary {
    for (final item in _items) {
      if (item.isPrimary) return item;
    }
    return _items.isEmpty ? null : _items.first;
  }

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    try {
      if (await ApiClient.instance.readToken() != null) {
        final rows = await ApiClient.instance.addresses();
        _items = rows.map(DeliveryAddress.fromJson).toList();
        _loaded = true;
        notifyListeners();
        return;
      }
      final raw = await _storage.read(key: _key);
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is List) {
        _items = decoded
            .whereType<Map>()
            .map(
              (row) => DeliveryAddress.fromJson(Map<String, dynamic>.from(row)),
            )
            .toList();
      }
    } on ApiException catch (error) {
      throw AddressStorageException(error.message);
    } on FormatException {
      throw const AddressStorageException(
        'Data alamat tersimpan rusak dan tidak dapat dibaca.',
      );
    } catch (_) {
      throw const AddressStorageException(
        'Alamat tidak dapat dimuat. Periksa koneksi lalu coba lagi.',
      );
    }
    _loaded = true;
    notifyListeners();
  }

  Future<DeliveryAddress> upsert(DeliveryAddress address) async {
    await ensureLoaded();
    if (await ApiClient.instance.readToken() != null) {
      // New forms have a local temporary id. Only an item already loaded from
      // the server may be sent as PATCH; otherwise this must be POST.
      final existing = _items.where((item) => item.id == address.id);
      final server = await ApiClient.instance.saveAddress(
        address.toJson(),
        id: existing.isEmpty ? null : int.tryParse(existing.first.id),
      );
      final saved = DeliveryAddress.fromJson(server);
      final next = [..._items.where((item) => item.id != saved.id)];
      if (saved.isPrimary) {
        for (var i = 0; i < next.length; i++) {
          next[i] = next[i].copyWith(isPrimary: false);
        }
      }
      next.add(saved);
      _items = next;
      notifyListeners();
      return saved;
    }
    final next = [..._items];
    final index = next.indexWhere((item) => item.id == address.id);

    if (address.isPrimary) {
      for (var i = 0; i < next.length; i++) {
        next[i] = next[i].copyWith(isPrimary: false);
      }
    }

    if (index >= 0) {
      next[index] = address;
    } else {
      next.add(address.copyWith(isPrimary: next.isEmpty || address.isPrimary));
    }

    if (!next.any((item) => item.isPrimary) && next.isNotEmpty) {
      next[0] = next[0].copyWith(isPrimary: true);
    }

    _items = next;
    if (await ApiClient.instance.readToken() == null) await _persist();
    notifyListeners();
    return address;
  }

  Future<void> remove(String id) async {
    await ensureLoaded();
    final serverId = int.tryParse(id);
    if (await ApiClient.instance.readToken() != null && serverId != null) {
      await ApiClient.instance.deleteAddress(serverId);
    }
    final next = _items.where((item) => item.id != id).toList();
    if (next.isNotEmpty && !next.any((item) => item.isPrimary)) {
      next[0] = next[0].copyWith(isPrimary: true);
    }
    _items = next;
    if (await ApiClient.instance.readToken() == null) await _persist();
    notifyListeners();
  }

  @visibleForTesting
  void resetForTest() {
    _items = const [];
    _loaded = false;
  }

  Future<void> clear() async {
    _items = const [];
    _loaded = true;
    await _storage.delete(key: _key);
    notifyListeners();
  }

  Future<void> setPrimary(String id) async {
    await ensureLoaded();
    if (await ApiClient.instance.readToken() != null) {
      final matches = _items.where((item) => item.id == id);
      final address = matches.isEmpty ? null : matches.first;
      if (address != null) {
        await ApiClient.instance.saveAddress(
          address.copyWith(isPrimary: true).toJson(),
          id: int.tryParse(id),
        );
      }
    }
    _items = _items
        .map((item) => item.copyWith(isPrimary: item.id == id))
        .toList();
    if (await ApiClient.instance.readToken() == null) await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    await _storage.write(
      key: _key,
      value: jsonEncode(_items.map((item) => item.toJson()).toList()),
    );
  }
}
