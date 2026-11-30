import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../services/api_client.dart';
import '../models/order_models.dart';
import 'order_detail_screen.dart';

class OrderStatusScreen extends StatefulWidget {
  const OrderStatusScreen({
    super.key,
    this.initialOrders,
    this.payment,
  });

  final List<OrderRecord>? initialOrders;
  final Map<String, dynamic>? payment;

  @override
  State<OrderStatusScreen> createState() => _OrderStatusScreenState();
}

class _OrderStatusScreenState extends State<OrderStatusScreen> {
  late List<OrderRecord> _orders = widget.initialOrders ?? const [];
  late Map<String, dynamic>? _payment = widget.payment;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _checkPayment();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    try {
      final rows = await ApiClient.instance.orders();
      if (!mounted) return;
      final all = rows.map(OrderRecord.fromJson).toList();
      final initialIds = widget.initialOrders?.map((order) => order.id).toSet();
      if (initialIds != null && initialIds.isNotEmpty) {
        final matching = all
            .where((order) => initialIds.contains(order.id))
            .toList();
        _orders = matching.isNotEmpty ? matching : all;
      } else {
        final active = all.where((order) => order.isActive).toList();
        _orders = active.isNotEmpty ? active : all;
      }
      setState(() => _loading = false);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkPayment() async {
    final payment = _payment;
    if (payment == null) return;
    if (payment['payment_method'] != 'midtrans') return;
    final id = payment['id'];
    final paymentId = id is int ? id : int.tryParse('$id') ?? 0;
    if (paymentId == 0) return;
    try {
      final data = await ApiClient.instance.paymentStatus(paymentId);
      if (!mounted) return;
      setState(() {
        _payment = {...payment, 'status': data['payment_status']};
      });
    } catch (_) {
      // Status gateway bisa belum tersedia; biarkan status lokal.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: CustomerAppBar(
        title: 'Status Pesanan',
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _loading
                ? null
                : () {
                    _refresh();
                    _checkPayment();
                  },
            icon: const Icon(Icons.refresh_rounded, color: burgundy),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: burgundy,
        onRefresh: () async {
          await _refresh();
          await _checkPayment();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
          children: [
            if (_loading && _orders.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_orders.isEmpty)
              const EmptyPanel(
                icon: Icons.receipt_long_outlined,
                title: 'Belum ada pesanan aktif',
                body: 'Pesanan yang sedang berjalan akan muncul di sini.',
              )
            else ...[
              if (_payment != null) _paymentCard(_payment!),
              const SizedBox(height: 14),
              for (final order in _orders) ...[
                _OrderStatusCard(
                  order: order,
                  onTap: () => Navigator.of(context).push(
                    customerRoute(OrderDetailScreen(orderId: order.id)),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _paymentCard(Map<String, dynamic> payment) {
    final status = payment['status']?.toString() ?? 'unpaid';
    final method = payment['payment_method']?.toString() ?? '-';
    final amount = payment['amount'];
    final label = method == 'cod'
        ? 'Bayar di tempat (COD)'
        : 'Midtrans';
    final statusLabel = switch (status) {
      'paid' => 'Sudah dibayar',
      'pending' => 'Menunggu pembayaran',
      'unpaid' => method == 'cod' ? 'Dibayar saat diterima' : 'Belum dibayar',
      'failed' => 'Pembayaran gagal',
      'expired' => 'Pembayaran kedaluwarsa',
      'cancelled' => 'Pembayaran dibatalkan',
      _ => status,
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF2E6E2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,
                color: burgundy,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              StatusPill(label: statusLabel, color: statusColor(status)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text(
                'Total',
                style: TextStyle(color: muted, fontSize: 11.5),
              ),
              const Spacer(),
              Text(
                formatRupiah(
                  amount is num
                      ? amount.round()
                      : int.tryParse('$amount') ?? 0,
                ),
                style: const TextStyle(
                  color: burgundy,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if (method == 'midtrans' && status != 'paid') ...[
            const SizedBox(height: 8),
            const Text(
              'Pembayaran online diproses di gateway. Ketuk muat ulang untuk memeriksa status terbaru.',
              style: TextStyle(color: muted, fontSize: 10.5, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

class _OrderStatusCard extends StatelessWidget {
  const _OrderStatusCard({required this.order, required this.onTap});

  final OrderRecord order;
  final VoidCallback onTap;

  static const _pickupSteps = [
    ('pending', 'Pesanan dibuat'),
    ('confirmed', 'Dikonfirmasi warung'),
    ('preparing', 'Sedang disiapkan'),
    ('ready_for_pickup', 'Siap diambil'),
    ('delivered', 'Selesai'),
  ];

  static const _restaurantDeliverySteps = [
    ('pending', 'Pesanan dibuat'),
    ('confirmed', 'Dikonfirmasi warung'),
    ('preparing', 'Sedang disiapkan'),
    ('ready_for_pickup', 'Siap diantar warung'),
    ('on_the_way', 'Sedang diantar warung'),
    ('delivered', 'Selesai'),
  ];

  static const _deliverySteps = [
    ('pending', 'Pesanan dibuat'),
    ('confirmed', 'Dikonfirmasi warung'),
    ('preparing', 'Sedang disiapkan'),
    ('ready_for_pickup', 'Siap diambil kurir'),
    ('on_the_way', 'Sedang diantar'),
    ('delivered', 'Selesai'),
  ];

  int _stepIndex(List<(String, String)> steps) {
    if (order.status == 'picked_up') {
      final ready = steps.indexWhere((step) => step.$1 == 'ready_for_pickup');
      return ready < 0 ? 0 : ready;
    }
    final index = steps.indexWhere((step) => step.$1 == order.status);
    return index < 0 ? 0 : index;
  }

  @override
  Widget build(BuildContext context) {
    final steps = switch (order.deliveryMethod) {
      'pickup' => _pickupSteps,
      'restaurant_delivery' => _restaurantDeliverySteps,
      _ => _deliverySteps,
    };
    final current = _stepIndex(steps);
    final dead = order.status == 'cancelled' || order.status == 'rejected';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFF2E6E2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.number,
                      style: const TextStyle(
                        color: muted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      order.restaurantName,
                      style: const TextStyle(
                        color: ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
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
          const SizedBox(height: 6),
          Text(
            '${order.items.length} item · ${formatRupiah(order.total)}',
            style: const TextStyle(color: muted, fontSize: 11.5),
          ),
          const SizedBox(height: 16),
          if (dead)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: coral.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                order.status == 'rejected'
                    ? 'Warung menolak pesanan ini. Hubungi warung untuk informasi lanjutan.'
                    : 'Pesanan ini dibatalkan. Kamu bisa membuat pesanan baru.',
                style: const TextStyle(
                  color: coral,
                  fontSize: 11,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            for (var i = 0; i < steps.length; i++)
              _TimelineRow(
                label: steps[i].$2,
                done: i <= current,
                active: i == current,
                last: i == steps.length - 1,
              ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                foregroundColor: burgundy,
                side: const BorderSide(color: burgundy),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
                minimumSize: const Size.fromHeight(42),
              ),
              child: const Text(
                'Lihat detail pesanan',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.label,
    required this.done,
    required this.active,
    required this.last,
  });

  final String label;
  final bool done;
  final bool active;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final color = done ? burgundy : const Color(0xFFE5D5D0);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 22,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: active ? 14 : 10,
                height: active ? 14 : 10,
                decoration: BoxDecoration(
                  color: done ? burgundy : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 2),
                ),
              ),
              if (!last)
                Container(
                  width: 2,
                  height: 26,
                  color: done ? burgundy.withValues(alpha: 0.35) : color,
                ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Text(
            label,
            style: TextStyle(
              color: done ? ink : muted,
              fontSize: 11.5,
              fontWeight: active ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
