import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  // adb reverse memetakan port host 8000 ke emulator.
  static const String baseUrl = 'http://127.0.0.1:8000/api/v1';

  // Disk `public` Laravel dilayani di /storage (lihat config/filesystems.php).
  static const String storageBaseUrl = 'http://127.0.0.1:8000/storage';

  /// Ubah path gambar dari API menjadi URL lengkap (null bila kosong).
  static String? storageUrl(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final clean = path.startsWith('/') ? path.substring(1) : path;
    return '$storageBaseUrl/$clean';
  }

  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _tokenKey = 'laparbet_access_token';

  final http.Client _client = http.Client();

  // Token sesi tanpa "Ingat saya": hanya di memori, hilang saat app ditutup.
  String? _sessionToken;

  Future<String?> readToken() async =>
      _sessionToken ?? await _storage.read(key: _tokenKey);

  Future<void> saveToken(String token, {bool remember = true}) async {
    if (remember) {
      _sessionToken = null;
      await _storage.write(key: _tokenKey, value: token);
    } else {
      _sessionToken = token;
      await _storage.delete(key: _tokenKey);
    }
  }

  Future<void> clearToken() async {
    _sessionToken = null;
    await _storage.delete(key: _tokenKey);
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
    bool remember = true,
  }) async {
    final response = await _client.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: const {'Accept': 'application/json'},
      body: {'email': email.trim(), 'password': password},
    );

    final payload = _decode(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _errorMessage(payload),
        statusCode: response.statusCode,
      );
    }

    final data = payload['data'];
    if (data is! Map<String, dynamic> ||
        data['token'] is! String ||
        data['user'] is! Map<String, dynamic>) {
      throw const ApiException('Respons login dari server tidak sesuai.');
    }

    final token = data['token'] as String;
    await saveToken(token, remember: remember);

    return Map<String, dynamic>.from(data['user'] as Map);
  }

  /// Daftar akun pelanggan baru. Server langsung mengembalikan token,
  /// jadi pengguna otomatis masuk setelah mendaftar.
  Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    final response = await _client.post(
      Uri.parse('$baseUrl/auth/register'),
      headers: const {'Accept': 'application/json'},
      body: {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
        'password_confirmation': passwordConfirmation,
      },
    );

    final payload = _decode(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _errorMessage(payload),
        statusCode: response.statusCode,
      );
    }

    final data = payload['data'];
    if (data is! Map<String, dynamic> ||
        data['token'] is! String ||
        data['user'] is! Map<String, dynamic>) {
      throw const ApiException('Respons registrasi dari server tidak sesuai.');
    }

    await saveToken(data['token'] as String);

    return Map<String, dynamic>.from(data['user'] as Map);
  }

  Future<Map<String, dynamic>> me() async {
    final response = await _authorizedGet('/auth/me');
    final payload = _decode(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _errorMessage(payload),
        statusCode: response.statusCode,
      );
    }

    final data = payload['data'];
    if (data is! Map<String, dynamic> ||
        data['user'] is! Map<String, dynamic>) {
      throw const ApiException('Respons profil dari server tidak sesuai.');
    }

    return Map<String, dynamic>.from(data['user'] as Map);
  }

  /// Daftar restoran aktif (endpoint publik, berpaginasi).
  Future<List<Map<String, dynamic>>> restaurants({int perPage = 12}) {
    return _publicList(
      '/public/restaurants',
      query: {'per_page': '$perPage'},
    );
  }

  /// Menu tersedia milik satu restoran.
  Future<List<Map<String, dynamic>>> menuItems(
    int restaurantId, {
    int perPage = 6,
  }) {
    return _publicList(
      '/public/restaurants/$restaurantId/menu-items',
      query: {'per_page': '$perPage'},
    );
  }

  /// Total item di semua keranjang milik pelanggan.
  Future<int> cartItemCount() async {
    final response = await _authorizedGet('/cart');
    final payload = _decode(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _errorMessage(payload),
        statusCode: response.statusCode,
      );
    }

    final data = payload['data'];
    final carts = data is Map ? data['carts'] : null;
    if (carts is! List) return 0;

    var total = 0;
    for (final cart in carts) {
      if (cart is Map && cart['total_items'] is num) {
        total += (cart['total_items'] as num).toInt();
      }
    }
    return total;
  }

  Future<void> addToCart(int menuItemId, {int quantity = 1}) async {
    final response = await _authorizedPost(
      '/cart/items',
      body: {'menu_item_id': '$menuItemId', 'quantity': '$quantity'},
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _errorMessage(_decode(response)),
        statusCode: response.statusCode,
      );
    }
  }

  Future<List<Map<String, dynamic>>> _publicList(
    String path, {
    Map<String, String>? query,
  }) async {
    final response = await _client
        .get(
          Uri.parse('$baseUrl$path').replace(queryParameters: query),
          headers: const {'Accept': 'application/json'},
        )
        .timeout(const Duration(seconds: 12));

    final payload = _decode(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _errorMessage(payload),
        statusCode: response.statusCode,
      );
    }

    // Laravel paginator: { data: { data: [...], ... } }
    final data = payload['data'];
    final rows = data is Map ? data['data'] : data;
    if (rows is! List) {
      throw const ApiException('Respons katalog dari server tidak sesuai.');
    }

    return rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<void> logout() async {
    try {
      final response = await _authorizedPost('/auth/logout');
      if (response.statusCode == 401) {
        return;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          'Logout gagal (HTTP ${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }
    } finally {
      await clearToken();
    }
  }

  Future<http.Response> _authorizedGet(String path) async {
    final token = await readToken();
    if (token == null || token.isEmpty) {
      throw const ApiException('Sesi tidak ditemukan. Silakan login.');
    }

    return _client.get(
      Uri.parse('$baseUrl$path'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer $token'},
    );
  }

  Future<http.Response> _authorizedPost(
    String path, {
    Map<String, String>? body,
  }) async {
    final token = await readToken();
    if (token == null || token.isEmpty) {
      throw const ApiException('Sesi tidak ditemukan. Silakan login.');
    }

    return _client.post(
      Uri.parse('$baseUrl$path'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer $token'},
      body: body,
    );
  }

  Map<String, dynamic> _decode(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // Ditangani sebagai respons non-JSON di bawah.
    }

    throw ApiException(
      'Server mengirim respons yang tidak valid (HTTP ${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }

  String _errorMessage(Map<String, dynamic> payload) {
    final errors = payload['errors'];
    if (errors is Map) {
      for (final value in errors.values) {
        if (value is List && value.isNotEmpty) {
          return value.first.toString();
        }
      }
    }

    return payload['message']?.toString() ?? 'Permintaan ke server gagal.';
  }
}
