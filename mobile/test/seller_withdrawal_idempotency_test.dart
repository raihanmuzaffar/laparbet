import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:laparbet/features/seller/seller_controller.dart';
import 'package:laparbet/features/seller/seller_store.dart';
import 'package:laparbet/services/api_client.dart';

class _MemoryWithdrawalStorage implements WithdrawalStorage {
  final values = <int, String>{};
  final events = <String>[];

  @override
  Future<void> delete(int restaurantId) async {
    events.add('delete');
    values.remove(restaurantId);
  }

  @override
  Future<String?> read(int restaurantId) async => values[restaurantId];

  @override
  Future<void> write(int restaurantId, String value) async {
    events.add('write');
    values[restaurantId] = value;
  }
}

class _FakeWithdrawalApi implements WithdrawalApi {
  _FakeWithdrawalApi(this.storage);
  final _MemoryWithdrawalStorage storage;
  final requests = <({int restaurantId, int amount, String key})>[];
  final outcomes = <Object?>[];

  @override
  Future<Map<String, dynamic>> request(int restaurantId, int amount, String key) async {
    storage.events.add('request');
    requests.add((restaurantId: restaurantId, amount: amount, key: key));
    if (outcomes.isNotEmpty) {
      final outcome = outcomes.removeAt(0);
      if (outcome is _BlockingOutcome) {
        await outcome.gate.future;
        return {'payout': {'id': 1}};
      }
      if (outcome is Object && outcome is! Map<String, dynamic>) throw outcome;
      if (outcome is Map<String, dynamic>) return outcome;
    }
    return {'payout': {'id': 1}};
  }
}

SellerStore _store(_MemoryWithdrawalStorage storage, _FakeWithdrawalApi api) {
  final store = SellerStore(
    SellerController(),
    withdrawalStorage: storage,
    withdrawalApi: api,
    earningsReloader: () async {},
  );
  store.setRestaurantIdForTest(7);
  store.balance = 500000;
  store.minimumPayout = 50000;
  store.restaurantStatus = 'active';
  return store;
}

void main() {
  test('ApiClient sends the Idempotency-Key header and the requested amount', () async {
    final client = ApiClient.instance;
    late http.Request captured;
    final mockClient = MockClient((request) async {
      captured = request;
      return http.Response(jsonEncode({'data': {'payout': {'id': 12}}}), 201);
    });
    final previousClient = client.replaceClientForTest(mockClient);
    final previousToken = client.setSessionTokenForTest('test-token');
    try {
      await client.requestSellerPayout(
        restaurantId: 7,
        amount: 75000,
        idempotencyKey: 'same-key-123456',
      );
      expect(captured.headers['idempotency-key'], 'same-key-123456');
      expect(jsonDecode(captured.body), {'amount': 75000});
    } finally {
      client.replaceClientForTest(previousClient);
      client.setSessionTokenForTest(previousToken);
      mockClient.close();
    }
  });

  group('Seller withdrawal idempotency', () {
    late _MemoryWithdrawalStorage storage;
    late _FakeWithdrawalApi api;
    late SellerStore store;

    setUp(() {
      storage = _MemoryWithdrawalStorage();
      api = _FakeWithdrawalApi(storage);
      store = _store(storage, api);
    });

    test('creates unique key and persists operation before sending request', () async {
      api.outcomes.add(TimeoutException('timeout'));
      final message = await store.withdraw(80000);
      expect(message, contains('belum diketahui'));
      expect(storage.events.take(2), ['write', 'request']);
      expect(api.requests.single.amount, 80000);
      expect(api.requests.single.key, matches(RegExp(r'^[0-9a-f-]{36}$')));
      expect(store.pendingWithdrawal?.key, api.requests.single.key);
      expect(storage.values, contains(7));
    });

    test('timeout and connection errors retain the same key and amount for retry', () async {
      api.outcomes.add(TimeoutException('timeout'));
      await store.withdraw(90000);
      final key = api.requests.single.key;
      api.outcomes.add(const SocketException('offline'));
      await store.retryPendingWithdrawal();
      expect(api.requests.map((r) => r.key), [key, key]);
      expect(api.requests.map((r) => r.amount), [90000, 90000]);
      expect(store.pendingWithdrawal, isNotNull);
    });

    test('restores pending operation after store recreation with unchanged amount and key', () async {
      api.outcomes.add(TimeoutException('timeout'));
      await store.withdraw(110000);
      final key = api.requests.single.key;
      final restored = _store(storage, api);
      await restored.restorePendingWithdrawalForTest();
      await restored.withdraw(110000);
      expect(api.requests.last.key, key);
      expect(api.requests.last.amount, 110000);
      expect(restored.pendingWithdrawal, isNull);
      expect(storage.values, isEmpty);
    });

    test('successful replay clears pending state and next withdrawal gets a new key', () async {
      api.outcomes.add(TimeoutException('timeout'));
      await store.withdraw(120000);
      final oldKey = api.requests.single.key;
      await store.retryPendingWithdrawal();
      expect(store.pendingWithdrawal, isNull);
      await store.withdraw(130000);
      expect(api.requests[1].key, oldKey);
      expect(api.requests[2].key, isNot(oldKey));
    });

    test('pending operation prevents a new amount and an in-flight double tap', () async {
      api.outcomes.add(TimeoutException('timeout'));
      await store.withdraw(140000);
      final firstKey = api.requests.single.key;
      expect(await store.withdraw(150000), contains('masih menunggu'));
      expect(api.requests, hasLength(1));

      final gate = Completer<void>();
      api.outcomes.add(_BlockingOutcome(gate));
      final retry = store.retryPendingWithdrawal();
      await Future<void>.delayed(Duration.zero);
      expect(await store.withdraw(140000), contains('Tunggu'));
      gate.complete();
      await retry;
      expect(api.requests.every((r) => r.key == firstKey), isTrue);
    });

    test('409 and 422 retain the operation and never generate another key', () async {
      api.outcomes.add(const ApiException('conflict', statusCode: 409));
      expect(await store.withdraw(160000), contains('409'));
      final key = store.pendingWithdrawal!.key;
      api.outcomes.add(const ApiException('conflict', statusCode: 409));
      expect(await store.retryPendingWithdrawal(), contains('409'));
      expect(api.requests.every((r) => r.key == key), isTrue);
      api.outcomes.add(const ApiException('invalid', statusCode: 422));
      expect(await store.retryPendingWithdrawal(), contains('422'));
      expect(store.pendingWithdrawal!.key, key);
      expect(storage.values, contains(7));
    });

    test('new operation key differs after a final response', () async {
      await store.withdraw(170000);
      final firstKey = api.requests.single.key;
      await store.withdraw(180000);
      expect(api.requests.last.key, isNot(firstKey));
    });
  });
}

class _BlockingOutcome {
  _BlockingOutcome(this.gate);
  final Completer<void> gate;
}
