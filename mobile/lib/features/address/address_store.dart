import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'models/address.dart';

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
      final raw = await _storage.read(key: _key);
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is List) {
        _items = decoded
            .whereType<Map>()
            .map((row) => DeliveryAddress.fromJson(
                  Map<String, dynamic>.from(row),
                ))
            .toList();
      }
    } catch (_) {
      _items = const [];
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> upsert(DeliveryAddress address) async {
    await ensureLoaded();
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
    await _persist();
    notifyListeners();
  }

  Future<void> remove(String id) async {
    await ensureLoaded();
    final next = _items.where((item) => item.id != id).toList();
    if (next.isNotEmpty && !next.any((item) => item.isPrimary)) {
      next[0] = next[0].copyWith(isPrimary: true);
    }
    _items = next;
    await _persist();
    notifyListeners();
  }

  Future<void> clear() async {
    _items = const [];
    _loaded = true;
    await _storage.delete(key: _key);
    notifyListeners();
  }

  Future<void> setPrimary(String id) async {
    await ensureLoaded();
    _items = _items
        .map((item) => item.copyWith(isPrimary: item.id == id))
        .toList();
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    await _storage.write(
      key: _key,
      value: jsonEncode(_items.map((item) => item.toJson()).toList()),
    );
  }
}
