import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../services/api_client.dart';
import '../seller_controller.dart';
import '../widgets/seller_widgets.dart';
import '../../chat/chat_screen.dart';

/// Detail pesanan. Memuat ulang data terbaru dari backend saat dibuka dan
/// memakai [SellerController.changeStatus] yang sama dengan kartu pesanan.
Future<void> showSellerOrderSheet(
  BuildContext context, {
  required SellerController controller,
  required Map<String, dynamic> order,
  required OrderActionCallback onAction,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: cream,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scroll) => _OrderDetail(
        scroll: scroll,
        controller: controller,
        initialOrder: order,
        onAction: (o, a) async {
          final ok = await onAction(o, a);
          if (ok && sheetContext.mounted) {
            Navigator.of(sheetContext).pop();
          }
          return ok;
        },
      ),
    ),
  );
}

class _OrderDetail extends StatefulWidget {
  const _OrderDetail({
    required this.scroll,
    required this.controller,
    required this.initialOrder,
    required this.onAction,
  });

  final ScrollController scroll;
  final SellerController controller;
  final Map<String, dynamic> initialOrder;
  final OrderActionCallback onAction;

  @override
  State<_OrderDetail> createState() => _OrderDetailState();
}

class _OrderDetailState extends State<_OrderDetail> {
  late Map<String, dynamic> _order = widget.initialOrder;
  bool _refreshing = false;
  String? _refreshError;
  bool _sendingChange = false;

