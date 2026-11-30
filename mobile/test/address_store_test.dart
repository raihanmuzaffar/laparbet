import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:laparbet/features/address/address_store.dart';
import 'package:laparbet/features/address/models/address.dart';
import 'package:laparbet/services/api_client.dart';

void main() {
  final api = ApiClient.instance;
  final store = AddressStore.instance;

  DeliveryAddress address({String id = 'temporary-id', bool primary = true}) =>
      DeliveryAddress(
        id: id,
        label: 'Rumah',
        recipientName: 'Raihan',
        phone: '081234567890',
        address: 'Jalan Merdeka 1',
        isPrimary: primary,
        latitude: -6.2,
        longitude: 106.8,
      );

  Future<T> withApi<T>(
    List<http.Response> responses,
    Future<T> Function(List<http.Request> requests) run,
  ) async {
    final requests = <http.Request>[];
    var index = 0;
    final mock = MockClient((request) async {
      requests.add(request);
      return responses[index++];
    });
    final previousClient = api.replaceClientForTest(mock);
    final previousToken = api.setSessionTokenForTest('address-test-token');
    store.resetForTest();
    try {
      return await run(requests);
    } finally {
      store.resetForTest();
      api.replaceClientForTest(previousClient);
      api.setSessionTokenForTest(previousToken);
      mock.close();
    }
  }

  Map<String, dynamic> serverAddress({int id = 42, bool primary = true}) => {
    'id': id,
    'label': 'Rumah',
    'recipient_name': 'Raihan',
    'phone': '081234567890',
    'address': 'Jalan Merdeka 1',
    'is_primary': primary,
    'latitude': -6.2,
    'longitude': 106.8,
  };

  test('new address is created with POST and survives a reload', () async {
    await withApi(
      [
        http.Response(jsonEncode({'data': []}), 200),
        http.Response(jsonEncode({'data': serverAddress()}), 201),
        http.Response(
          jsonEncode({
            'data': [serverAddress()],
          }),
          200,
        ),
      ],
      (requests) async {
        final saved = await store.upsert(address());
        expect(saved.id, '42');
        expect(requests[1].method, 'POST');
        expect(requests[1].url.path, endsWith('/addresses'));
        expect(store.items.single.id, '42');

        store.resetForTest();
        await store.ensureLoaded();
        expect(store.items.single.address, 'Jalan Merdeka 1');
      },
    );
  });

  test(
    'editing a loaded address uses PATCH without creating a duplicate',
    () async {
      await withApi(
        [
          http.Response(
            jsonEncode({
              'data': [serverAddress()],
            }),
            200,
          ),
          http.Response(
            jsonEncode({
              'data': {...serverAddress(), 'address': 'Jalan Baru 2'},
            }),
            200,
          ),
        ],
        (requests) async {
          await store.ensureLoaded();
          await store.upsert(
            address(id: '42').copyWith(address: 'Jalan Baru 2'),
          );
          expect(requests[1].method, 'PATCH');
          expect(requests[1].url.path, endsWith('/addresses/42'));
          expect(store.items, hasLength(1));
          expect(store.items.single.address, 'Jalan Baru 2');
        },
      );
    },
  );

  test(
    'failed save does not update the in-memory list or report success',
    () async {
      await withApi(
        [
          http.Response(jsonEncode({'data': []}), 200),
          http.Response(
            jsonEncode({'message': 'The address field is invalid.'}),
            422,
          ),
        ],
        (_) async {
          await expectLater(
            store.upsert(address()),
            throwsA(isA<ApiException>()),
          );
          expect(store.items, isEmpty);
        },
      );
    },
  );

  test(
    'primary selection and deletion use the persisted server state',
    () async {
      await withApi(
        [
          http.Response(
            jsonEncode({
              'data': [serverAddress(), serverAddress(id: 43, primary: false)],
            }),
            200,
          ),
          http.Response(jsonEncode({'data': serverAddress(id: 43)}), 200),
          http.Response(jsonEncode({'message': 'Alamat dihapus.'}), 200),
        ],
        (requests) async {
          await store.ensureLoaded();
          await store.setPrimary('43');
          expect(requests[1].method, 'PATCH');
          expect(store.primary?.id, '43');
          await store.remove('42');
          expect(requests[2].method, 'DELETE');
          expect(store.items.map((item) => item.id), ['43']);
        },
      );
    },
  );
}
