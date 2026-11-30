import 'dart:math';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/material.dart';

import '../features/orders/screens/order_detail_screen.dart';
import '../features/chat/chat_screen.dart';

import 'api_client.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {
    return;
  }
}

class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();
  static const _storage = FlutterSecureStorage();
  static const _installationKey = 'laparbet_installation_id';
  final _local = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _enabled = true;
  RemoteMessage? _pendingTap;

  @visibleForTesting
  void setEnabledForTest(bool value) {
    _enabled = value;
  }

  Future<void> initialize() async {
    if (!_enabled || _ready || kIsWeb) return;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      await _local.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
        onDidReceiveNotificationResponse: (response) {
          final raw = response.payload;
          if (raw != null) {
            try {
              _pendingTap = RemoteMessage(
                data: Map<String, dynamic>.from(jsonDecode(raw) as Map),
              );
            } catch (_) {}
          }
        },
      );
      _pendingTap = await FirebaseMessaging.instance.getInitialMessage();
      FirebaseMessaging.onMessage.listen(_showForeground);
      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        _pendingTap = message;
      });
      FirebaseMessaging.instance.onRegistered.listen(
        (token) => register(token: token),
      );
      await FirebaseMessaging.instance.register();
      _ready = true;
    } catch (error) {
      debugPrint('FCM belum aktif: $error');
    }
  }

  Future<void> registerCurrentToken() async {
    if (!_enabled) return;
    if (!_ready) await initialize();
    if (!_ready) return;
    try {
      await FirebaseMessaging.instance.register();
    } catch (error) {
      debugPrint('Pendaftaran token FCM gagal: $error');
    }
  }

  Future<void> register({required String token}) async {
    final id = await _installationId();
    try {
      await ApiClient.instance.registerFcmToken(
        token: token,
        installationId: id,
      );
    } catch (error) {
      debugPrint('Pendaftaran token FCM tertunda: $error');
    }
  }

  Future<void> unregister() async {
    if (!_enabled) return;
    try {
      final id = await _storage.read(key: _installationKey);
      if (id != null) {
        await ApiClient.instance.unregisterFcmToken(installationId: id);
      }
    } catch (_) {}
  }

  Future<void> openPending(NavigatorState? navigator) async {
    final message = _pendingTap;
    if (message == null || navigator == null) return;
    _pendingTap = null;
    final type = message.data['resource_type']?.toString();
    final id = int.tryParse(message.data['resource_id']?.toString() ?? '');
    if (type == 'order' && id != null) {
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => OrderDetailScreen(orderId: id)),
      );
    } else if (type == 'chat' && id != null) {
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              ChatScreen(orderId: id, orderLabel: 'Chat pesanan #$id'),
        ),
      );
    }
  }

  Future<String> _installationId() async {
    final existing = await _storage.read(key: _installationKey);
    if (existing != null) return existing;
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final id =
        '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
    await _storage.write(key: _installationKey, value: id);
    return id;
  }

  Future<void> _showForeground(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;
    await _local.show(
      notification.hashCode,
      notification.title,
      notification.body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'laparbet_updates',
          'Pembaruan LAPARBET',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: jsonEncode(message.data),
    );
  }
}
