import 'package:flutter/foundation.dart';

import '../../core/utils/format.dart';
import '../../services/api_client.dart';

class SellerAction {
  const SellerAction(this.label, this.action, {this.destructive = false});

  final String label;
  final String action;
  final bool destructive;
}

/// Status yang dikelompokkan untuk tab Pesanan.
enum OrderGroup { fresh, processing, ready, history }

OrderGroup groupOf(String status) => switch (status) {
  'pending' => OrderGroup.fresh,
  'confirmed' || 'preparing' => OrderGroup.processing,
  'ready_for_pickup' || 'picked_up' || 'on_the_way' => OrderGroup.ready,
  _ => OrderGroup.history,
};

String orderStatusLabel(String status, {String? deliveryMethod}) => switch (status) {
  'pending' => 'Menunggu konfirmasi',
  'confirmed' => 'Dikonfirmasi',
  'preparing' => 'Sedang disiapkan',
  'ready_for_pickup' => deliveryMethod == 'restaurant_delivery'
      ? 'Siap diantar'
      : 'Siap diambil',
  'picked_up' => 'Sudah diambil',
  'on_the_way' => 'Sedang diantar',
  'delivered' => 'Selesai',
  'cancelled' => 'Dibatalkan',
  'rejected' => 'Ditolak',
  _ => status.replaceAll('_', ' '),
};

String deliveryLabel(String? method) => switch (method) {
  'pickup' => 'Ambil sendiri',
  'restaurant_delivery' => 'Diantar warung',
  'platform_courier' => 'Kurir LAPARBET',
  _ => method ?? '-',
};

/// Logika data penjual yang terhubung ke API. Pemanggilan endpoint
/// (sellerRestaurants, sellerOrders, sellerOrderAction) dan aturan aksi
/// status sama dengan layar dashboard sebelumnya; hanya dipindah ke sini
/// agar bisa dipakai bersama oleh semua tab.
class SellerController extends ChangeNotifier {
  List<Map<String, dynamic>> restaurants = [];
  List<Map<String, dynamic>> orders = [];
  int? restaurantId;
  bool loading = true;
  bool changingStatus = false;
  String? error;

  Map<String, dynamic>? get restaurant {
    for (final item in restaurants) {
      if (toInt(item['id']) == restaurantId) return item;
    }
    return null;
  }

  String get restaurantName => restaurant?['name']?.toString() ?? 'Warung saya';

  List<Map<String, dynamic>> ordersIn(OrderGroup group) => orders
      .where((o) => groupOf(o['status']?.toString() ?? 'pending') == group)
      .toList();

  int get pendingCount => ordersIn(OrderGroup.fresh).length;

  /// Nilai pesanan yang tidak ditolak atau dibatalkan.
  int get orderValue {
    var sum = 0;
    for (final o in orders) {
      final status = o['status']?.toString();
      if (status == 'cancelled' || status == 'rejected') continue;
      sum += toInt(o['total']);
    }
    return sum;
  }

  Future<void> loadRestaurants() async {
    loading = true;
    error = null;
    notifyListeners();

    try {
      final list = await ApiClient.instance.sellerRestaurants();
      final active = list.where((r) => r['status'] == 'active').toList();
      restaurants = list;
      restaurantId =
          active.any((r) => toInt(r['id']) == restaurantId)
          ? restaurantId
          : (active.isNotEmpty ? toInt(active.first['id']) : null);
      notifyListeners();
      await loadOrders();
    } on ApiException catch (e) {
      error = e.message;
      loading = false;
      notifyListeners();
    } catch (_) {
      error = 'Tidak dapat memuat data restoran. Periksa koneksi lalu coba lagi.';
      loading = false;
      notifyListeners();
    }
  }

  void replaceRestaurant(Map<String, dynamic> updated) {
    final id = toInt(updated['id']);
    restaurants = [
      for (final item in restaurants)
        if (toInt(item['id']) == id) updated else item,
    ];
    notifyListeners();
  }

  Future<void> loadOrders() async {
    final id = restaurantId;
    if (id == null) {
      orders = [];
      loading = false;
      notifyListeners();
      return;
    }

    try {
      orders = await ApiClient.instance.sellerOrders(id, perPage: 50);
      loading = false;
      error = null;
    } on ApiException catch (e) {
      error = e.message;
      loading = false;
    } catch (_) {
      error = 'Tidak dapat memuat pesanan. Periksa koneksi lalu coba lagi.';
      loading = false;
    }
    notifyListeners();
  }

  Future<Map<String, dynamic>> refreshOrder(int orderId) async {
    final id = restaurantId;
    if (id == null) {
      throw const ApiException('Pilih warung terlebih dahulu.');
    }
    final fresh = await ApiClient.instance.sellerOrder(id, orderId);
    final idx = orders.indexWhere((o) => toInt(o['id']) == orderId);
    if (idx >= 0) {
      orders = [
        for (var i = 0; i < orders.length; i++)
          if (i == idx) fresh else orders[i],
      ];
    } else {
      orders = [fresh, ...orders];
    }
    notifyListeners();
    return fresh;
  }

  void selectRestaurant(int id) {
    if (id == restaurantId) return;
    restaurantId = id;
    loading = true;
    notifyListeners();
    loadOrders();
  }

  /// Mengembalikan status keberhasilan dan pesan untuk ditampilkan ke penjual.
  Future<({bool ok, String message})> changeStatus(
    Map<String, dynamic> order,
    String action, {
    String? reason,
  }) async {
    final id = restaurantId;
    if (id == null || changingStatus) {
      return (ok: false, message: 'Tunggu proses sebelumnya selesai.');
    }

    changingStatus = true;
    notifyListeners();
    try {
      await ApiClient.instance.sellerOrderAction(
        restaurantId: id,
        orderId: toInt(order['id']),
        action: action,
        reason: reason,
      );
      await loadOrders();
      return (ok: true, message: 'Status pesanan berhasil diperbarui.');
    } on ApiException catch (e) {
      return (ok: false, message: e.message);
    } catch (_) {
      return (
        ok: false,
        message: 'Tidak dapat memperbarui pesanan. Periksa koneksi lalu coba lagi.',
      );
    } finally {
      changingStatus = false;
      notifyListeners();
    }
  }

  static List<SellerAction> actionsFor(Map<String, dynamic> order) {
    final status = order['status']?.toString();
    final method = order['delivery_method']?.toString();

    if (status == 'pending') {
      return const [
        SellerAction('Tolak', 'reject', destructive: true),
        SellerAction('Terima pesanan', 'confirm'),
      ];
    }
    if (status == 'confirmed') {
      return const [SellerAction('Mulai siapkan', 'preparing')];
    }
    if (status == 'preparing') {
      return [
        SellerAction(
          method == 'restaurant_delivery' ? 'Siap diantar' : 'Siap diambil',
          'ready',
        ),
      ];
    }
    if (status == 'ready_for_pickup' && method == 'pickup') {
      return const [SellerAction('Selesaikan pickup', 'pickup-complete')];
    }
    if (status == 'ready_for_pickup' && method == 'restaurant_delivery') {
      return const [SellerAction('Mulai antar', 'start-delivery')];
    }
    if (status == 'on_the_way' && method == 'restaurant_delivery') {
      return const [SellerAction('Selesai diantar', 'delivery-complete')];
    }
    return const [];
  }
}
