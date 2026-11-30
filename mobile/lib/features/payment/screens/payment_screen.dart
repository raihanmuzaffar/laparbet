import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../services/api_client.dart';
import '../../../services/cart_badge_store.dart';
import '../../address/models/address.dart';
import '../../cart/models/cart_models.dart';
import '../../orders/models/order_models.dart';
import '../../orders/screens/order_status_screen.dart';

class PaymentScreen extends StatefulWidget {
  const PaymentScreen({
    super.key,
    required this.carts,
    required this.address,
    required this.deliveryMethod,
    required this.notes,
  });

  final List<CartGroup> carts;
  final DeliveryAddress? address;
  final String deliveryMethod;
  final String notes;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  String _method = 'cod';
  bool _submitting = false;

  int get _total => widget.carts.fold(0, (sum, cart) => sum + cart.subtotal);

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      final payload = await ApiClient.instance.checkout(
        paymentMethod: _method,
        carts: widget.carts
            .map(
              (cart) => {
                'cart_id': cart.id,
                'delivery_method': widget.deliveryMethod,
                if (widget.deliveryMethod != 'pickup') ...{
                  if (int.tryParse(widget.address?.id ?? '') != null)
                    'address_id': int.parse(widget.address!.id),
                  'recipient_name': widget.address?.recipientName,
                  'recipient_phone': widget.address?.phone,
                  'delivery_address': widget.address?.address,
                  'delivery_latitude': widget.address?.latitude,
                  'delivery_longitude': widget.address?.longitude,
                },
                if (widget.notes.isNotEmpty) 'notes': widget.notes,
              },
            )
            .toList(),
      );

      final data = payload['data'];
      final orderRows = data is Map ? data['orders'] : null;
      final paymentRow = data is Map ? data['payment'] : null;
      final orders = orderRows is List
          ? orderRows
                .whereType<Map>()
                .map(
                  (row) => OrderRecord.fromJson(Map<String, dynamic>.from(row)),
                )
                .toList()
          : <OrderRecord>[];
      final payment = paymentRow is Map
          ? Map<String, dynamic>.from(paymentRow)
          : null;

      if (orders.isEmpty || payment == null) {
        throw const ApiException('Server tidak mengembalikan pesanan.');
      }

      await CartBadgeStore.instance.refresh();

      String? redirectUrl;
      String? paymentWarning;
      if (_method == 'midtrans') {
        try {
          final initialized = await ApiClient.instance.initializePayment(
            _toInt(payment['id']),
          );
          final attempt = initialized['attempt'];
          if (attempt is Map) {
            redirectUrl = attempt['redirect_url']?.toString();
          }
        } on ApiException catch (error) {
          paymentWarning = error.message;
        }
      }

      if (!mounted) return;
      if (redirectUrl != null && redirectUrl.isNotEmpty) {
        await _showPaymentLink(redirectUrl);
      } else if (paymentWarning != null && mounted) {
        showAppNotice(context, paymentWarning);
      }

      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        customerRoute(
          OrderStatusScreen(initialOrders: orders, payment: payment),
        ),
        (route) => route.isFirst,
      );
    } on ApiException catch (error) {
      if (mounted) showAppNotice(context, error.message);
    } catch (_) {
      if (mounted) showAppNotice(context, 'Checkout gagal. Coba lagi.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showPaymentLink(String url) async {
    final uri = Uri.tryParse(url);

    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      showAppNotice(context, 'Tautan pembayaran Midtrans tidak valid.');
      return;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MidtransPaymentPage(url: uri.toString()),
      ),
    );
  }

  int _toInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: const CustomerAppBar(title: 'Pilih Pembayaran'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFF2E6E2)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Total pembayaran',
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        formatRupiah(_total),
                        style: const TextStyle(
                          color: burgundy,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.receipt_long_rounded,
                  color: burgundy,
                  size: 34,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle(
            title: 'Metode pembayaran',
            padding: EdgeInsets.zero,
          ),
          const SizedBox(height: 10),
          _PaymentTile(
            selected: _method == 'cod',
            icon: Icons.payments_outlined,
            title: 'Bayar di tempat (COD)',
            subtitle: 'Bayar tunai saat pesanan diterima atau diambil.',
            onTap: () => setState(() => _method = 'cod'),
          ),
          const SizedBox(height: 10),
          _PaymentTile(
            selected: _method == 'midtrans',
            icon: Icons.account_balance_wallet_outlined,
            title: 'Midtrans',
            subtitle:
                'Bayar online lewat tautan pembayaran yang dibuat server.',
            onTap: () => setState(() => _method = 'midtrans'),
          ),
          const SizedBox(height: 16),
          const _PaymentNote(),
          const SizedBox(height: 20),
          AppButton(
            label: 'Buat pesanan',
            loading: _submitting,
            onPressed: _submitting ? null : _submit,
            icon: Icons.check_circle_outline_rounded,
          ),
        ],
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? burgundy : const Color(0xFFF2E6E2),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: selected ? dustyPink : cream,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: burgundy, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: muted,
                      fontSize: 10.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? burgundy : muted,
              size: 21,
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentNote extends StatelessWidget {
  const _PaymentNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: dustyPink,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 16, color: burgundy),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Pesanan COD tetap menunggu konfirmasi warung. Pembayaran Midtrans membutuhkan tautan gateway yang aktif di server.',
              style: TextStyle(
                color: burgundy,
                fontSize: 10.5,
                height: 1.45,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MidtransPaymentPage extends StatefulWidget {
  const MidtransPaymentPage({super.key, required this.url});

  final String url;

  @override
  State<MidtransPaymentPage> createState() => _MidtransPaymentPageState();
}

class _MidtransPaymentPageState extends State<MidtransPaymentPage> {
  late final WebViewController _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() => _loading = false);
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(
        backgroundColor: cream,
        foregroundColor: ink,
        elevation: 0,
        title: const Text('Pembayaran Midtrans'),
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            const LinearProgressIndicator(
              color: burgundy,
              backgroundColor: Color(0xFFF2E6E2),
            ),
        ],
      ),
    );
  }
}