  Future<void> _requestItemChange() async {
    final items = itemsOf(_order);
    if (items.isEmpty) return;
    final candidates = items.where((item) => toInt(item['id']) > 0).toList();
    if (candidates.isEmpty) return;
    final restaurantId = toInt(_order['restaurant_id']);
    List<Map<String, dynamic>> menus;
    try {
      menus = await ApiClient.instance.sellerMenuItems(restaurantId);
      menus = menus.where((menu) => menu['is_available'] == true).toList();
    } on ApiException catch (e) {
      if (mounted) showAppNotice(context, e.message);
      return;
    }
    final reason = TextEditingController();
    final quantity = TextEditingController(
      text: '${toInt(candidates.first['quantity'])}',
    );
    Map<String, dynamic>? selected = candidates.first;
    Map<String, dynamic>? replacement;
    Map<String, dynamic>? detail;
    final selectedOptions = <int>{};
    var mode = 'remove';
    var loadingDetail = false;

    Future<void> loadDetail(StateSetter setDialogState, int menuId) async {
      setDialogState(() => loadingDetail = true);
      try {
        final value = await ApiClient.instance.sellerMenuItem(
          restaurantId: restaurantId,
          menuItemId: menuId,
        );
        setDialogState(() {
          detail = value;
          selectedOptions.clear();
        });
      } on ApiException catch (e) {
        if (mounted) showAppNotice(context, e.message);
      } finally {
        setDialogState(() => loadingDetail = false);
      }
    }

    if (!mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Usulkan perubahan item'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: mode,
                    items: const [
                      DropdownMenuItem(
                        value: 'remove',
                        child: Text('Hapus item'),
                      ),
                      DropdownMenuItem(
                        value: 'replace',
                        child: Text('Ganti menu'),
                      ),
                      DropdownMenuItem(
                        value: 'customize',
                        child: Text('Ganti kustomisasi'),
                      ),
                    ],
                    onChanged: (value) async {
                      if (value == null) return;
                      setDialogState(() => mode = value);
                      if (value != 'remove' && selected != null) {
                        final menuId = value == 'customize'
                            ? toInt(selected!['menu_item_id'])
                            : toInt(replacement?['id']);
                        if (menuId > 0) {
                          await loadDetail(setDialogState, menuId);
                        }
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'Jenis perubahan',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<Map<String, dynamic>>(
                    initialValue: selected,
                    items: candidates
                        .map(
                          (item) => DropdownMenuItem(
                            value: item,
                            child: Text(
                              '${item['menu_name']} · ${item['quantity']}×',
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) async {
                      setDialogState(() => selected = value);
                      if (value != null && mode == 'customize') {
                        await loadDetail(
                          setDialogState,
                          toInt(value['menu_item_id']),
                        );
                      }
                    },
                    decoration: const InputDecoration(labelText: 'Item lama'),
                  ),
                  if (mode == 'replace') ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<Map<String, dynamic>>(
                      initialValue: replacement,
                      items: menus
                          .map(
                            (menu) => DropdownMenuItem(
                              value: menu,
                              child: Text(
                                '${menu['name']} · ${formatRupiah(toInt(menu['price']))}',
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (value) async {
                        setDialogState(() => replacement = value);
                        if (value != null) {
                          await loadDetail(setDialogState, toInt(value['id']));
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'Menu pengganti',
                      ),
                    ),
                  ],
                  if (mode != 'remove') ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: quantity,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Quantity baru',
                      ),
                    ),
                    if (loadingDetail)
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: CircularProgressIndicator(),
                      )
                    else
                      ..._customizationFields(
                        detail,
                        selectedOptions,
                        setDialogState,
                      ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: reason,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Alasan wajib',
                    ),
                  ),
                  if (selected != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        'Sebelum: ${selected!['menu_name']} · ${toInt(selected!['quantity'])}× · ${formatRupiah(toInt(selected!['subtotal']))}\n${_previewText(mode, selected!, replacement, detail, selectedOptions, newQuantity: int.tryParse(quantity.text) ?? 0)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Kirim untuk persetujuan'),
            ),
          ],
        ),
      ),
    );
    final newQuantity = int.tryParse(quantity.text) ?? 0;
    if (accepted != true ||
        selected == null ||
        reason.text.trim().length < 3 ||
        (mode != 'remove' &&
            (newQuantity < 1 || (mode == 'replace' && replacement == null)))) {
      reason.dispose();
      quantity.dispose();
      if (accepted == true && mounted) {
        showAppNotice(
          context,
          'Lengkapi alasan, menu pengganti, dan quantity yang valid.',
        );
      }
      return;
    }
    setState(() => _sendingChange = true);
    try {
      final orderId = toInt(_order['id']);
      final menuId = mode == 'remove'
          ? null
          : (mode == 'replace'
                ? toInt(replacement!['id'])
                : toInt(selected!['menu_item_id']));
      await ApiClient.instance.createOrderModification(
        restaurantId,
        orderId,
        reason: reason.text.trim(),
        changes: [
          {
            'order_item_id': toInt(selected!['id']),
            'menu_item_id': menuId,
            'quantity': mode == 'remove' ? 0 : newQuantity,
            if (mode != 'remove')
              'customization_option_ids': selectedOptions.toList(),
          },
        ],
      );
      if (mounted) {
        showAppNotice(
          context,
          'Permintaan dikirim. Item menunggu persetujuan customer.',
        );
      }
    } on ApiException catch (e) {
      if (mounted) showAppNotice(context, e.message);
    } finally {
      reason.dispose();
      quantity.dispose();
      if (mounted) setState(() => _sendingChange = false);
    }
  }

  String _previewText(
    String mode,
    Map<String, dynamic> oldItem,
    Map<String, dynamic>? replacement,
    Map<String, dynamic>? detail,
    Set<int> selectedOptions, {
    required int newQuantity,
  }) {
    if (mode == 'remove') {
      return 'Sesudah: item dihapus · Selisih ${formatRupiah(-toInt(oldItem['subtotal']))}';
    }
    var unit = replacement == null
        ? toInt(oldItem['unit_price'])
        : toInt(replacement['price']);
    final groups = detail?['customization_groups'];
    if (groups is List) {
      for (final group in groups.whereType<Map>()) {
        final options = group['options'];
        if (options is List) {
          for (final option in options.whereType<Map>()) {
            if (selectedOptions.contains(toInt(option['id']))) {
              unit += toInt(option['price']);
            }
          }
        }
      }
    }
    final total = unit * newQuantity;
    return 'Sesudah: ${(replacement ?? oldItem)['name'] ?? oldItem['menu_name']} · $newQuantity× · ${formatRupiah(total)}\nSelisih item: ${total - toInt(oldItem['subtotal']) >= 0 ? '+' : ''}${formatRupiah(total - toInt(oldItem['subtotal']))} (estimasi; harga final dihitung backend)';
  }

  List<Widget> _customizationFields(
    Map<String, dynamic>? menu,
    Set<int> selected,
    StateSetter setDialogState,
  ) {
    final groups = menu?['customization_groups'];
    if (groups is! List || groups.isEmpty) return const [];
    return groups.whereType<Map>().map((group) {
      final options = group['options'];
      if (options is! List) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 10),
          Text(
            group['name']?.toString() ?? 'Pilihan',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
          ),
          ...options
              .whereType<Map>()
              .where((option) => option['is_available'] == true)
              .map((option) {
                final id = toInt(option['id']);
                return CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: selected.contains(id),
                  title: Text(
                    '${option['name']} ${toInt(option['price']) == 0 ? '' : '+${formatRupiah(toInt(option['price']))}'}',
                  ),
                  onChanged: (checked) => setDialogState(() {
                    if (checked == true) {
                      selected.add(id);
                    } else {
                      selected.remove(id);
                    }
                  }),
                );
              }),
        ],
      );
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final orderId = toInt(_order['id']);
    if (orderId <= 0) return;

    setState(() {
      _refreshing = true;
      _refreshError = null;
    });

    try {
      final fresh = await widget.controller.refreshOrder(orderId);
      if (mounted) {
        setState(() {
          _order = fresh;
          _refreshing = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _refreshing = false;
          _refreshError = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _refreshing = false;
          _refreshError = 'Gagal memuat detail terbaru.';
        });
      }
    }
  }

  Widget _row(String label, String value, {bool strong = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: strong ? ink : muted,
                fontSize: strong ? 14.5 : 13,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: ink,
              fontSize: strong ? 16 : 13,
              fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    final status = order['status']?.toString() ?? 'pending';
    final items = itemsOf(order);
    final method = order['delivery_method']?.toString();
    final phone = order['recipient_phone']?.toString();
    final address = order['delivery_address']?.toString();
    final notes = order['notes']?.toString();
    final rejectionReason = order['rejection_reason']?.toString();
    final actions = SellerController.actionsFor(order);
    final extras = <(String, int)>[
      ('Subtotal', toInt(order['subtotal'])),
      ('Ongkos kirim', toInt(order['delivery_fee'])),
      ('Biaya layanan', toInt(order['service_fee'])),
    ].where((e) => e.$2 > 0).toList();
    final discount = toInt(order['discount']);

    return Column(
      children: [
        const SizedBox(height: 10),
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: const Color(0xFFE3D3D0),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        if (_refreshing)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: LinearProgressIndicator(
              minHeight: 2,
              color: burgundy,
              backgroundColor: dustyPink,
            ),
          ),
        Expanded(
          child: ListView(
            controller: widget.scroll,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            children: [
              if (_refreshError != null) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: coral.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _refreshError!,
                          style: const TextStyle(color: coral, fontSize: 12.5),
                        ),
                      ),
                      TextButton(
                        onPressed: _refresh,
                        child: const Text('Muat ulang'),
                      ),
                    ],
                  ),
                ),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order['order_number']?.toString() ?? 'Pesanan',
                      style: const TextStyle(
                        color: ink,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),
                  StatusPill(
                    label: orderStatusLabel(status, deliveryMethod: method),
                    color: statusColor(status),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              OrderProgress(status: status, deliveryMethod: method),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ChatScreen(
                      orderId: toInt(order['id']),
                      orderLabel:
                          order['order_number']?.toString() ?? 'Pesanan',
                    ),
                  ),
                ),
                icon: const Icon(Icons.forum_outlined),
                label: const Text('Chat dengan pelanggan'),
              ),
              if (status == 'rejected' &&
                  rejectionReason != null &&
                  rejectionReason.isNotEmpty &&
                  rejectionReason != 'null') ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: coral.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Alasan penolakan: $rejectionReason',
                    style: const TextStyle(
                      color: ink,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SellerCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.person_outline_rounded,
                          size: 18,
                          color: burgundy,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            customerNameOf(order),
                            style: const TextStyle(
                              color: ink,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          relativeTime(order['created_at']),
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ),
                    if (phone != null &&
                        phone.isNotEmpty &&
                        phone != 'null') ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.phone_outlined,
                            size: 18,
                            color: burgundy,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            phone,
                            style: const TextStyle(color: ink, fontSize: 13),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          method == 'pickup'
                              ? Icons.shopping_bag_outlined
                              : Icons.delivery_dining_outlined,
                          size: 18,
                          color: burgundy,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            method == 'pickup' ||
                                    address == null ||
                                    address.isEmpty ||
                                    address == 'null'
                                ? deliveryLabel(method)
                                : '${deliveryLabel(method)}\n$address',
                            style: const TextStyle(
                              color: ink,
                              fontSize: 13,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (['pending', 'confirmed', 'preparing'].contains(status)) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _sendingChange ? null : _requestItemChange,
                  icon: _sendingChange
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.edit_note_rounded),
                  label: const Text('Ajukan perubahan item'),
                ),
              ],
              const SizedBox(height: 14),
              const Padding(
                padding: EdgeInsets.only(left: 2, bottom: 8),
                child: Text(
                  'Menu dipesan',
                  style: TextStyle(
                    color: ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              SellerCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Column(
                  children: [
                    if (items.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Rincian menu tidak tersedia',
                          style: TextStyle(color: muted, fontSize: 13),
                        ),
                      ),
                    for (var i = 0; i < items.length; i++)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          border: i == items.length - 1
                              ? null
                              : const Border(
                                  bottom: BorderSide(color: sellerBorder),
                                ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${toInt(items[i]['quantity'])}×',
                              style: const TextStyle(
                                color: burgundy,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    items[i]['menu_name']?.toString() ?? 'Menu',
                                    style: const TextStyle(
                                      color: ink,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if ((items[i]['notes']?.toString() ?? '')
                                          .isNotEmpty &&
                                      items[i]['notes'].toString() != 'null')
                                    Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Text(
                                        'Catatan: ${items[i]['notes']}',
                                        style: const TextStyle(
                                          color: muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (toInt(items[i]['subtotal']) > 0)
                              Text(
                                formatRupiah(toInt(items[i]['subtotal'])),
                                style: const TextStyle(
                                  color: ink,
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (notes != null && notes.isNotEmpty && notes != 'null') ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF1D6),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.sticky_note_2_outlined,
                        size: 18,
                        color: Color(0xFFB57616),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          notes,
                          style: const TextStyle(
                            color: ink,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              SellerCard(
                child: Column(
                  children: [
                    for (final e in extras) _row(e.$1, formatRupiah(e.$2)),
                    if (discount > 0)
                      _row('Diskon', '-${formatRupiah(discount)}'),
                    if (extras.isNotEmpty || discount > 0)
                      const Divider(height: 18, color: sellerBorder),
                    _row(
                      'Total',
                      formatRupiah(toInt(order['total'])),
                      strong: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (actions.isNotEmpty)
          ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) => Container(
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                12 + MediaQuery.of(context).padding.bottom,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: sellerBorder)),
              ),
              child: Row(
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(
                      child: AppButton(
                        label: actions[i].label,
                        background: actions[i].destructive
                            ? dustyPink
                            : burgundy,
                        foreground: actions[i].destructive
                            ? coral
                            : Colors.white,
                        loading: widget.controller.changingStatus,
                        onPressed: widget.controller.changingStatus
                            ? null
                            : () => widget.onAction(order, actions[i].action),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}
