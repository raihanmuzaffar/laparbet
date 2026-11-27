import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../address/address_store.dart';
import '../../address/models/address.dart';
import '../../cart/models/cart_models.dart';
import '../../payment/screens/payment_screen.dart';
import 'address_list_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.carts});

  final List<CartGroup> carts;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final TextEditingController _notes = TextEditingController();
  DeliveryAddress? _address;
  String _deliveryMethod = 'restaurant_delivery';
  bool _loadingAddress = true;

  int get _totalItems =>
      widget.carts.fold(0, (sum, cart) => sum + cart.totalItems);
  int get _subtotal =>
      widget.carts.fold(0, (sum, cart) => sum + cart.subtotal);

  @override
  void initState() {
    super.initState();
    _loadAddress();
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _loadAddress() async {
    await AddressStore.instance.ensureLoaded();
    if (!mounted) return;
    setState(() {
      _address = AddressStore.instance.primary;
      _loadingAddress = false;
    });
  }

  Future<void> _pickAddress() async {
    final picked = await Navigator.of(context).push<DeliveryAddress>(
      customerRoute(const AddressListScreen(selectMode: true)),
    );
    if (picked == null || !mounted) return;
    setState(() => _address = picked);
  }

  Future<void> _continue() async {
    if (_deliveryMethod != 'pickup' && _address == null) {
      showAppNotice(context, 'Pilih alamat pengantaran terlebih dahulu.');
      await _pickAddress();
      return;
    }

    final paid = await Navigator.of(context).push<bool>(
      customerRoute(
        PaymentScreen(
          carts: widget.carts,
          address: _address,
          deliveryMethod: _deliveryMethod,
          notes: _notes.text.trim(),
        ),
      ),
    );
    if (paid == true && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final delivery = _deliveryMethod != 'pickup';

    return Scaffold(
      backgroundColor: cream,
      appBar: const CustomerAppBar(title: 'Checkout'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
        children: [
          if (widget.carts.length > 1)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: _Notice(
                icon: Icons.info_outline_rounded,
                text:
                    'Pesanan dari warung berbeda akan dibuat sebagai pesanan terpisah.',
              ),
            ),
          const SectionTitle(title: 'Metode', padding: EdgeInsets.zero),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MethodCard(
                  icon: Icons.delivery_dining_rounded,
                  title: 'Diantar',
                  subtitle: 'Ke alamat kamu',
                  selected: delivery,
                  onTap: () =>
                      setState(() => _deliveryMethod = 'restaurant_delivery'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MethodCard(
                  icon: Icons.storefront_rounded,
                  title: 'Ambil sendiri',
                  subtitle: 'Datang ke warung',
                  selected: !delivery,
                  onTap: () => setState(() => _deliveryMethod = 'pickup'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (delivery) ...[
            Row(
              children: [
                const Expanded(
                  child: SectionTitle(
                    title: 'Alamat pengantaran',
                    padding: EdgeInsets.zero,
                  ),
                ),
                TextButton(
                  onPressed: _pickAddress,
                  child: const Text(
                    'Ubah',
                    style: TextStyle(
                      color: burgundy,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (_loadingAddress)
              const _LoadingAddress()
            else if (_address == null)
              _EmptyAddress(onTap: _pickAddress)
            else
              _AddressSummary(address: _address!, onTap: _pickAddress),
          ] else
            const _Notice(
              icon: Icons.storefront_rounded,
              text:
                  'Pesanan akan disiapkan untuk diambil langsung di warung. Bawa nomor pesanan saat mengambil.',
            ),
          const SizedBox(height: 20),
          const SectionTitle(title: 'Ringkasan pesanan', padding: EdgeInsets.zero),
          const SizedBox(height: 10),
          for (final cart in widget.carts) ...[
            _CartSummary(cart: cart),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
          const SectionTitle(title: 'Catatan pesanan', padding: EdgeInsets.zero),
          const SizedBox(height: 8),
          TextField(
            controller: _notes,
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(
              hintText: 'Contoh: antar ke resepsionis, jangan dibel',
              counterText: '',
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFF2E6E2)),
            ),
            child: Column(
              children: [
                _MoneyRow(label: 'Subtotal ($_totalItems item)', value: _subtotal),
                const SizedBox(height: 8),
                _MoneyRow(
                  label: 'Biaya pengantaran',
                  value: 0,
                  subtle: true,
                ),
                const SizedBox(height: 8),
                const _MoneyRow(
                  label: 'Biaya layanan',
                  value: 0,
                  subtle: true,
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: Color(0xFFF4EAE6)),
                ),
                _MoneyRow(label: 'Total', value: _subtotal, strong: true),
                if (delivery) ...[
                  const SizedBox(height: 8),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Biaya pengantaran mengikuti aturan warung. Saat ini API mengirim 0.',
                      style: TextStyle(color: muted, fontSize: 10),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          AppButton(
            label: 'Pilih pembayaran',
            onPressed: _continue,
            icon: Icons.payments_outlined,
          ),
        ],
      ),
    );
  }
}

class _MethodCard extends StatelessWidget {
  const _MethodCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? burgundy : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? burgundy : const Color(0xFFF2E6E2),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              size: 22,
              color: selected ? Colors.white : burgundy,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                color: selected ? Colors.white : ink,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                color: selected
                    ? Colors.white.withValues(alpha: 0.78)
                    : muted,
                fontSize: 10.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddressSummary extends StatelessWidget {
  const _AddressSummary({required this.address, required this.onTap});

  final DeliveryAddress address;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFF2E6E2)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: dustyPink,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.place_outlined,
                color: burgundy,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${address.label} · ${address.recipientName}',
                    style: const TextStyle(
                      color: ink,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    address.phone,
                    style: const TextStyle(color: muted, fontSize: 10.5),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    address.oneLine,
                    style: const TextStyle(
                      color: ink,
                      fontSize: 11.5,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: muted),
          ],
        ),
      ),
    );
  }
}

class _EmptyAddress extends StatelessWidget {
  const _EmptyAddress({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: burgundy.withValues(alpha: 0.35),
            style: BorderStyle.solid,
          ),
        ),
        child: const Row(
          children: [
            Icon(Icons.add_location_alt_outlined, color: burgundy),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Tambah alamat pengantaran',
                style: TextStyle(
                  color: burgundy,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: burgundy),
          ],
        ),
      ),
    );
  }
}

class _LoadingAddress extends StatelessWidget {
  const _LoadingAddress();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 80,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class _CartSummary extends StatelessWidget {
  const _CartSummary({required this.cart});

  final CartGroup cart;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF2E6E2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  cart.restaurantName,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                formatRupiah(cart.subtotal),
                style: const TextStyle(
                  color: burgundy,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final line in cart.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                children: [
                  Text(
                    '${line.quantity}x',
                    style: const TextStyle(
                      color: burgundy,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      line.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: ink, fontSize: 11.5),
                    ),
                  ),
                  Text(
                    formatRupiah(line.subtotal),
                    style: const TextStyle(color: muted, fontSize: 11),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MoneyRow extends StatelessWidget {
  const _MoneyRow({
    required this.label,
    required this.value,
    this.subtle = false,
    this.strong = false,
  });

  final String label;
  final int value;
  final bool subtle;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: strong ? ink : (subtle ? muted : ink),
              fontSize: strong ? 13 : 11.5,
              fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
        Text(
          formatRupiah(value),
          style: TextStyle(
            color: strong ? burgundy : ink,
            fontSize: strong ? 16 : 11.5,
            fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: dustyPink,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: burgundy),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: burgundy,
                fontSize: 11,
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
