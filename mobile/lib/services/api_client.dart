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
  static const String baseUrl = 'http://10.0.2.2:8000/api/v1';

  // Disk `public` Laravel dilayani di /storage (lihat config/filesystems.php).
  static const String storageBaseUrl = 'http://10.0.2.2:8000/storage';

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
    final payload = await _publicJson(
      'POST',
      '/auth/login',
      body: {'email': email.trim(), 'password': password},
    );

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
    final payload = await _publicJson(
      'POST',
      '/auth/register',
      body: {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
        'password_confirmation': passwordConfirmation,
      },
    );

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
    final payload = await _authorizedJson('GET', '/auth/me');
    final data = payload['data'];
    if (data is! Map<String, dynamic> ||
        data['user'] is! Map<String, dynamic>) {
      throw const ApiException('Respons profil dari server tidak sesuai.');
    }

    return Map<String, dynamic>.from(data['user'] as Map);
  }

  Future<void> logout() async {
    try {
      await _authorizedJson('POST', '/auth/logout');
    } finally {
      await clearToken();
    }
  }

  /// Daftar restoran aktif (endpoint publik, berpaginasi).
  Future<List<Map<String, dynamic>>> restaurants({
    String? q,
    String? city,
    int perPage = 20,
  }) {
    return _publicList(
      '/public/restaurants',
      query: {
        'per_page': '$perPage',
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
        if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> restaurant(int restaurantId) async {
    final payload = await _publicJson(
      'GET',
      '/public/restaurants/$restaurantId',
    );
    final data = payload['data'];
    final row = data is Map ? data['restaurant'] : null;
    if (row is! Map) {
      throw const ApiException('Respons detail warung tidak sesuai.');
    }
    return Map<String, dynamic>.from(row);
  }

  /// Menu tersedia milik satu restoran.
  Future<List<Map<String, dynamic>>> menuItems(
    int restaurantId, {
    String? q,
    int? categoryId,
    int perPage = 20,
  }) {
    return _publicList(
      '/public/restaurants/$restaurantId/menu-items',
      query: {
        'per_page': '$perPage',
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
        if (categoryId != null) 'category_id': '$categoryId',
      },
    );
  }

  Future<List<Map<String, dynamic>>> menuCategories() {
    return _publicList('/public/menu-categories');
  }

  /// Semua keranjang pelanggan, lengkap dengan item dan subtotal.
  Future<List<Map<String, dynamic>>> carts() async {
    final payload = await _authorizedJson('GET', '/cart');
    final data = payload['data'];
    final rows = data is Map ? data['carts'] : null;
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<int> cartItemCount() async {
    final rows = await carts();
    var total = 0;
    for (final row in rows) {
      final value = row['total_items'];
      if (value is num) total += value.toInt();
    }
    return total;
  }

  Future<void> addToCart(
    int menuItemId, {
    int quantity = 1,
    String? notes,
  }) async {
    await _authorizedJson(
      'POST',
      '/cart/items',
      body: {
        'menu_item_id': menuItemId,
        'quantity': quantity,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
  }

  Future<void> updateCartItem(
    int cartItemId, {
    int? quantity,
    String? notes,
  }) async {
    await _authorizedJson(
      'PATCH',
      '/cart/items/$cartItemId',
      body: {'quantity': ?quantity, 'notes': ?notes?.trim()},
    );
  }

  Future<void> removeCartItem(int cartItemId) async {
    await _authorizedJson('DELETE', '/cart/items/$cartItemId');
  }

  Future<Map<String, dynamic>> checkout({
    required String paymentMethod,
    required List<Map<String, dynamic>> carts,
  }) async {
    return _authorizedJson(
      'POST',
      '/checkout',
      body: {'payment_method': paymentMethod, 'carts': carts},
    );
  }

  Future<List<Map<String, dynamic>>> orders({int perPage = 20}) {
    return _authorizedList('/orders', query: {'per_page': '$perPage'});
  }

  Future<Map<String, dynamic>> order(int orderId) async {
    final payload = await _authorizedJson('GET', '/orders/$orderId');
    final data = payload['data'];
    final row = data is Map ? data['order'] : null;
    if (row is! Map) {
      throw const ApiException('Respons detail pesanan tidak sesuai.');
    }
    return Map<String, dynamic>.from(row);
  }

  /// Kirim pengajuan restoran dari akun pelanggan.
  Future<Map<String, dynamic>> submitRestaurantApplication({
    required Map<String, dynamic> details,
  }) async {
    final payload = await _authorizedJson(
      'POST',
      '/restaurants/applications',
      body: details,
    );
    final data = payload['data'];
    final restaurant = data is Map ? data['restaurant'] : null;
    if (restaurant is! Map) {
      throw const ApiException('Respons pengajuan restoran tidak sesuai.');
    }
    return Map<String, dynamic>.from(restaurant);
  }

  /// Daftar restoran milik akun penjual.
  Future<List<Map<String, dynamic>>> sellerRestaurants({int perPage = 15}) {
    return _authorizedList('/restaurants', query: {'per_page': '$perPage'});
  }

  /// Daftar pesanan pada restoran milik penjual.
  Future<List<Map<String, dynamic>>> sellerOrders(
    int restaurantId, {
    int perPage = 15,
  }) {
    return _authorizedList(
      '/restaurants/$restaurantId/orders',
      query: {'per_page': '$perPage'},
    );
  }

  /// Jalankan aksi status yang disediakan endpoint penjual.
  Future<Map<String, dynamic>> sellerOrderAction({
    required int restaurantId,
    required int orderId,
    required String action,
  }) async {
    const allowedActions = {
      'confirm',
      'reject',
      'preparing',
      'ready',
      'pickup-complete',
    };
    if (!allowedActions.contains(action)) {
      throw const ApiException('Aksi pesanan tidak dikenal.');
    }

    final payload = await _authorizedJson(
      'PATCH',
      '/restaurants/$restaurantId/orders/$orderId/$action',
    );
    final data = payload['data'];
    final order = data is Map ? data['order'] : null;
    if (order is! Map) {
      throw const ApiException('Respons perubahan pesanan tidak sesuai.');
    }
    return Map<String, dynamic>.from(order);
  }

  /// Daftar notifikasi akun beserta jumlah yang belum dibaca.
  Future<Map<String, dynamic>> notifications() async {
    final payload = await _authorizedJson('GET', '/notifications');
    final data = payload['data'];
    final rows = data is Map ? data['data'] : null;

    return {
      'notifications': rows is List
          ? rows
                .whereType<Map>()
                .map((row) => Map<String, dynamic>.from(row))
                .toList()
          : <Map<String, dynamic>>[],
      'unread_count': payload['unread_count'] is num
          ? (payload['unread_count'] as num).toInt()
          : 0,
    };
  }

  Future<void> markNotificationRead(String notificationId) async {
    await _authorizedJson('PATCH', '/notifications/$notificationId/read');
  }

  Future<void> markAllNotificationsRead() async {
    await _authorizedJson('PATCH', '/notifications/read-all');
  }

  Future<List<Map<String, dynamic>>> payments({int perPage = 50}) {
    return _authorizedList('/payments', query: {'per_page': '$perPage'});
  }

  Future<Map<String, dynamic>> initializePayment(int paymentId) async {
    final payload = await _authorizedJson(
      'POST',
      '/payments/$paymentId/initialize',
    );
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Respons pembayaran tidak sesuai.');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> paymentStatus(int paymentId) async {
    final payload = await _authorizedJson('GET', '/payments/$paymentId/status');
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Respons status pembayaran tidak sesuai.');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<List<Map<String, dynamic>>> _publicList(
    String path, {
    Map<String, String>? query,
  }) async {
    final payload = await _publicJson('GET', path, query: query);
    return _rows(payload);
  }

  Future<List<Map<String, dynamic>>> _authorizedList(
    String path, {
    Map<String, String>? query,
  }) async {
    final payload = await _authorizedJson('GET', path, query: query);
    return _rows(payload);
  }

  List<Map<String, dynamic>> _rows(Map<String, dynamic> payload) {
    // Laravel paginator: { data: { data: [...], ... } }
    final data = payload['data'];
    final rows = data is Map ? data['data'] : data;
    if (rows is! List) {
      throw const ApiException('Respons daftar dari server tidak sesuai.');
    }

    return rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<Map<String, dynamic>> _publicJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) {
    return _send(method, path, body: body, query: query, token: null);
  }

  Future<Map<String, dynamic>> _authorizedJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    final token = await readToken();
    if (token == null || token.isEmpty) {
      throw const ApiException('Sesi tidak ditemukan. Silakan login.');
    }

    return _send(method, path, body: body, query: query, token: token);
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    required String? token,
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    final uri = Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: query == null || query.isEmpty ? null : query);
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    final encoded = body == null ? null : jsonEncode(body);

    late final http.Response response;
    try {
      final request = switch (method) {
        'GET' => _client.get(uri, headers: headers),
        'POST' => _client.post(uri, headers: headers, body: encoded),
        'PATCH' => _client.patch(uri, headers: headers, body: encoded),
        'DELETE' => _client.delete(uri, headers: headers, body: encoded),
        _ => throw ArgumentError('Metode $method tidak didukung.'),
      };
      response = await request.timeout(const Duration(seconds: 15));
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException(
        'Tidak dapat terhubung ke server. Periksa koneksi API.',
      );
    }

    final payload = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _errorMessage(payload),
        statusCode: response.statusCode,
      );
    }

    return payload;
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
