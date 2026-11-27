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

  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _tokenKey = 'laparbet_access_token';

  final http.Client _client = http.Client();

  Future<String?> readToken() => _storage.read(key: _tokenKey);

  Future<void> saveToken(String token) =>
      _storage.write(key: _tokenKey, value: token);

  Future<void> clearToken() => _storage.delete(key: _tokenKey);

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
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
    await saveToken(token);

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

  Future<http.Response> _authorizedPost(String path) async {
    final token = await readToken();
    if (token == null || token.isEmpty) {
      throw const ApiException('Sesi tidak ditemukan. Silakan login.');
    }

    return _client.post(
      Uri.parse('$baseUrl$path'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer $token'},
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
