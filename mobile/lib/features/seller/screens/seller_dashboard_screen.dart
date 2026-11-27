import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../services/api_client.dart';

class SellerDashboardScreen extends StatefulWidget {
  const SellerDashboardScreen({super.key, required this.onLogout});

  final VoidCallback onLogout;

  @override
  State<SellerDashboardScreen> createState() => _SellerDashboardScreenState();
}

class _SellerDashboardScreenState extends State<SellerDashboardScreen> {
  List<Map<String, dynamic>> _restaurants = [];
  List<Map<String, dynamic>> _orders = [];
  int? _restaurantId;
  bool _loading = true;
  bool _changingStatus = false;
  String? _error;

  Map<String, dynamic>? get _restaurant {
    for (final restaurant in _restaurants) {
      if (_toInt(restaurant['id']) == _restaurantId) return restaurant;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _loadRestaurants();
  }

  int _toInt(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;

  String _money(dynamic value) {
    final amount = _toInt(value).toString();
    final result = StringBuffer();
    for (var i = 0; i < amount.length; i++) {
      if (i > 0 && (amount.length - i) % 3 == 0) result.write('.');
      result.write(amount[i]);
    }
    return 'Rp$result';
  }

  Future<void> _loadRestaurants() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final restaurants = await ApiClient.instance.sellerRestaurants();
      if (!mounted) return;

      final active = restaurants
          .where((restaurant) => restaurant['status'] == 'active')
          .toList();

      setState(() {
        _restaurants = restaurants;
        _restaurantId =
            active.any(
              (restaurant) => _toInt(restaurant['id']) == _restaurantId,
            )
            ? _restaurantId
            : (active.isNotEmpty ? _toInt(active.first['id']) : null);
      });

      await _loadOrders();
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Tidak dapat memuat data restoran. Periksa koneksi lalu coba lagi.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadOrders() async {
    final restaurantId = _restaurantId;
    if (restaurantId == null) {
      if (mounted)
        setState(() {
          _orders = [];
          _loading = false;
        });
      return;
    }

    try {
      final orders = await ApiClient.instance.sellerOrders(restaurantId);
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (mounted)
        setState(() {
          _error = error.message;
          _loading = false;
        });
    } catch (_) {
      if (mounted)
        setState(() {
          _error =
              'Tidak dapat memuat pesanan. Periksa koneksi lalu coba lagi.';
          _loading = false;
        });
    }
  }

  Future<void> _changeStatus(Map<String, dynamic> order, String action) async {
    final restaurantId = _restaurantId;
    if (restaurantId == null || _changingStatus) return;

    setState(() => _changingStatus = true);
    try {
      await ApiClient.instance.sellerOrderAction(
        restaurantId: restaurantId,
        orderId: _toInt(order['id']),
        action: action,
      );
      await _loadOrders();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Status pesanan berhasil diperbarui.')),
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _changingStatus = false);
    }
  }

  List<Widget> _actions(Map<String, dynamic> order) {
    final status = order['status']?.toString();
    final method = order['delivery_method']?.toString();
    final buttons = <Widget>[];

    void add(String label, String action, {bool destructive = false}) {
      buttons.add(
        OutlinedButton(
          onPressed: _changingStatus
              ? null
              : () => _changeStatus(order, action),
          style: OutlinedButton.styleFrom(
            foregroundColor: destructive ? coral : burgundy,
            side: BorderSide(color: destructive ? coral : burgundy),
          ),
          child: Text(label),
        ),
      );
    }

    if (status == 'pending') {
      add('Tolak', 'reject', destructive: true);
      add('Terima pesanan', 'confirm');
    } else if (status == 'confirmed') {
      add('Mulai siapkan', 'preparing');
    } else if (status == 'preparing') {
      add('Siap diambil', 'ready');
    } else if (status == 'ready_for_pickup' && method == 'pickup') {
      add('Selesaikan pickup', 'pickup-complete');
    }

    return buttons;
  }

  String _statusLabel(String status) => switch (status) {
    'pending' => 'Menunggu konfirmasi',
    'confirmed' => 'Dikonfirmasi',
    'preparing' => 'Sedang disiapkan',
    'ready_for_pickup' => 'Siap diambil',
    'picked_up' => 'Sudah diambil',
    'on_the_way' => 'Sedang diantar',
    'delivered' => 'Selesai',
    'cancelled' => 'Dibatalkan',
    'rejected' => 'Ditolak',
    _ => status.replaceAll('_', ' '),
  };

  @override
  Widget build(BuildContext context) {
    final restaurant = _restaurant;

    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(
        title: const Text('Dashboard Penjual'),
        backgroundColor: cream,
        foregroundColor: ink,
        actions: [
          IconButton(
            tooltip: 'Keluar',
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadRestaurants,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_restaurants.isNotEmpty) ...[
              Text('Restoran', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                value: _restaurantId,
                isExpanded: true,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  filled: true,
                  fillColor: Colors.white,
                ),
                items: _restaurants
                    .map(
                      (item) => DropdownMenuItem<int>(
                        value: _toInt(item['id']),
                        child: Text(
                          item['name']?.toString() ?? 'Restoran',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: _loading
                    ? null
                    : (id) {
                        setState(() {
                          _restaurantId = id;
                          _loading = true;
                        });
                        _loadOrders();
                      },
              ),
              const SizedBox(height: 20),
            ],
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_error != null)
              _MessagePanel(
                message: _error!,
                buttonLabel: 'Coba lagi',
                onPressed: _loadRestaurants,
              )
            else if (restaurant == null)
              const _MessagePanel(
                message: 'Belum ada restoran aktif yang dapat dikelola.',
              )
            else ...[
              Text(
                restaurant['name']?.toString() ?? 'Restoran',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700, color: ink),
              ),
              const SizedBox(height: 4),
              Text(
                '${_orders.length} pesanan terbaru',
                style: TextStyle(color: muted),
              ),
              const SizedBox(height: 16),
              if (_orders.isEmpty)
                const _MessagePanel(message: 'Belum ada pesanan masuk.')
              else
                ..._orders.map((order) {
                  final status = order['status']?.toString() ?? 'pending';
                  final customer = order['user'];
                  final customerName = customer is Map
                      ? customer['name']?.toString() ?? 'Pelanggan'
                      : 'Pelanggan';
                  final items = order['items'];
                  final itemLines = items is List
                      ? items
                            .whereType<Map>()
                            .map((item) {
                              final name =
                                  item['menu_name']?.toString() ?? 'Menu';
                              final quantity = _toInt(item['quantity']);
                              return '$quantity × $name';
                            })
                            .join('\n')
                      : 'Rincian menu tidak tersedia';

                  return Card(
                    color: Colors.white,
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  order['order_number']?.toString() ??
                                      'Pesanan',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                _statusLabel(status),
                                style: TextStyle(
                                  color: status == 'pending' ? coral : burgundy,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(customerName),
                          const SizedBox(height: 8),
                          Text(itemLines),
                          const SizedBox(height: 12),
                          Text(
                            _money(order['total']),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          if (_actions(order).isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _actions(order),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ],
        ),
      ),
    );
  }
}

class _MessagePanel extends StatelessWidget {
  const _MessagePanel({
    required this.message,
    this.buttonLabel,
    this.onPressed,
  });

  final String message;
  final String? buttonLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center),
          if (buttonLabel != null && onPressed != null) ...[
            const SizedBox(height: 12),
            TextButton(onPressed: onPressed, child: Text(buttonLabel!)),
          ],
        ],
      ),
    );
  }
}
