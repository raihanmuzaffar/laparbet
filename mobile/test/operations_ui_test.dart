import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:laparbet/features/courier/screens/courier_dashboard_screen.dart';
import 'package:laparbet/features/profile/screens/notifications_screen.dart';
import 'package:laparbet/features/seller/screens/seller_analytics_screen.dart';
import 'package:laparbet/services/api_client.dart';

Future<void> _withResponse(
  WidgetTester tester,
  Map<String, dynamic> response,
  Widget child,
) async {
  final client = ApiClient.instance;
  final mock = MockClient(
    (_) async => http.Response(jsonEncode(response), 200),
  );
  final oldClient = client.replaceClientForTest(mock);
  final oldToken = client.setSessionTokenForTest('ui-test-token');
  await tester.pumpWidget(MaterialApp(home: child));
  await tester.pumpAndSettle();
  client.replaceClientForTest(oldClient);
  client.setSessionTokenForTest(oldToken);
  mock.close();
}

void main() {
  testWidgets('notification center renders its empty state and unread badge', (
    tester,
  ) async {
    final client = ApiClient.instance;
    final mock = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'data': {'data': [], 'current_page': 1, 'last_page': 1},
          'unread_count': 4,
        }),
        200,
      ),
    );
    final oldClient = client.replaceClientForTest(mock);
    final oldToken = client.setSessionTokenForTest('notification-ui-token');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(actions: [NotificationIconButton(onPressed: () {})]),
          body: const NotificationsScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Belum ada notifikasi'), findsOneWidget);
    client.replaceClientForTest(oldClient);
    client.setSessionTokenForTest(oldToken);
    mock.close();
  });

  testWidgets(
    'seller analytics shows split COD and Midtrans values with top products',
    (tester) async {
      await _withResponse(tester, {
        'data': {
          'total_orders': 2,
          'completed_orders': 2,
          'cancelled_orders': 0,
          'sales_subtotal': 100000,
          'eligible_midtrans': 70000,
          'cod_revenue': 30000,
          'payout_total': 50000,
          'withdrawable_balance': 20000,
          'average_order_value': 50000,
          'orders_by_status': {'delivered': 2},
          'sales_trend': [
            {'day': '2026-11-29', 'revenue': 100000, 'orders': 2},
          ],
          'top_products': [
            {'name': 'Nasi Goreng', 'quantity_sold': 2, 'subtotal': 100000},
          ],
        },
      }, const SellerAnalyticsScreen(restaurantId: 9));
      expect(find.text('COD (terpisah)'), findsOneWidget);
      expect(find.text('Midtrans eligible'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Nasi Goreng'), 300);
      expect(find.text('Nasi Goreng'), findsOneWidget);
    },
  );

  testWidgets(
    'courier dashboard has an empty state without starting GPS updates',
    (tester) async {
      await _withResponse(tester, {
        'data': {'data': [], 'current_page': 1, 'last_page': 1},
      }, const CourierDashboardScreen(onLogout: _noop));
      expect(find.text('Belum ada tugas pengantaran.'), findsOneWidget);
    },
  );

  testWidgets(
    'courier dashboard exposes work tabs and backend availability state',
    (tester) async {
      final client = ApiClient.instance;
      final mock = MockClient((request) async {
        if (request.url.path.endsWith('/summary')) {
          return http.Response(
            jsonEncode({
              'data': {
                'user': {'name': 'Budi', 'email': 'budi@example.test'},
                'courier_profile': {
                  'availability_status': 'available',
                  'is_verified': true,
                  'vehicle_type': 'motorcycle',
                },
                'active_count': 0,
                'offered_count': 1,
                'completed_today': 2,
                'recent_activity': [],
              },
            }),
            200,
          );
        }
        if (request.url.queryParameters['scope'] == 'history') {
          return http.Response(
            jsonEncode({
              'data': {'data': [], 'current_page': 1, 'last_page': 1},
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'data': {
              'data': [
                {
                  'id': 10,
                  'status': 'offered',
                  'order': {
                    'id': 42,
                    'order_number': 'LB-42',
                    'delivery_address': 'Jl. Test',
                  },
                },
              ],
              'current_page': 1,
              'last_page': 1,
            },
          }),
          200,
        );
      });
      final oldClient = client.replaceClientForTest(mock);
      final oldToken = client.setSessionTokenForTest('courier-ui-token');
      await tester.pumpWidget(
        MaterialApp(home: const CourierDashboardScreen(onLogout: _noop)),
      );
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('Halo, Budi'), findsOneWidget);
      expect(find.text('Terima pengantaran'), findsOneWidget);
      await tester.tap(find.text('Pesanan').last);
      await tester.pump();
      expect(find.text('Tawaran dan tugas saya'), findsOneWidget);
      await tester.tap(find.text('Pengantaran').last);
      await tester.pump();
      expect(find.text('Belum ada pengantaran aktif'), findsOneWidget);
      await tester.tap(find.text('Profil').last);
      await tester.pump();
      expect(find.text('Status akun'), findsOneWidget);
      client.replaceClientForTest(oldClient);
      client.setSessionTokenForTest(oldToken);
      mock.close();
    },
  );
}

void _noop() {}
