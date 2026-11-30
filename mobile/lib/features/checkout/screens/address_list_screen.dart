import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/skeleton.dart';
import '../../address/address_store.dart';
import '../../address/models/address.dart';
import '../../../services/api_client.dart';
import 'address_form_screen.dart';

class AddressListScreen extends StatefulWidget {
  const AddressListScreen({super.key, this.selectMode = false});

  final bool selectMode;

  @override
  State<AddressListScreen> createState() => _AddressListScreenState();
}

class _AddressListScreenState extends State<AddressListScreen> {
  List<DeliveryAddress> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await AddressStore.instance.ensureLoaded();
    } catch (error) {
      if (mounted) showAppNotice(context, _messageFor(error));
    }
    if (!mounted) return;
    setState(() {
      _items = AddressStore.instance.items;
      _loading = false;
    });
  }

  Future<void> _add() async {
    final result = await Navigator.of(context)
        .push<DeliveryAddress>(customerRoute(const AddressFormScreen()));
    if (result == null) return;
    try {
      await AddressStore.instance.upsert(result);
      await _load();
      if (mounted) showAppNotice(context, 'Alamat disimpan.');
    } catch (error) {
      if (mounted) showAppNotice(context, _messageFor(error));
    }
  }

  Future<void> _edit(DeliveryAddress address) async {
    final result = await Navigator.of(
      context,
    ).push<DeliveryAddress>(customerRoute(AddressFormScreen(initial: address)));
    if (result == null) return;
    try {
      await AddressStore.instance.upsert(result);
      await _load();
      if (mounted) showAppNotice(context, 'Alamat diperbarui.');
    } catch (error) {
      if (mounted) showAppNotice(context, _messageFor(error));
    }
  }

  Future<void> _delete(DeliveryAddress address) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Hapus alamat?',
          style: TextStyle(fontWeight: FontWeight.w800, color: ink),
        ),
        content: Text(
          '${address.label} untuk ${address.recipientName} akan dihapus dari perangkat ini.',
          style: const TextStyle(color: muted, fontSize: 13, height: 1.45),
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
    try {
      await AddressStore.instance.remove(address.id);
      await _load();
      if (mounted) showAppNotice(context, 'Alamat dihapus.');
    } catch (error) {
      if (mounted) showAppNotice(context, _messageFor(error));
    }
  }

  Future<void> _setPrimary(DeliveryAddress address) async {
    try {
      await AddressStore.instance.setPrimary(address.id);
      await _load();
      if (mounted) showAppNotice(context, 'Alamat utama diperbarui.');
    } catch (error) {
      if (mounted) showAppNotice(context, _messageFor(error));
    }
  }

  String _messageFor(Object error) {
    if (error is ApiException || error is AddressStorageException) {
      return error.toString();
    }
    return 'Alamat gagal disimpan. Coba lagi.';
  }

  void _select(DeliveryAddress address) {
    if (widget.selectMode) {
      Navigator.of(context).pop(address);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: CustomerAppBar(
        title: widget.selectMode ? 'Pilih Alamat' : 'Alamat Saya',
      ),
      body: RefreshIndicator(
        color: burgundy,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            if (_loading)
              SkeletonPulse(
                child: Column(
                  children: [
                    for (var i = 0; i < 2; i++) ...[
                      const SkeletonBox(height: 120, radius: 20),
                      if (i != 1) const SizedBox(height: 12),
                    ],
                  ],
                ),
              )
            else if (_items.isEmpty)
              EmptyPanel(
                icon: Icons.location_on_outlined,
                title: 'Belum ada alamat',
                body:
                    'Tambahkan alamat pengantaran supaya pesanan bisa dikirim.',
                actionLabel: 'Tambah alamat',
                onAction: _add,
              )
            else ...[
              if (widget.selectMode)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Pilih alamat untuk pesanan ini.',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ),
              for (final address in _items) ...[
                _AddressCard(
                  address: address,
                  selectMode: widget.selectMode,
                  onTap: () => _select(address),
                  onEdit: () => _edit(address),
                  onDelete: () => _delete(address),
                  onPrimary: () => _setPrimary(address),
                ),
                const SizedBox(height: 12),
              ],
            ],
            const SizedBox(height: 8),
            if (_items.isNotEmpty)
              OutlinedButton.icon(
                onPressed: _add,
                style: OutlinedButton.styleFrom(
                  foregroundColor: burgundy,
                  side: const BorderSide(color: burgundy),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text(
                  'Tambah alamat baru',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
            const SizedBox(height: 12),
            const Text(
              'Alamat tersimpan di akun dan akan tersedia kembali saat aplikasi dibuka.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 10.5, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({
    required this.address,
    required this.selectMode,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    required this.onPrimary,
  });

  final DeliveryAddress address;
  final bool selectMode;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onPrimary;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: selectMode ? onTap : null,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: address.isPrimary
                  ? burgundy.withValues(alpha: 0.35)
                  : const Color(0xFFF2E6E2),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: dustyPink,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      address.label,
                      style: const TextStyle(
                        color: burgundy,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (address.isPrimary) ...[
                    const SizedBox(width: 6),
                    const StatusPill(label: 'Utama', color: authCustomerGreen),
                  ],
                  const Spacer(),
                  if (!selectMode)
                    PopupMenuButton<String>(
                      tooltip: 'Aksi alamat',
                      onSelected: (value) {
                        if (value == 'edit') onEdit();
                        if (value == 'primary') onPrimary();
                        if (value == 'delete') onDelete();
                      },
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                          value: 'edit',
                          child: Text('Ubah alamat'),
                        ),
                        if (!address.isPrimary)
                          const PopupMenuItem(
                            value: 'primary',
                            child: Text('Jadikan utama'),
                          ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            'Hapus alamat',
                            style: TextStyle(color: coral),
                          ),
                        ),
                      ],
                      icon: const Icon(
                        Icons.more_horiz_rounded,
                        color: muted,
                        size: 20,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                address.recipientName,
                style: const TextStyle(
                  color: ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                address.phone,
                style: const TextStyle(color: muted, fontSize: 11.5),
              ),
              const SizedBox(height: 6),
              Text(
                address.oneLine,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: ink, fontSize: 12, height: 1.45),
              ),
              if (selectMode) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text(
                      'Pilih alamat ini',
                      style: TextStyle(
                        color: burgundy,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      color: burgundy,
                      size: 17,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
