import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../services/api_client.dart';
import '../../../services/cart_badge_store.dart';
import '../../checkout/screens/checkout_screen.dart';
import '../models/cart_models.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  List<CartGroup> _carts = const [];
  final Set<int> _busy = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final rows = await ApiClient.instance.carts();
      if (!mounted) return;
      setState(() {
        _carts = rows.map(CartGroup.fromJson).toList();
        _loading = false;
        _error = null;
      });
      await CartBadgeStore.instance.refresh();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Tidak dapat memuat keranjang.';
        _loading = false;
      });
    }
  }

  int get _totalItems => _carts.fold(0, (sum, cart) => sum + cart.totalItems);
  int get _subtotal => _carts.fold(0, (sum, cart) => sum + cart.subtotal);

  Future<void> _changeQty(CartLine line, int quantity) async {
    if (quantity < 1 || _busy.contains(line.id)) return;
    setState(() => _busy.add(line.id));
    try {
      await ApiClient.instance.updateCartItem(line.id, quantity: quantity);
      await _load(showSpinner: false);
    } on ApiException catch (error) {
      if (mounted) showAppNotice(context, error.message);
    } finally {
      if (mounted) setState(() => _busy.remove(line.id));
    }
  }

  Future<void> _remove(CartLine line) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Hapus item?',
          style: TextStyle(fontWeight: FontWeight.w800, color: ink),
        ),
        content: Text(
          '${line.name} akan dihapus dari keranjang.',
          style: const TextStyle(color: muted, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: coral),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy.add(line.id));
    try {
      await ApiClient.instance.removeCartItem(line.id);
      await _load(showSpinner: false);
      if (mounted) showAppNotice(context, '${line.name} dihapus.');
    } on ApiException catch (error) {
      if (mounted) showAppNotice(context, error.message);
    } finally {
      if (mounted) setState(() => _busy.remove(line.id));
    }
  }

  Future<void> _editNotes(CartLine line) async {
    final saved = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) =>
          _NotesSheet(name: line.name, initial: line.notes ?? ''),
    );
    if (saved == null) return;

    setState(() => _busy.add(line.id));
    try {
      await ApiClient.instance.updateCartItem(line.id, notes: saved);
      await _load(showSpinner: false);
    } on ApiException catch (error) {
      if (mounted) showAppNotice(context, error.message);
    } finally {
      if (mounted) setState(() => _busy.remove(line.id));
    }
  }

  Future<void> _checkout() async {
    final changed = await Navigator.of(context)
        .push<bool>(customerRoute(CheckoutScreen(carts: _carts)));
    if (changed == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final empty = !_loading && _error == null && _carts.isEmpty;

    return Scaffold(
      backgroundColor: cream,
      appBar: CustomerAppBar(
        title: 'Keranjang',
        actions: [
          if (_carts.isNotEmpty)
            TextButton(
              onPressed: () => _load(),
              child: const Text(
                'Muat ulang',
                style: TextStyle(
                  color: burgundy,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: burgundy,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
          children: [
            if (_loading && _carts.isEmpty)
              _skeleton()
            else if (_error != null)
              EmptyPanel(
                icon: Icons.wifi_off_rounded,
                title: 'Keranjang gagal dimuat',
                body: _error!,
                actionLabel: 'Coba lagi',
                onAction: _load,
              )
            else if (empty)
              const EmptyPanel(
                icon: Icons.shopping_basket_outlined,
                title: 'Keranjang masih kosong',
                body: 'Pilih menu dari warung favoritmu, lalu kembali ke sini.',
              )
            else
              for (final cart in _carts) ...[
                _cartGroup(cart),
                const SizedBox(height: 16),
              ],
          ],
        ),
      ),
      bottomNavigationBar: empty || _error != null
          ? null
          : SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x1A590912),
                      blurRadius: 18,
                      offset: Offset(0, -4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$_totalItems item',
                            style: const TextStyle(color: muted, fontSize: 11),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            formatRupiah(_subtotal),
                            style: const TextStyle(
                              color: burgundy,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 190,
                      child: AppButton(
                        label: 'Lanjut checkout',
                        onPressed: _loading ? null : _checkout,
                        icon: Icons.arrow_forward_rounded,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _cartGroup(CartGroup cart) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFF2E6E2)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Row(
              children: [
                const Icon(Icons.storefront_rounded, size: 17, color: burgundy),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    cart.restaurantName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                StatusPill(
                  label: cart.restaurantOpen ? 'Buka' : 'Tutup',
                  color: cart.restaurantOpen ? authCustomerGreen : muted,
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF4EAE6)),
          for (var i = 0; i < cart.items.length; i++) ...[
            _cartLine(cart.items[i]),
            if (i != cart.items.length - 1)
              const Divider(
                height: 1,
                indent: 14,
                endIndent: 14,
                color: Color(0xFFF4EAE6),
              ),
          ],
        ],
      ),
    );
  }

  Widget _cartLine(CartLine line) {
    final busy = _busy.contains(line.id);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: AppImage(url: line.imageUrl),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: ink,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      formatRupiah(line.unitPrice),
                      style: const TextStyle(
                        color: authRed,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (line.customizationSnapshot.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        line.customizationSnapshot
                            .expand(
                              (group) => (group['options'] as List? ?? const [])
                                  .whereType<Map>()
                                  .map((option) => option['name'].toString()),
                            )
                            .join(', '),
                        style: const TextStyle(color: muted, fontSize: 10.5),
                      ),
                    ],
                    if (line.notes != null &&
                        line.notes!.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        line.notes!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: muted,
                          fontSize: 10.5,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              busy
                  ? const SizedBox(
                      width: 30,
                      height: 30,
                      child: Padding(
                        padding: EdgeInsets.all(7),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _remove(line),
                      child: const SizedBox(
                        width: 30,
                        height: 30,
                        child: Icon(
                          Icons.delete_outline_rounded,
                          size: 19,
                          color: muted,
                        ),
                      ),
                    ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton.icon(
                onPressed: busy ? null : () => _editNotes(line),
                style: TextButton.styleFrom(
                  foregroundColor: burgundy,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.edit_note_rounded, size: 17),
                label: Text(
                  line.notes == null || line.notes!.trim().isEmpty
                      ? 'Tambah catatan'
                      : 'Ubah catatan',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              QtyStepper(
                value: line.quantity,
                compact: true,
                onChanged: (value) => _changeQty(line, value),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 78,
                child: Text(
                  formatRupiah(line.subtotal),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _skeleton() {
    return SkeletonPulse(
      child: Column(
        children: [
          for (var i = 0; i < 3; i++) ...[
            const SkeletonBox(height: 150, radius: 22),
            if (i != 2) const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}

class _NotesSheet extends StatefulWidget {
  const _NotesSheet({required this.name, required this.initial});

  final String name;
  final String initial;

  @override
  State<_NotesSheet> createState() => _NotesSheetState();
}

class _NotesSheetState extends State<_NotesSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Catatan item',
            style: TextStyle(
              color: ink,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(widget.name, style: const TextStyle(color: muted, fontSize: 12)),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLines: 3,
            maxLength: 300,
            decoration: const InputDecoration(
              hintText: 'Contoh: pedas sedang, tanpa bawang',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          AppButton(
            label: 'Simpan catatan',
            onPressed: () => Navigator.of(context).pop(_controller.text),
          ),
        ],
      ),
    );
  }
}
