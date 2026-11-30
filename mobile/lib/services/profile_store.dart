import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// API belum punya endpoint ubah profil. Perubahan disimpan lokal agar
/// formulir tetap berfungsi, dan tidak diklaim tersinkron ke server.
class ProfileStore {
  ProfileStore._();

  static final ProfileStore instance = ProfileStore._();
  static const _storage = FlutterSecureStorage();
  static final Map<String, String> _memory = {};

  @visibleForTesting
  static bool memoryOnlyForTest = false;

  String _key(String email) => 'laparbet_profile_${email.toLowerCase()}';

  Future<Map<String, dynamic>> load(String email) async {
    if (memoryOnlyForTest) return const {};
    try {
      final raw = await _storage.read(key: _key(email));
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Profil lokal rusak: abaikan dan pakai data server.
    }
    return const {};
  }

  Future<void> save({
    required String email,
    required String name,
    required String phone,
  }) async {
    final value = jsonEncode({'name': name, 'phone': phone});
    if (memoryOnlyForTest) {
      _memory[_key(email)] = value;
      return;
    }
    await _storage.write(key: _key(email), value: value);
  }

  Future<Map<String, dynamic>> applyTo(Map<String, dynamic> user) async {
    final email = user['email']?.toString() ?? '';
    if (email.isEmpty) return user;
    final local = await load(email);
    if (local.isEmpty) return user;
    return {...user, ...local};
  }
}
