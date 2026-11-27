import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../services/api_client.dart';
import '../../cart/screens/cart_screen.dart';
import '../models/order_models.dart';
import 'order_detail_screen.dart';
import 'order_status_screen.dart';

class OrderHistoryScreen extends StatefulWidget {
  const OrderHistoryScreen({super.key});

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  List<OrderRecord> _orders = const [];
  bool _loading = true;
  String? _error;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ApiClient.instance.orders();
      if (!mounted) return;
      setState(() {
        _orders = rows.map(OrderRecord.fromJson).toList();
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Tidak dapat memuat riwayat pesanan.';
        _loading = false;
      });
    }
  }

  List<OrderRecord> get _active =>
      _orders.where((order) => order.isActive).toList();
  List<OrderRecord> get _history =>
      _orders.where((order) => !order.isActive).toList();

  @override
  Widget build(BuildContext context) {
    final rows = _tab == 0 ? _active : _history;

    return Scaffold(
      backgroundColor: cream,
      body: Column(
        children: [
          RootHeader(
            title: 'Pesanan',
            subtitle: 'Pantau pesanan aktif dan riwayat',
            trailing: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).push(
                customerRoute(const CartScreen()),
              ),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.shopping_basket_outlined,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: burgundy,
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                children: [
                  _tabs(),
                  const SizedBox(height: 14),
                  if (_tab == 0 && _active.isNotEmpty) ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          customerRoute(const OrderStatusScreen()),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: burgundy,
                          side: const BorderSide(color: burgundy),
                          minimumSize: const Size.fromHeight(44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        icon: const Icon(
                          Icons.local_shipping_outlined,
                          size: 18,
                        ),
                        label: const Text(
                          'Buka status pesanan aktif',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (_loading)
                    _skeleton()
                  else if (_error != null)
                    EmptyPanel(
                      icon: Icons.wifi_off_rounded,
                      title: 'Pesanan gagal dimuat',
                      body: _error!,
                      actionLabel: 'Coba lagi',
                      onAction: _load,
                    )
                  else if (rows.isEmpty)
                    EmptyPanel(
                      icon: _tab == 0
                          ? Icons.receipt_long_outlined
                          : Icons.history_rounded,
                      title: _tab == 0
                          ? 'Tidak ada pesanan aktif'
                          : 'Belum ada riwayat',
                      body: _tab == 0
                          ? 'Pesanan yang sedang diproses akan muncul di sini.'
                          : 'Pesanan yang sudah selesai atau dibatalkan akan muncul di sini.',
                    )
                  else
                    for (var i = 0; i < rows.length; i++) ...[
                      _OrderHistoryCard(
                        order: rows[i],
                        onTap: () => Navigator.of(context).push(
                          customerRoute(
                            OrderDetailScreen(orderId: rows[i].id),
                          ),
                        ),
                      ),
                      if (i != rows.length - 1) const SizedBox(height: 12),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabs() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF2E6E2)),
      ),
      child: Row(
        children: [
          _tabButton('Aktif (${_active.length})', 0),
          _tabButton('Riwayat (${_history.length})', 1),
        ],
      ),
    );
  }

  Widget _tabButton(String label, int index) {
    final selected = _tab == index;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _tab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? burgundy : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : muted,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }

  Widget _skeleton() {
    return SkeletonPulse(
      child: Column(
        children: [
          for (var i = 0; i < 3; i++) ...[
            const SkeletonBox(height: 132, radius: 20),
            if (i != 2) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _OrderHistoryCard extends StatelessWidget {
  const _OrderHistoryCard({required this.order, required this.onTap});

  final OrderRecord order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFF2E6E2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: AppImage(url: order.restaurantLogoUrl),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          order.restaurantName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: ink,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${order.number} · ${formatDateTime(order.createdAt)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: muted,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusPill(
                    label: order.statusLabel,
                    color: statusColor(order.status),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                order.items
                    .map((item) => '${item.quantity}x ${item.name}')
                    .take(2)
                    .join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: muted, fontSize: 11),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '${order.items.length} item',
                    style: const TextStyle(color: muted, fontSize: 10.5),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    '·',
                    style: TextStyle(color: muted, fontSize: 10.5),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    order.deliveryLabel,
                    style: const TextStyle(color: muted, fontSize: 10.5),
                  ),
                  const Spacer(),
                  Text(
                    formatRupiah(order.total),
                    style: const TextStyle(
                      color: burgundy,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: muted,
                    size: 19,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
