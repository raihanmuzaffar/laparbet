import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../home/models/catalog_models.dart';

class FavoritesStore extends ChangeNotifier {
  FavoritesStore._();

  static final FavoritesStore instance = FavoritesStore._();

  static const _key = 'laparbet_favorites';
  static const _storage = FlutterSecureStorage();

  final List<Stall> _restaurants = [];
  final List<Dish> _dishes = [];
  bool _loaded = false;

  List<Stall> get restaurants => List.unmodifiable(_restaurants);
  List<Dish> get dishes => List.unmodifiable(_dishes);

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    try {
      final raw = await _storage.read(key: _key);
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is Map) {
        final restaurants = decoded['restaurants'];
        final dishes = decoded['dishes'];
        if (restaurants is List) {
          _restaurants.addAll(
            restaurants.whereType<Map>().map(
                  (row) => Stall.fromJson(Map<String, dynamic>.from(row)),
                ),
          );
        }
        if (dishes is List) {
          _dishes.addAll(
            dishes.whereType<Map>().map(
                  (row) => Dish.fromSnapshot(Map<String, dynamic>.from(row)),
                ),
          );
        }
      }
    } catch (_) {
      _restaurants.clear();
      _dishes.clear();
    }
    _loaded = true;
    notifyListeners();
  }

  bool isRestaurantFavorite(int id) =>
      _restaurants.any((item) => item.id == id);

  bool isDishFavorite(int id) => _dishes.any((item) => item.id == id);

  Future<void> toggleRestaurant(Stall stall) async {
    await ensureLoaded();
    final index = _restaurants.indexWhere((item) => item.id == stall.id);
    if (index >= 0) {
      _restaurants.removeAt(index);
    } else {
      _restaurants.insert(0, stall);
    }
    await _persist();
    notifyListeners();
  }

  Future<void> toggleDish(Dish dish) async {
    await ensureLoaded();
    final index = _dishes.indexWhere((item) => item.id == dish.id);
    if (index >= 0) {
      _dishes.removeAt(index);
    } else {
      _dishes.insert(0, dish);
    }
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    await _storage.write(
      key: _key,
      value: jsonEncode({
        'restaurants': _restaurants.map((item) => item.toJson()).toList(),
        'dishes': _dishes.map((item) => item.toJson()).toList(),
      }),
    );
  }
}
