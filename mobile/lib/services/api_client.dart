import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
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

  // Local Android emulator is the safe default. Override for another
  // environment with --dart-define=API_BASE_URL=https://example/api/v1.
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000/api/v1',
  );

  // Media publik (disk public/S3) dilayani melalui endpoint media Laravel.
  static const String storageBaseUrl = String.fromEnvironment(
    'API_STORAGE_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000/api/v1/public/media',
  );

  /// Ubah path gambar dari API menjadi URL lengkap (null bila kosong).
  static String? storageUrl(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final clean = path.startsWith('/') ? path.substring(1) : path;
    return '$storageBaseUrl/$clean';
  }

  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _tokenKey = 'laparbet_access_token';
  static const String _courierRecoveryKey = 'laparbet_courier_recovery_token';

  http.Client _client = http.Client();

  @visibleForTesting
  http.Client replaceClientForTest(http.Client client) {
    final previous = _client;
    _client = client;
    return previous;
  }

  @visibleForTesting
  String? setSessionTokenForTest(String? token) {
    final previous = _sessionToken;
    _sessionToken = token;
    return previous;
  }

  /// Widget tests run without platform channels; keep auth state in memory.
  @visibleForTesting
  void setMemoryOnlyStorageForTest(bool value) {
    _memoryOnlyStorage = value;
  }

  bool _memoryOnlyStorage = false;

  /// Dipanggil saat permintaan terotorisasi ditolak dengan 401 (token kedaluwarsa/tidak sah).
  VoidCallback? onUnauthorized;

  // Token sesi tanpa "Ingat saya": hanya di memori, hilang saat app ditutup.
  String? _sessionToken;

  Future<String?> readToken() async {
    if (_memoryOnlyStorage) return _sessionToken;
    try {
      return _sessionToken ?? await _storage.read(key: _tokenKey);
    } catch (_) {
      return _sessionToken;
    }
  }

  Future<void> saveToken(String token, {bool remember = true}) async {
    if (remember) {
      if (_memoryOnlyStorage) {
        _sessionToken = token;
        return;
      }
      _sessionToken = null;
      try {
        await _storage.write(key: _tokenKey, value: token);
      } catch (_) {
        // Secure storage unavailable: keep the session in memory.
        _sessionToken = token;
      }
    } else {
      _sessionToken = token;
      if (_memoryOnlyStorage) return;
      try {
        await _storage.delete(key: _tokenKey);
      } catch (_) {
        // Nothing persisted to clear.
      }
    }
  }

  Future<void> clearToken() async {
    _sessionToken = null;
    if (_memoryOnlyStorage) return;
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {
      // Nothing persisted to clear.
    }
  }

  @visibleForTesting
  String? setRecoveryTokenForTest(String? token) {
    final previous = _recoveryToken;
    _recoveryToken = token;
    return previous;
  }

  String? _recoveryToken;

  /// Token pemulihan sesi pengajuan kurir. Disimpan terpisah dari token akses
  /// agar pengguna dapat melanjutkan setelah logout/token sesi dicabut.
  Future<String?> readCourierRecoveryToken() async {
    if (_memoryOnlyStorage) return _recoveryToken;
    try {
      return _recoveryToken ?? await _storage.read(key: _courierRecoveryKey);
    } catch (_) {
      return _recoveryToken;
    }
  }

  Future<void> saveCourierRecoveryToken(String token) async {
    _recoveryToken = token;
    if (_memoryOnlyStorage) return;
    try {
      await _storage.write(key: _courierRecoveryKey, value: token);
    } catch (_) {
      // Penyimpanan aman tidak tersedia; token tetap dipakai di memori.
    }
  }

  Future<void> clearCourierRecoveryToken() async {
    _recoveryToken = null;
    if (_memoryOnlyStorage) return;
    try {
      await _storage.delete(key: _courierRecoveryKey);
    } catch (_) {
      // Tidak ada yang perlu dibersihkan bila storage tidak tersedia.
    }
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
    String? phone,
    required String password,
    required String passwordConfirmation,
  }) async {
    final payload = await _publicJson(
      'POST',
      '/auth/register',
      body: {
        'name': name.trim(),
        'email': email.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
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

  Future<void> registerFcmToken({
    required String token,
    required String installationId,
  }) async {
    await _authorizedJson(
      'PUT',
      '/device-tokens/fcm',
      body: {
        'token': token,
        'installation_id': installationId,
        'platform': 'android',
      },
    );
  }

  Future<void> unregisterFcmToken({required String installationId}) async {
    await _authorizedJson(
      'DELETE',
      '/device-tokens/fcm',
      body: {'installation_id': installationId},
    );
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

  Future<Map<String, dynamic>> menuCustomizations(int menuItemId) async {
    final payload = await _publicJson(
      'GET',
      '/public/menu-items/$menuItemId/customizations',
    );
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Data pilihan menu tidak sesuai.');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> restaurantDistance({
    required int restaurantId,
    required double latitude,
    required double longitude,
  }) async {
    final payload = await _publicJson(
      'GET',
      '/public/restaurants/$restaurantId/distance',
      query: {'latitude': '$latitude', 'longitude': '$longitude'},
    );
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Informasi jarak tidak tersedia.');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<List<Map<String, dynamic>>> addresses() async {
    final payload = await _authorizedJson('GET', '/addresses');
    final rows = payload['data'];
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<Map<String, dynamic>> saveAddress(
    Map<String, dynamic> address, {
    int? id,
  }) async {
    final payload = await _authorizedJson(
      id == null ? 'POST' : 'PATCH',
      id == null ? '/addresses' : '/addresses/$id',
      body: address,
    );
    final data = payload['data'];
    if (data is! Map) throw const ApiException('Respons alamat tidak sesuai.');
    return Map<String, dynamic>.from(data);
  }

  Future<void> deleteAddress(int id) async =>
      _authorizedJson('DELETE', '/addresses/$id');

  Future<List<Map<String, dynamic>>> orderModifications(int orderId) async {
    final payload = await _authorizedJson(
      'GET',
      '/orders/$orderId/modifications',
    );
    final rows = payload['data'];
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<Map<String, dynamic>> respondOrderModification(
    int orderId,
    int modificationId, {
    required bool approve,
    String? note,
  }) async {
    final payload = await _authorizedJson(
      'POST',
      '/orders/$orderId/modifications/$modificationId/respond',
      body: {'decision': approve ? 'approve' : 'reject', 'note': note},
    );
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Respons perubahan order tidak sesuai.');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> createOrderModification(
    int restaurantId,
    int orderId, {
    required String reason,
    required List<Map<String, dynamic>> changes,
  }) async {
    final payload = await _authorizedJson(
      'POST',
      '/restaurants/$restaurantId/orders/$orderId/modifications',
      body: {'reason': reason, 'changes': changes},
    );
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Respons permintaan perubahan tidak sesuai.');
    }
    return Map<String, dynamic>.from(data);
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
    List<int> customizationOptionIds = const [],
  }) async {
    await _authorizedJson(
      'POST',
      '/cart/items',
      body: {
        'menu_item_id': menuItemId,
        'quantity': quantity,
        'customization_option_ids': customizationOptionIds,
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
  Future<List<Map<String, dynamic>>> sellerRestaurants({int perPage = 50}) {
    return _authorizedList('/restaurants', query: {'per_page': '$perPage'});
  }

  /// Detail satu restoran milik akun penjual.
  Future<Map<String, dynamic>> sellerRestaurant(int restaurantId) async {
    final payload = await _authorizedJson('GET', '/restaurants/$restaurantId');
    final data = payload['data'];
    final restaurant = data is Map ? data['restaurant'] : null;
    if (restaurant is! Map) {
      throw const ApiException('Respons detail restoran tidak sesuai.');
    }
    return Map<String, dynamic>.from(restaurant);
  }

  Future<List<Map<String, dynamic>>> sellerCourierApplications(
    int restaurantId,
  ) {
    return _authorizedList(
      '/restaurants/$restaurantId/couriers',
      query: {'per_page': '50'},
    );
  }

  Future<Map<String, dynamic>> createSellerCourierApplication({
    required int restaurantId,
    required String candidateName,
    required String phone,
    String? email,
    required String address,
    required String vehicleType,
    String? vehiclePlate,
    String? notes,
  }) async {
    final payload = await _authorizedJson(
      'POST',
      '/restaurants/$restaurantId/couriers',
      body: {
        'candidate_name': candidateName.trim(),
        'phone': phone.trim(),
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        'address': address.trim(),
        'vehicle_type': vehicleType,
        if (vehiclePlate != null && vehiclePlate.trim().isNotEmpty)
          'vehicle_plate': vehiclePlate.trim(),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Respons pengajuan kurir tidak sesuai.');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<void> cancelSellerCourierApplication(
    int restaurantId,
    int applicationId,
  ) async {
    await _authorizedJson(
      'POST',
      '/restaurants/$restaurantId/couriers/$applicationId/cancel',
    );
  }

  Future<List<Map<String, dynamic>>> courierApplications() =>
      _authorizedList('/courier/applications');

  Future<Map<String, dynamic>> confirmCourierApplication({
    required int applicationId,
    required String candidateName,
    required String address,
    required String vehicleType,
    String? vehiclePlate,
  }) async {
    final payload = await _authorizedJson(
      'PATCH',
      '/courier/applications/$applicationId/confirm',
      body: {
        'candidate_name': candidateName.trim(),
        'address': address.trim(),
        'vehicle_type': vehicleType,
        'vehicle_plate': vehiclePlate?.trim(),
      },
    );
    final data = payload['data'];
    if (data is! Map || data['application'] is! Map) {
      throw const ApiException('Respons konfirmasi kurir tidak sesuai.');
    }
    return Map<String, dynamic>.from(data['application'] as Map);
  }

  Future<Map<String, dynamic>> claimCourierApplication({
    required String token,
    required String phone,
    required String candidateName,
    required String email,
  }) async {
    final payload = await _publicJson(
      'POST',
      '/courier/applications/claim',
      body: {
        'token': token.trim(),
        'phone': phone.trim(),
        'candidate_name': candidateName.trim(),
        'email': email.trim(),
      },
    );
    final data = payload['data'];
    if (data is! Map || data['token'] is! String || data['user'] is! Map) {
      throw const ApiException('Respons onboarding kurir tidak sesuai.');
    }
    await saveToken(data['token'] as String);
    final recoveryToken = data['recovery_token'];
    if (recoveryToken is String && recoveryToken.isEmpty == false) {
      await saveCourierRecoveryToken(recoveryToken);
    }
    return Map<String, dynamic>.from(data);
  }

  /// Lanjutkan pengajuan yang sudah diklaim setelah sesi lama berakhir.
  /// Tidak membuat akun baru dan tidak mengubah identitas akun.
  Future<Map<String, dynamic>> resumeCourierApplication() async {
    final recoveryToken = await readCourierRecoveryToken();
    if (recoveryToken == null || recoveryToken.isEmpty) {
      throw const ApiException(
        'Sesi pengajuan tidak tersimpan. Masukkan kode undangan kembali.',
      );
    }
    final payload = await _publicJson(
      'POST',
      '/courier/applications/resume',
      body: {'recovery_token': recoveryToken},
    );
    final data = payload['data'];
    if (data is! Map ||
        data['token'] is! String ||
        data['user'] is! Map ||
        data['application'] is! Map) {
      throw const ApiException('Respons pemulihan pengajuan tidak sesuai.');
    }
    await saveToken(data['token'] as String);
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> activateCourierApplication({
    required int applicationId,
    required String activationToken,
    required String password,
    required String passwordConfirmation,
  }) async {
    final token = await readToken();
    final payload = await _send(
      'POST',
      '/courier/applications/$applicationId/activate',
      token: token,
      body: {
        'activation_token': activationToken.trim(),
        if (password.isNotEmpty) 'password': password,
        if (passwordConfirmation.isNotEmpty)
          'password_confirmation': passwordConfirmation,
      },
    );
    final data = payload['data'];
    if (data is! Map || data['token'] is! String || data['user'] is! Map) {
      throw const ApiException('Respons aktivasi kurir tidak sesuai.');
    }
    await saveToken(data['token'] as String);
    await clearCourierRecoveryToken();
    return Map<String, dynamic>.from(data['user'] as Map);
  }

  Future<Map<String, dynamic>> claimCourierApplicationForExisting({
    required String token,
    required String phone,
  }) async {
    final payload = await _authorizedJson(
      'POST',
      '/courier/applications/claim-existing',
      body: {'token': token.trim(), 'phone': phone.trim()},
    );
    final data = payload['data'];
    if (data is! Map || data['application'] is! Map) {
      throw const ApiException('Respons claim akun existing tidak sesuai.');
    }
    return Map<String, dynamic>.from(data['application'] as Map);
  }

  /// Daftar pesanan pada restoran milik penjual.
  Future<List<Map<String, dynamic>>> sellerOrders(
    int restaurantId, {
    String? status,
    int perPage = 50,
  }) {
    return _authorizedList(
      '/restaurants/$restaurantId/orders',
      query: {
        'per_page': '$perPage',
        if (status != null && status.isNotEmpty) 'status': status,
      },
    );
  }

  /// Detail satu pesanan pada restoran milik penjual.
  Future<Map<String, dynamic>> sellerOrder(
    int restaurantId,
    int orderId,
  ) async {
    final payload = await _authorizedJson(
      'GET',
      '/restaurants/$restaurantId/orders/$orderId',
    );
    final data = payload['data'];
    final order = data is Map ? data['order'] : null;
    if (order is! Map) {
      throw const ApiException('Respons detail pesanan tidak sesuai.');
    }
    return Map<String, dynamic>.from(order);
  }

  /// Perbarui profil/pengaturan toko milik penjual.
  Future<Map<String, dynamic>> sellerUpdateRestaurant({
    required int restaurantId,
    required Map<String, dynamic> details,
    String? logoPath,
    String? coverPath,
  }) async {
    final hasFiles = logoPath != null || coverPath != null;
    final payload = hasFiles
        ? await _authorizedMultipart(
            '/restaurants/$restaurantId',
            details: details,
            method: 'PATCH',
            clearNullKeys: const {
              'description',
              'email',
              'district',
              'postal_code',
            },
            files: {'logo': ?logoPath, 'cover_image': ?coverPath},
          )
        : await _authorizedJson(
            'PATCH',
            '/restaurants/$restaurantId',
            body: details,
          );
    final data = payload['data'];
    final restaurant = data is Map ? data['restaurant'] : null;
    if (restaurant is! Map) {
      throw const ApiException('Respons profil toko tidak sesuai.');
    }
    return Map<String, dynamic>.from(restaurant);
  }

  /// Daftar menu milik penjual, termasuk menu yang disembunyikan.
  Future<List<Map<String, dynamic>>> sellerMenuItems(
    int restaurantId, {
    int perPage = 100,
  }) {
    return _authorizedList(
      '/restaurants/$restaurantId/menu-items',
      query: {'per_page': '$perPage'},
    );
  }

  Future<Map<String, dynamic>> createSellerMenuItem({
    required int restaurantId,
    required Map<String, dynamic> details,
    String? imagePath,
  }) async {
    final payload = imagePath != null
        ? await _authorizedMultipart(
            '/restaurants/$restaurantId/menu-items',
            details: details,
            clearNullKeys: const {'stock', 'description'},
            files: {'image': imagePath},
          )
        : await _authorizedJson(
            'POST',
            '/restaurants/$restaurantId/menu-items',
            body: details,
          );
    return _menuFrom(payload);
  }

  Future<Map<String, dynamic>> updateSellerMenuItem({
    required int restaurantId,
    required int menuItemId,
    required Map<String, dynamic> details,
    String? imagePath,
  }) async {
    final payload = imagePath != null
        ? await _authorizedMultipart(
            '/restaurants/$restaurantId/menu-items/$menuItemId',
            details: details,
            method: 'PATCH',
            clearNullKeys: const {'stock', 'description'},
            files: {'image': imagePath},
          )
        : await _authorizedJson(
            'PATCH',
            '/restaurants/$restaurantId/menu-items/$menuItemId',
            body: details,
          );
    return _menuFrom(payload);
  }

  Future<void> deleteSellerMenuItem({
    required int restaurantId,
    required int menuItemId,
  }) async {
    await _authorizedJson(
      'DELETE',
      '/restaurants/$restaurantId/menu-items/$menuItemId',
    );
  }

  Future<Map<String, dynamic>> sellerMenuItem({
    required int restaurantId,
    required int menuItemId,
  }) async {
    final payload = await _authorizedJson(
      'GET',
      '/restaurants/$restaurantId/menu-items/$menuItemId',
    );
    final data = payload['data'];
    final menu = data is Map ? data['menu'] : null;
    if (menu is! Map) throw const ApiException('Respons menu tidak sesuai.');
    return Map<String, dynamic>.from(menu);
  }

  Future<void> updateSellerMenuCustomizations({
    required int restaurantId,
    required int menuItemId,
    required List<Map<String, dynamic>> groups,
  }) async {
    await _authorizedJson(
      'PUT',
      '/restaurants/$restaurantId/menu-items/$menuItemId/customization-groups',
      body: {'groups': groups},
    );
  }

  Future<Map<String, dynamic>> sellerReviews(int restaurantId) async {
    final payload = await _authorizedJson(
      'GET',
      '/restaurants/$restaurantId/reviews',
    );
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Respons ulasan tidak sesuai.');
    }

    final reviews = _rows({'data': data['reviews']});
    final summary = data['summary'];

    return {
      'reviews': reviews,
      'summary': summary is Map
          ? Map<String, dynamic>.from(summary)
          : <String, dynamic>{},
    };
  }

  Future<Map<String, dynamic>> replySellerReview({
    required int restaurantId,
    required int reviewId,
    required String reply,
  }) async {
    final payload = await _authorizedJson(
      'PATCH',
      '/restaurants/$restaurantId/reviews/$reviewId/reply',
      body: {'reply': reply},
    );
    final data = payload['data'];
    final review = data is Map ? data['review'] : null;
    if (review is! Map) {
      throw const ApiException('Respons balasan ulasan tidak sesuai.');
    }
    return Map<String, dynamic>.from(review);
  }

  Future<Map<String, dynamic>> sellerEarnings(int restaurantId) async {
    final payload = await _authorizedJson(
      'GET',
      '/restaurants/$restaurantId/earnings',
    );
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Respons pendapatan tidak sesuai.');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> requestSellerPayout({
    required int restaurantId,
    required int amount,
    String? idempotencyKey,
  }) async {
    final headers = <String, String>{};
    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      headers['Idempotency-Key'] = idempotencyKey;
    }

    final payload = await _authorizedJson(
      'POST',
      '/restaurants/$restaurantId/payouts',
      body: {'amount': amount},
      headers: headers,
    );
    final data = payload['data'];
    final payout = data is Map ? data['payout'] : null;
    if (payout is! Map) {
      throw const ApiException('Respons pencairan saldo tidak sesuai.');
    }
    return Map<String, dynamic>.from(payout);
  }

  Map<String, dynamic> _menuFrom(Map<String, dynamic> payload) {
    final data = payload['data'];
    final menu = data is Map ? data['menu'] : null;
    if (menu is! Map) {
      throw const ApiException('Respons menu tidak sesuai.');
    }
    return Map<String, dynamic>.from(menu);
  }

  /// Jalankan aksi status yang disediakan endpoint penjual.
  Future<Map<String, dynamic>> sellerOrderAction({
    required int restaurantId,
    required int orderId,
    required String action,
    String? reason,
  }) async {
    const allowedActions = {
      'confirm',
      'reject',
      'preparing',
      'ready',
      'pickup-complete',
      'start-delivery',
      'delivery-complete',
    };
    if (!allowedActions.contains(action)) {
      throw const ApiException('Aksi pesanan tidak dikenal.');
    }

    final payload = await _authorizedJson(
      'PATCH',
      '/restaurants/$restaurantId/orders/$orderId/$action',
      body: action == 'reject' && reason != null && reason.trim().isNotEmpty
          ? {'reason': reason.trim()}
          : null,
    );
    final data = payload['data'];
    final order = data is Map ? data['order'] : null;
    if (order is! Map) {
      throw const ApiException('Respons perubahan pesanan tidak sesuai.');
    }
    return Map<String, dynamic>.from(order);
  }

  /// Ambil profil kurir.
  Future<Map<String, dynamic>> courierProfile() async {
    final payload = await _authorizedJson('GET', '/courier/profile');
    final data = payload['data'];
    final profile = data is Map ? data['courier_profile'] : null;
    if (profile is! Map) {
      throw const ApiException('Respons profil kurir tidak sesuai.');
    }
    return Map<String, dynamic>.from(profile);
  }

  /// Buat profil kurir.
  Future<Map<String, dynamic>> createCourierProfile({
    required Map<String, dynamic> details,
  }) async {
    final payload = await _authorizedJson(
      'POST',
      '/courier/profile',
      body: details,
    );
    final data = payload['data'];
    final profile = data is Map ? data['courier_profile'] : null;
    if (profile is! Map) {
      throw const ApiException('Respons profil kurir tidak sesuai.');
    }
    return Map<String, dynamic>.from(profile);
  }

  /// Perbarui profil kurir.
  Future<Map<String, dynamic>> updateCourierProfile({
    required Map<String, dynamic> details,
  }) async {
    final payload = await _authorizedJson(
      'PATCH',
      '/courier/profile',
      body: details,
    );
    final data = payload['data'];
    final profile = data is Map ? data['courier_profile'] : null;
    if (profile is! Map) {
      throw const ApiException('Respons profil kurir tidak sesuai.');
    }
    return Map<String, dynamic>.from(profile);
  }

  /// Ubah status ketersediaan kurir.
  Future<Map<String, dynamic>> updateCourierAvailability(
    String availabilityStatus,
  ) async {
    const allowedStatuses = {'available', 'offline'};
    if (!allowedStatuses.contains(availabilityStatus)) {
      throw const ApiException('Status ketersediaan kurir tidak dikenal.');
    }

    final payload = await _authorizedJson(
      'PATCH',
      '/courier/availability',
      body: {'availability_status': availabilityStatus},
    );
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Respons status kurir tidak sesuai.');
    }
    return Map<String, dynamic>.from(data);
  }

  /// Daftar penugasan kurir.
  Future<List<Map<String, dynamic>>> courierAssignments({
    int perPage = 15,
    String scope = 'active',
    String? status,
  }) {
    final query = <String, String>{'per_page': '$perPage', 'scope': scope};
    if (status != null) {
      query['status'] = status;
    }
    return _authorizedList('/courier/assignments', query: query);
  }

  Future<Map<String, dynamic>> courierSummary() async {
    final payload = await _authorizedJson(
      'GET',
      '/courier/assignments/summary',
    );
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Respons ringkasan kurir tidak sesuai.');
    }
    return Map<String, dynamic>.from(data);
  }

  /// Jalankan aksi pada penugasan kurir.
  Future<Map<String, dynamic>> courierAssignmentAction({
    required int assignmentId,
    required String action,
  }) async {
    const allowedActions = {
      'accept',
      'reject',
      'pickup',
      'start-delivery',
      'complete',
    };
    if (!allowedActions.contains(action)) {
      throw const ApiException('Aksi penugasan kurir tidak dikenal.');
    }

    final payload = await _authorizedJson(
      'PATCH',
      '/courier/assignments/$assignmentId/$action',
    );
    final data = payload['data'];
    final assignment = data is Map ? data['assignment'] : null;
    if (assignment is! Map) {
      throw const ApiException('Respons penugasan kurir tidak sesuai.');
    }
    return Map<String, dynamic>.from(assignment);
  }

  Future<Map<String, dynamic>> uploadCourierProof({
    required int assignmentId,
    required String filePath,
  }) async {
    final payload = await _authorizedMultipart(
      '/courier/assignments/$assignmentId/proof',
      details: const {},
      files: {'proof': filePath},
    );
    final data = payload['data'];
    final proof = data is Map ? data['proof'] : null;
    if (proof is! Map) {
      throw const ApiException('Respons bukti pengantaran tidak sesuai.');
    }
    return Map<String, dynamic>.from(proof);
  }

  Future<Map<String, dynamic>> courierEarningsSummary() async {
    final payload = await _authorizedJson('GET', '/courier/earnings/summary');
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Respons pendapatan kurir tidak sesuai.');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<List<Map<String, dynamic>>> courierEarnings({int perPage = 15}) =>
      _authorizedList('/courier/earnings', query: {'per_page': '$perPage'});

  Future<List<Map<String, dynamic>>> courierPayments({int perPage = 15}) =>
      _authorizedList(
        '/courier/earnings/payments',
        query: {'per_page': '$perPage'},
      );

  Future<List<int>> orderProofBytes(int assignmentId) async {
    final token = await readToken();
    if (token == null || token.isEmpty) {
      throw const ApiException('Sesi tidak ditemukan. Silakan login.');
    }
    final response = await _client
        .get(
          Uri.parse('$baseUrl/delivery-assignments/$assignmentId/proof/file'),
          headers: {'Accept': 'image/*', 'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        'Bukti pengantaran belum dapat dimuat.',
        statusCode: response.statusCode,
      );
    }
    return response.bodyBytes;
  }

  /// Daftar notifikasi akun beserta jumlah yang belum dibaca.
  Future<Map<String, dynamic>> notifications({int page = 1}) async {
    final payload = await _authorizedJson(
      'GET',
      '/notifications',
      query: {'page': '$page'},
    );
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
      'current_page': data is Map ? data['current_page'] : 1,
      'last_page': data is Map ? data['last_page'] : 1,
    };
  }

  Future<void> markNotificationRead(String notificationId) async {
    await _authorizedJson('PATCH', '/notifications/$notificationId/read');
  }

  Future<void> markAllNotificationsRead() async {
    await _authorizedJson('PATCH', '/notifications/read-all');
  }

  Future<Map<String, dynamic>> sellerAnalytics({
    required int restaurantId,
    DateTime? from,
    DateTime? to,
  }) async {
    final query = <String, String>{};
    if (from != null) query['from'] = from.toIso8601String().substring(0, 10);
    if (to != null) query['to'] = to.toIso8601String().substring(0, 10);
    final payload = await _authorizedJson(
      'GET',
      '/restaurants/$restaurantId/analytics',
      query: query,
    );
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Respons analitik penjual tidak sesuai.');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> courierTracking(int orderId) async {
    final payload = await _authorizedJson('GET', '/orders/$orderId/tracking');
    final data = payload['data'];
    if (data is! Map) {
      throw const ApiException('Respons lokasi kurir tidak sesuai.');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<void> updateCourierLocation({
    required int assignmentId,
    required double latitude,
    required double longitude,
    DateTime? reportedAt,
  }) async {
    await _authorizedJson(
      'POST',
      '/courier/assignments/$assignmentId/location',
      body: {
        'latitude': latitude,
        'longitude': longitude,
        'reported_at': (reportedAt ?? DateTime.now()).toUtc().toIso8601String(),
      },
    );
  }

  Future<Map<String, dynamic>> chatConversations({
    int page = 1,
    int perPage = 20,
  }) async {
    return _authorizedJson(
      'GET',
      '/chat/conversations',
      query: {'page': '$page', 'per_page': '$perPage'},
    );
  }

  Future<Map<String, dynamic>> chatMessages(
    int orderId, {
    int page = 1,
    int? beforeId,
  }) async {
    return _authorizedJson(
      'GET',
      '/orders/$orderId/chat',
      query: {
        'page': '$page',
        if (beforeId != null) 'before_id': '$beforeId',
        'per_page': '30',
      },
    );
  }

  Future<Map<String, dynamic>> sendChatMessage(
    int orderId, {
    required String body,
    required String clientMessageId,
  }) async {
    return _authorizedJson(
      'POST',
      '/orders/$orderId/chat/messages',
      body: {'body': body, 'client_message_id': clientMessageId},
    );
  }

  Future<void> updateChatReceipt(int orderId, {required bool read}) async {
    await _authorizedJson(
      'POST',
      '/orders/$orderId/chat/${read ? 'read' : 'delivered'}',
    );
  }

  Future<void> updateChatTyping(int orderId, {required bool typing}) async {
    await _authorizedJson(
      'POST',
      '/orders/$orderId/chat/typing',
      body: {'typing': typing},
    );
  }

  Future<Map<String, dynamic>> broadcastAuth({
    required String socketId,
    required String channelName,
  }) async {
    final token = await readToken();
    if (token == null || token.isEmpty) {
      throw const ApiException('Sesi tidak ditemukan. Silakan login.');
    }
    final base = Uri.parse(baseUrl);
    final response = await _client
        .post(
          base.replace(path: '/broadcasting/auth'),
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'socket_id': socketId,
            'channel_name': channelName,
          }),
        )
        .timeout(const Duration(seconds: 15));
    return _handleResponse(response);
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
    Map<String, String>? headers,
  }) async {
    final token = await readToken();
    if (token == null || token.isEmpty) {
      throw const ApiException('Sesi tidak ditemukan. Silakan login.');
    }

    return _send(
      method,
      path,
      body: body,
      query: query,
      token: token,
      extraHeaders: headers,
    );
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    required String? token,
    Map<String, dynamic>? body,
    Map<String, String>? query,
    Map<String, String>? extraHeaders,
  }) async {
    final uri = Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: query == null || query.isEmpty ? null : query);
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
      ...?extraHeaders,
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
    } on TimeoutException {
      throw const ApiException(
        'Koneksi timeout. Server terlalu lama merespons.',
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException(
        'Tidak dapat terhubung ke server. Periksa koneksi API.',
      );
    }

    return _handleResponse(
      response,
      triggerUnauthorized: token != null && path != '/auth/logout',
    );
  }

  Map<String, dynamic> _handleResponse(
    http.Response response, {
    bool triggerUnauthorized = false,
  }) {
    final payload = _decode(response);
    if (response.statusCode == 401 && triggerUnauthorized) {
      clearToken();
      onUnauthorized?.call();
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _errorMessage(payload),
        statusCode: response.statusCode,
      );
    }

    return payload;
  }

  Future<Map<String, dynamic>> _authorizedMultipart(
    String path, {
    required Map<String, dynamic> details,
    Map<String, String> files = const {},
    Set<String> clearNullKeys = const {},
    String method = 'POST',
  }) async {
    final token = await readToken();
    if (token == null || token.isEmpty) {
      throw const ApiException('Sesi tidak ditemukan. Silakan login.');
    }

    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl$path'))
      ..headers['Accept'] = 'application/json'
      ..headers['Authorization'] = 'Bearer $token'
      ..fields['_method'] = method;

    for (final entry in details.entries) {
      final value = entry.value;
      if (value == null) {
        if (clearNullKeys.contains(entry.key)) {
          request.fields[entry.key] = '';
        }
        continue;
      }
      request.fields[entry.key] = switch (value) {
        bool v => v ? '1' : '0',
        List() || Map() => jsonEncode(value),
        _ => value.toString(),
      };
    }

    for (final entry in files.entries) {
      request.files.add(
        await http.MultipartFile.fromPath(entry.key, entry.value),
      );
    }

    late final http.Response response;
    try {
      final streamed = await request.send().timeout(
        const Duration(seconds: 30),
      );
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const ApiException(
        'Unggahan timeout. Periksa koneksi lalu coba lagi.',
      );
    } catch (_) {
      throw const ApiException(
        'Tidak dapat terhubung ke server. Periksa koneksi API.',
      );
    }

    return _handleResponse(response, triggerUnauthorized: true);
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
