import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../services/api_client.dart';

class ChatRealtimeClient {
  ChatRealtimeClient({required this.orderId, required this.onMessage, required this.onTyping, required this.onReceipt, required this.onState});
  final int orderId;
  final ValueChanged<Map<String, dynamic>> onMessage;
  final ValueChanged<Map<String, dynamic>> onTyping;
  final ValueChanged<Map<String, dynamic>> onReceipt;
  final ValueChanged<String> onState;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retry;
  bool _disposed = false;
  bool _connecting = false;
  int _attempt = 0;
  String? _socketId;
  static const _key = String.fromEnvironment('REVERB_APP_KEY');
  static const _host = String.fromEnvironment('REVERB_HOST', defaultValue: '10.0.2.2');
  static const _port = int.fromEnvironment('REVERB_PORT', defaultValue: 8080);

  bool get configured => _key.isNotEmpty;

  Future<void> connect() async {
    if (_disposed || _connecting || _channel != null) return;
    if (!configured) { onState('Polling'); return; }
    _connecting = true;
    onState(_attempt == 0 ? 'Menyambungkan' : 'Menyambungkan ulang');
    try {
      final channel = WebSocketChannel.connect(Uri(scheme: 'ws', host: _host, port: _port, path: '/app/$_key', queryParameters: const {'protocol': '7', 'client': 'js', 'version': '8.4.0', 'flash': 'false'}));
      _channel = channel;
      await channel.ready.timeout(const Duration(seconds: 8));
      _subscription = channel.stream.listen(_handle, onError: (_) => _lost(), onDone: _lost, cancelOnError: true);
    } catch (_) { _lost(); } finally { _connecting = false; }
  }

  Future<void> _handle(dynamic raw) async {
    try {
      final frame = jsonDecode(raw as String) as Map<String, dynamic>;
      final event = frame['event']?.toString();
      final data = frame['data'] is String ? jsonDecode(frame['data'] as String) : frame['data'];
      if (event == 'pusher:connection_established') {
        _socketId = (data as Map)['socket_id']?.toString();
        await _subscribe();
      } else if (event == 'pusher_internal:subscription_succeeded') {
        _attempt = 0; onState('Terhubung');
      } else if (event == 'chat.message.sent' && data is Map && data['message'] is Map) {
        onMessage(Map<String, dynamic>.from(data['message'] as Map));
      } else if (event == 'chat.typing' && data is Map) {
        onTyping(Map<String, dynamic>.from(data));
      } else if (event == 'chat.receipt.updated' && data is Map) {
        onReceipt(Map<String, dynamic>.from(data));
      } else if (event == 'pusher:error') {
        onState('Koneksi realtime bermasalah'); _lost();
      } else if (event == 'pusher:ping') {
        _channel?.sink.add(jsonEncode({'event': 'pusher:pong', 'data': {}}));
      }
    } catch (_) { /* Ignore malformed frames and keep the connection alive. */ }
  }

  Future<void> _subscribe() async {
    final socket = _socketId;
    if (socket == null) return;
    try {
      final auth = await ApiClient.instance.broadcastAuth(socketId: socket, channelName: 'private-orders.$orderId');
      final data = auth['data'] is Map ? auth['data'] as Map : auth;
      final signature = data['auth']?.toString() ?? auth['auth']?.toString();
      if (signature == null) throw const ApiException('Otorisasi chat realtime tidak tersedia.');
      _channel?.sink.add(jsonEncode({'event': 'pusher:subscribe', 'data': {'channel': 'private-orders.$orderId', 'auth': signature}}));
    } catch (_) { onState('Polling · autentikasi realtime gagal'); }
  }

  void _lost() {
    if (_disposed) return;
    _socketId = null; onState('Terputus · mencoba kembali');
    _subscription?.cancel(); _subscription = null;
    final previous = _channel; _channel = null; previous?.sink.close();
    final seconds = 1 << _attempt.clamp(0, 4).toInt(); _attempt++;
    _retry?.cancel(); _retry = Timer(Duration(seconds: seconds), connect);
  }

  Future<void> dispose() async {
    _disposed = true; _retry?.cancel(); await _subscription?.cancel(); await _channel?.sink.close();
  }
}
