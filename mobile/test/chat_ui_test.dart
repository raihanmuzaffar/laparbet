import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:laparbet/features/chat/chat_conversations_screen.dart';
import 'package:laparbet/features/chat/chat_screen.dart';
import 'package:laparbet/services/api_client.dart';

void main() {
  testWidgets('conversation list loads real order thread and opens chat', (tester) async {
    final client = ApiClient.instance;
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/chat/conversations')) {
        return http.Response(jsonEncode({'data': {'current_page': 1, 'last_page': 1, 'data': [_conversation]}}), 200);
      }
      if (request.url.path.endsWith('/auth/me')) return http.Response(jsonEncode({'data': {'user': {'id': 20, 'name': 'Customer'}}}), 200);
      if (request.url.path.endsWith('/orders/77/chat')) return http.Response(jsonEncode({'data': {'room': {'id': 4, 'status': 'active'}, 'messages': {'data': [_message], 'current_page': 1, 'last_page': 1}}}), 200);
      return http.Response(jsonEncode({'message': 'ok'}), 200);
    });
    final previousClient = client.replaceClientForTest(mock);
    final previousToken = client.setSessionTokenForTest('chat-ui-test');
    addTearDown(() { client.replaceClientForTest(previousClient); client.setSessionTokenForTest(previousToken); mock.close(); });

    await tester.pumpWidget(const MaterialApp(home: ChatConversationsScreen()));
    await _pumpForNetwork(tester);
    expect(find.textContaining('Order #77'), findsOneWidget);
    expect(find.text('Saya butuh bantuan'), findsOneWidget);
    await tester.tap(find.textContaining('Order #77'));
    await _pumpForNetwork(tester);
    expect(find.text('Order #77'), findsOneWidget);
    expect(find.text('Saya butuh bantuan'), findsWidgets);
  });

  testWidgets('failed send can retry with the same client message id', (tester) async {
    final client = ApiClient.instance;
    final sentRequests = <http.Request>[];
    var failFirstSend = true;
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/auth/me')) return http.Response(jsonEncode({'data': {'user': {'id': 20, 'name': 'Customer'}}}), 200);
      if (request.url.path.endsWith('/orders/77/chat')) return http.Response(jsonEncode({'data': {'room': {'id': 4, 'status': 'active'}, 'messages': {'data': [], 'current_page': 1, 'last_page': 1}}}), 200);
      if (request.url.path.endsWith('/orders/77/chat/messages')) {
        sentRequests.add(request);
        if (failFirstSend) { failFirstSend = false; return http.Response(jsonEncode({'message': 'offline'}), 503); }
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'data': {'message': {'id': 90, 'chat_room_id': 4, 'sender': {'id': 20, 'name': 'Customer'}, 'sender_id': 20, 'body': payload['body'], 'client_message_id': payload['client_message_id'], 'created_at': DateTime.now().toIso8601String()}}}), 201);
      }
      return http.Response(jsonEncode({'message': 'ok'}), 200);
    });
    final previousClient = client.replaceClientForTest(mock);
    final previousToken = client.setSessionTokenForTest('chat-retry-test');
    addTearDown(() { client.replaceClientForTest(previousClient); client.setSessionTokenForTest(previousToken); mock.close(); });

    await tester.pumpWidget(const MaterialApp(home: ChatScreen(orderId: 77, orderLabel: 'Chat terkait')));
    await _pumpForNetwork(tester);
    await tester.enterText(find.byType(TextField), 'Halo lagi');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await _pumpForNetwork(tester);
    expect(find.textContaining('Gagal · tekan untuk mencoba lagi'), findsOneWidget);
    await tester.tap(find.textContaining('Gagal · tekan untuk mencoba lagi'));
    await _pumpForNetwork(tester);
    expect(sentRequests, hasLength(2));
    final first = jsonDecode(sentRequests.first.body) as Map<String, dynamic>;
    final retry = jsonDecode(sentRequests.last.body) as Map<String, dynamic>;
    expect(retry['client_message_id'], first['client_message_id']);
    expect(retry['body'], first['body']);
    expect(find.text('Halo lagi'), findsWidgets);
  });

  testWidgets('polling fallback displays messages received while realtime is unavailable', (tester) async {
    final client = ApiClient.instance;
    var historyCalls = 0;
    var readReceiptSent = false;
    final incoming = {..._message, 'id': 6, 'body': 'Pesan masuk saat polling', 'created_at': '2026-11-30T08:01:00Z'};
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/auth/me')) return http.Response(jsonEncode({'data': {'user': {'id': 20, 'name': 'Customer'}}}), 200);
      if (request.url.path.endsWith('/orders/77/chat')) {
        historyCalls++;
        final rows = historyCalls == 1 ? <Map<String, dynamic>>[] : [incoming];
        return http.Response(jsonEncode({'data': {'room': {'id': 4, 'status': 'active'}, 'messages': {'data': rows, 'current_page': 1, 'last_page': 1}}}), 200);
      }
      if (request.url.path.endsWith('/orders/77/chat/read')) readReceiptSent = true;
      return http.Response(jsonEncode({'message': 'ok'}), 200);
    });
    final previousClient = client.replaceClientForTest(mock);
    final previousToken = client.setSessionTokenForTest('chat-polling-test');
    addTearDown(() { client.replaceClientForTest(previousClient); client.setSessionTokenForTest(previousToken); mock.close(); });

    await tester.pumpWidget(const MaterialApp(home: ChatScreen(orderId: 77, orderLabel: 'Order #77')));
    await _pumpForNetwork(tester);
    await tester.pump(const Duration(seconds: 10));
    await _pumpForNetwork(tester);
    expect(find.text('Pesan masuk saat polling'), findsOneWidget);
    expect(readReceiptSent, isTrue);
  });
}

const _conversation = {
  'room_id': 4,
  'order_id': 77,
  'room_status': 'active',
  'order': {'id': 77, 'number': 'Order #77', 'status': 'preparing', 'restaurant': 'Dapur LAPARBET'},
  'counterpart': {'id': 8, 'name': 'Dapur LAPARBET'},
  'last_message': {'id': 5, 'sender_id': 8, 'body': 'Saya butuh bantuan', 'created_at': '2026-11-30T08:00:00Z'},
  'unread_count': 1,
};

Future<void> _pumpForNetwork(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _message = {
  'id': 5,
  'chat_room_id': 4,
  'sender_id': 8,
  'sender': {'id': 8, 'name': 'Dapur LAPARBET'},
  'body': 'Saya butuh bantuan',
  'type': 'text',
  'client_message_id': null,
  'created_at': '2026-11-30T08:00:00Z',
  'delivered_at': null,
  'read_at': null,
};
