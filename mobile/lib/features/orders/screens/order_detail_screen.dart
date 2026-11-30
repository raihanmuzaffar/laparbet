import 'package:flutter/material.dart';

import 'dart:typed_data';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../services/api_client.dart';
import '../../../services/cart_badge_store.dart';
import '../../home/models/catalog_models.dart';
import '../../payment/models/payment_models.dart';
import '../../payment/screens/payment_screen.dart';
import '../../restaurants/screens/restaurant_detail_screen.dart';
import '../models/order_models.dart';
import 'order_status_screen.dart';
import 'courier_tracking_screen.dart';
import '../../chat/chat_screen.dart';

class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final int orderId;

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  OrderRecord? _order;
  PaymentRecord? _payment;
  bool _loading = true;
  bool _reordering = false;
  String? _error;
  Uint8List? _proofBytes;
  bool _proofLoading = false;
  String? _proofError;
  List<Map<String, dynamic>> _modifications = const [];
  final Set<int> _responding = {};
  final Set<int> _payingModification = {};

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
      final orderRow = await ApiClient.instance.order(widget.orderId);
      final modificationRows = await ApiClient.instance.orderModifications(
        widget.orderId,
      );
      var paymentRows = <Map<String, dynamic>>[];
      try {
        paymentRows = await ApiClient.instance.payments();
      } catch (_) {
        // Detail pesanan tetap tampil tanpa status pembayaran.
      }
      if (!mounted) return;
      final order = OrderRecord.fromJson(orderRow);
      final payments = paymentRows.map(PaymentRecord.fromJson).toList();
      PaymentRecord? payment;
      for (final item in payments) {
        if (item.orderIds.contains(order.id)) {
          payment = item;
          break;
        }
      }
      setState(() {
        _order = order;
        _payment = payment;
        _modifications = modificationRows;
        _loading = false;
      });
      if (order.proofAssignmentId != null) {
        await _loadProof(order.proofAssignmentId!);
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Tidak dapat memuat detail pesanan.';
        _loading = false;
      });
    }
  }

  Future<void> _loadProof(int assignmentId) async {
    if (mounted) {
      setState(() {
        _proofLoading = true;
        _proofError = null;
      });
    }
    try {
      final bytes = await ApiClient.instance.orderProofBytes(assignmentId);
      if (mounted) {
        setState(() {
          _proofBytes = Uint8List.fromList(bytes);
          _proofLoading = false;
        });
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _proofError = error.message;
          _proofLoading = false;
        });
      }
    }
  }

  Future<void> _reorder() async {
    final order = _order;
    if (order == null) return;
    setState(() => _reordering = true);
    var added = 0;
    try {
      for (final item in order.items) {
        try {
          await ApiClient.instance.addToCart(
            item.menuItemId,
            quantity: item.quantity,
            notes: item.notes,
          );
          added++;
        } on ApiException {
          // Menu bisa sudah tidak tersedia; item lain tetap dicoba.
        }
      }
      await CartBadgeStore.instance.refresh();
      if (!mounted) return;
      if (added == 0) {
        showAppNotice(context, 'Menu pesanan ini sudah tidak tersedia.');
      } else if (added < order.items.length) {
        showAppNotice(
          context,
          '$added dari ${order.items.length} item masuk keranjang. Sisanya tidak tersedia.',
        );
      } else {
        showAppNotice(context, 'Semua item masuk keranjang.');
      }
    } finally {
      if (mounted) setState(() => _reordering = false);
    }
  }

  Future<void> _openRestaurant() async {
    final order = _order;
    if (order == null) return;
    try {
      final row = await ApiClient.instance.restaurant(order.restaurantId);
      if (!mounted) return;
      Navigator.of(
        context,
      ).push(customerRoute(RestaurantDetailScreen(stall: Stall.fromJson(row))));
    } on ApiException catch (error) {
      if (mounted) showAppNotice(context, error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: const CustomerAppBar(title: 'Detail Pesanan'),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: SkeletonPulse(child: SkeletonBox(height: 260, radius: 22)),
            )
          : _error != null
          ? Padding(
              padding: const EdgeInsets.all(20),
              child: EmptyPanel(
                icon: Icons.wifi_off_rounded,
                title: 'Pesanan gagal dimuat',
                body: _error!,
                actionLabel: 'Coba lagi',
                onAction: _load,
              ),
            )
          : RefreshIndicator(
              color: burgundy,
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
                children: [
                  _header(_order!),
                  const SizedBox(height: 14),
                  _itemsCard(_order!),
                  const SizedBox(height: 14),
                  _totalsCard(_order!),
                  const SizedBox(height: 14),
                  _deliveryCard(_order!),
                  if (_order!.status == 'delivered') ...[
                    const SizedBox(height: 14),
                    _proofCard(_order!),
                  ],
                  const SizedBox(height: 14),
                  _paymentCard(_order!),
                  if (_modifications.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _modificationsCard(),
                  ],
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ChatScreen(
                          orderId: _order!.id,
                          orderLabel: _order!.number,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.forum_outlined),
                    label: const Text('Chat terkait pesanan'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (_order!.deliveryMethod == 'platform_courier' &&
                          _order!.isActive)
                        IconButton.filledTonal(
                          onPressed: () => Navigator.of(context).push(
                            customerRoute(
                              CourierTrackingScreen(orderId: _order!.id),
                            ),
                          ),
                          icon: const Icon(Icons.map_outlined),
                          tooltip: 'Lacak kurir',
                        ),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _openRestaurant,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: burgundy,
                            side: const BorderSide(color: burgundy),
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          icon: const Icon(Icons.storefront_outlined, size: 18),
                          label: const Text(
                            'Buka warung',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppButton(
                          label: _order!.isActive
                              ? 'Lihat status'
                              : 'Pesan lagi',
                          loading: _reordering,
                          onPressed: _order!.isActive
                              ? () => Navigator.of(context).push(
                                  customerRoute(
                                    OrderStatusScreen(
                                      initialOrders: [_order!],
                                      payment: _payment == null
                                          ? null
                                          : {
                                              'id': _payment!.id,
                                              'payment_method':
                                                  _payment!.method,
                                              'status': _payment!.status,
                                              'amount': _payment!.amount,
                                            },
                                    ),
                                  ),
                                )
                              : _reorder,
                          icon: _order!.isActive
                              ? Icons.local_shipping_outlined
                              : Icons.replay_rounded,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  Widget _modificationsCard() => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFF2E6E2)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Perubahan pesanan',
          style: TextStyle(
            color: ink,
            fontWeight: FontWeight.w800,
            fontSize: 16,
          ),
        ),
        for (final change in _modifications) ...[
          const Divider(height: 20),
          Text(
            'Alasan: ${change['reason'] ?? '-'}',
            style: const TextStyle(color: ink, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 5),
          ..._modificationLines('Sebelum', change['snapshot_before']),
          ..._modificationLines('Usulan', change['snapshot_after']),
          Text(
            'Total ${formatRupiah(toInt(change['price_before']))} → ${formatRupiah(toInt(change['price_after']))} (${toInt(change['price_delta']) >= 0 ? '+' : ''}${formatRupiah(toInt(change['price_delta']))})',
            style: const TextStyle(color: muted, fontSize: 12),
          ),
          Text(
            'Status: ${change['status']}${change['financial_status'] == 'not_required' ? '' : ' · ${change['financial_status']}'}',
            style: const TextStyle(color: muted, fontSize: 12),
          ),
          if (change['status'] == 'awaiting_additional_payment') ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _payingModification.contains(toInt(change['id']))
                    ? null
                    : () => _payModification(change),
                icon: const Icon(Icons.lock_outline_rounded, size: 17),
                label: Text(
                  'Bayar tambahan ${formatRupiah(toInt(change['price_delta']))}',
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Perubahan baru diterapkan setelah webhook Midtrans terverifikasi.',
                style: TextStyle(color: muted, fontSize: 11),
              ),
            ),
          ],
          if (change['status'] == 'awaiting_refund')
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Refund sedang menunggu verifikasi admin. Item dan total belum berubah.',
                style: TextStyle(color: muted, fontSize: 11),
              ),
            ),
          if (change['status'] == 'pending') ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _responding.contains(toInt(change['id']))
                        ? null
                        : () => _respond(change, false),
                    child: const Text('Tolak'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _responding.contains(toInt(change['id']))
                        ? null
                        : () => _respond(change, true),
                    child: const Text('Setujui'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ],
    ),
  );

  List<Widget> _modificationLines(String label, Object? snapshot) {
    if (snapshot is! List) return const [];
    final names = snapshot.whereType<Map>().map((item) {
      final quantity = toInt(item['quantity']);
      final title = item['menu_name']?.toString() ?? 'Menu';
      final selected = <String>[];
      final customizations = item['customization_snapshot'];
      if (customizations is List) {
        for (final group in customizations.whereType<Map>()) {
          final options = group['options'];
          if (options is List) {
            selected.addAll(
              options.whereType<Map>().map(
                (option) => option['name'].toString(),
              ),
            );
          }
        }
      }
      return '$title · $quantity×${selected.isEmpty ? '' : ' · ${selected.join(', ')}'}';
    }).toList();
    return [
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          '$label: ${names.isEmpty ? 'Tidak ada item' : names.join('  |  ')}',
          style: const TextStyle(color: muted, fontSize: 11),
        ),
      ),
    ];
  }

  Future<void> _respond(Map<String, dynamic> change, bool approve) async {
    final id = toInt(change['id']);
    if (id <= 0 || !_responding.add(id)) return;
    setState(() {});
    try {
      await ApiClient.instance.respondOrderModification(
        widget.orderId,
        id,
        approve: approve,
      );
      if (mounted) await _load();
    } on ApiException catch (e) {
      if (mounted) showAppNotice(context, e.message);
    } finally {
      _responding.remove(id);
      if (mounted) setState(() {});
    }
  }

  Future<void> _payModification(Map<String, dynamic> change) async {
    final id = toInt(change['id']);
    final payment = change['additional_payment'];
    final paymentRow = payment is Map ? payment['payment'] : null;
    final paymentId = paymentRow is Map ? toInt(paymentRow['id']) : 0;
    if (id <= 0 || paymentId <= 0 || !_payingModification.add(id)) return;
    setState(() {});
    try {
      final initialized = await ApiClient.instance.initializePayment(paymentId);
      final attempt = initialized['attempt'];
      final redirectUrl = attempt is Map
          ? attempt['redirect_url']?.toString()
          : null;
      if (redirectUrl == null || Uri.tryParse(redirectUrl)?.scheme != 'https') {
        throw const ApiException('Tautan pembayaran tambahan belum tersedia.');
      }
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => MidtransPaymentPage(url: redirectUrl),
        ),
      );
      if (mounted) await _load();
    } on ApiException catch (e) {
      if (mounted) showAppNotice(context, e.message);
    } finally {
      _payingModification.remove(id);
      if (mounted) setState(() {});
    }
  }

  Widget _header(OrderRecord order) {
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
                child: Text(
                  order.number,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              StatusPill(
                label: order.statusLabel,
                color: statusColor(order.status),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            order.restaurantName,
            style: const TextStyle(
              color: ink,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${formatDateTime(order.createdAt)} · ${order.deliveryLabel}',
            style: const TextStyle(color: muted, fontSize: 11),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                formatRupiah(order.total),
                style: const TextStyle(
                  color: burgundy,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Text(
                '${order.items.length} jenis item',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _itemsCard(OrderRecord order) {
    return _card(
      title: 'Item pesanan',
      child: Column(
        children: [
          for (var i = 0; i < order.items.length; i++) ...[
            _itemRow(order.items[i]),
            if (i != order.items.length - 1)
              const Divider(height: 20, color: Color(0xFFF4EAE6)),
          ],
        ],
      ),
    );
  }

  Widget _itemRow(OrderItemLine item) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 54,
            height: 54,
            child: AppImage(url: item.imageUrl),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name,
                style: const TextStyle(
                  color: ink,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${item.quantity}x ${formatRupiah(item.unitPrice)}',
                style: const TextStyle(color: muted, fontSize: 10.5),
              ),
              if (item.notes != null && item.notes!.trim().isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  item.notes!,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 10,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          formatRupiah(item.subtotal),
          style: const TextStyle(
            color: ink,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _totalsCard(OrderRecord order) {
    return _card(
      title: 'Rincian pembayaran',
      child: Column(
        children: [
          _row('Subtotal', order.subtotal),
          _row('Biaya pengantaran', order.deliveryFee),
          _row('Biaya layanan', order.serviceFee),
          if (order.discount > 0) _row('Diskon', -order.discount),
          const Divider(height: 20, color: Color(0xFFF4EAE6)),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Total',
                  style: TextStyle(
                    color: ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                formatRupiah(order.total),
                style: const TextStyle(
                  color: burgundy,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _deliveryCard(OrderRecord order) {
    return _card(
      title: order.isPickup ? 'Pengambilan' : 'Alamat pengantaran',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (order.isPickup)
            const Text(
              'Pesanan diambil langsung di warung.',
              style: TextStyle(color: ink, fontSize: 12),
            )
          else ...[
            Text(
              order.recipientName ?? '-',
              style: const TextStyle(
                color: ink,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              order.recipientPhone ?? '-',
              style: const TextStyle(color: muted, fontSize: 11),
            ),
            const SizedBox(height: 6),
            Text(
              order.address ?? '-',
              style: const TextStyle(color: ink, fontSize: 11.5, height: 1.45),
            ),
          ],
          if (order.notes != null && order.notes!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cream,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Catatan: ${order.notes}',
                style: const TextStyle(
                  color: muted,
                  fontSize: 10.5,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _proofCard(OrderRecord order) {
    return _card(
      title: 'Bukti pengantaran',
      child: _proofLoading
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(18),
                child: CircularProgressIndicator(color: burgundy),
              ),
            )
          : _proofBytes != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    _proofBytes!,
                    width: double.infinity,
                    height: 220,
                    fit: BoxFit.cover,
                  ),
                ),
                if (order.proofUploadedAt != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Diunggah ${formatDateTime(order.proofUploadedAt!)}',
                    style: const TextStyle(color: muted, fontSize: 11),
                  ),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _proofError ?? 'Bukti pengantaran belum tersedia.',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
                if (_proofError != null && order.proofAssignmentId != null)
                  TextButton.icon(
                    onPressed: () => _loadProof(order.proofAssignmentId!),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Coba lagi'),
                  ),
              ],
            ),
    );
  }

  Widget _paymentCard(OrderRecord order) {
    final payment = _payment;
    final status = payment?.status ?? (order.isActive ? 'unpaid' : '-');
    return _card(
      title: 'Pembayaran',
      child: Row(
        children: [
          const Icon(
            Icons.account_balance_wallet_outlined,
            color: burgundy,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  payment?.methodLabel ?? 'Belum ada data pembayaran',
                  style: const TextStyle(
                    color: ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (payment != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    payment.number,
                    style: const TextStyle(color: muted, fontSize: 10),
                  ),
                ],
              ],
            ),
          ),
          if (payment != null)
            StatusPill(label: payment.statusLabel, color: statusColor(status)),
        ],
      ),
    );
  }

  Widget _card({required String title, required Widget child}) {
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
          Text(
            title,
            style: const TextStyle(
              color: ink,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _row(String label, int value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: muted, fontSize: 11.5),
            ),
          ),
          Text(
            formatRupiah(value),
            style: const TextStyle(color: ink, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}
