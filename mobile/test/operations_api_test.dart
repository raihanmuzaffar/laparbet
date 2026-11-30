import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:laparbet/services/api_client.dart';

void main() {
  final client = ApiClient.instance;

  Future<T> withApi<T>(Future<T> Function(List<http.Request> requests) run, List<http.Response> responses) async {
    final requests = <http.Request>[];
    var index = 0;
    final mock = MockClient((request) async { requests.add(request); return responses[index++]; });
    final priorClient = client.replaceClientForTest(mock);
    final priorToken = client.setSessionTokenForTest('operations-test-token');
    try { return await run(requests); }
    finally { client.replaceClientForTest(priorClient); client.setSessionTokenForTest(priorToken); mock.close(); }
  }

  test('notification pagination and unread count are parsed from Laravel paginator', () async {
    await withApi((requests) async {
      final page = await client.notifications(page: 2);
      expect(requests.single.url.queryParameters['page'], '2');
      expect(page['unread_count'], 3);
      expect(page['current_page'], 2);
      expect((page['notifications'] as List).single['id'], 'note-2');
    }, [http.Response(jsonEncode({'data': {'data': [{'id': 'note-2', 'read_at': null}], 'current_page': 2, 'last_page': 4}, 'unread_count': 3}), 200)]);
  });

  test('seller analytics is fetched for the selected restaurant and period', () async {
    await withApi((requests) async {
      final data = await client.sellerAnalytics(restaurantId: 17, from: DateTime(2026, 11, 1), to: DateTime(2026, 11, 29));
      expect(requests.single.url.path, endsWith('/restaurants/17/analytics'));
      expect(requests.single.url.queryParameters, {'from': '2026-11-01', 'to': '2026-11-29'});
      expect(data['withdrawable_balance'], 75000);
    }, [http.Response(jsonEncode({'data': {'withdrawable_balance': 75000, 'cod_revenue': 12000, 'sales_trend': []}}), 200)]);
  });

  test('courier location updates send coordinates and timestamp to the assigned job endpoint', () async {
    await withApi((requests) async {
      await client.updateCourierLocation(assignmentId: 31, latitude: -6.2, longitude: 106.8, reportedAt: DateTime.utc(2026, 11, 29, 8));
      expect(requests.single.url.path, endsWith('/courier/assignments/31/location'));
      final payload = jsonDecode(requests.single.body) as Map<String, dynamic>;
      expect(payload['latitude'], -6.2);
      expect(payload['longitude'], 106.8);
      expect(payload['reported_at'], '2026-11-29T08:00:00.000Z');
    }, [http.Response(jsonEncode({'message': 'Lokasi diperbarui.'}), 200)]);
  });

  test('tracking endpoint returns the order-scoped courier location', () async {
    await withApi((requests) async {
      final data = await client.courierTracking(42);
      expect(requests.single.url.path, endsWith('/orders/42/tracking'));
      expect((data['location'] as Map)['latitude'], -6.2);
    }, [http.Response(jsonEncode({'data': {'order_id': 42, 'location': {'latitude': -6.2, 'longitude': 106.8}}}), 200)]);
  });
}
