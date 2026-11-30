import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/reveal.dart';
import '../../../core/widgets/skeleton.dart';
import '../seller_store.dart';
import '../widgets/seller_widgets.dart';
import 'seller_menu_form_screen.dart';

class SellerMenuTab extends StatefulWidget {
  const SellerMenuTab({super.key, required this.store});

  final SellerStore store;

  @override
  State<SellerMenuTab> createState() => _SellerMenuTabState();
}

class _SellerMenuTabState extends State<SellerMenuTab> {
  final _search = TextEditingController();
  final Set<int> _busyIds = {};
  int _category = 0; // 0 = semua

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openForm([SellerMenuItem? item]) {
    Navigator.of(context).push(
      customerRoute(SellerMenuFormScreen(store: widget.store, item: item)),
    );
  }

  Future<void> _toggle(SellerMenuItem item, bool value) async {
    if (_busyIds.contains(item.id)) return;
    setState(() => _busyIds.add(item.id));
    final error = await widget.store.toggleAvailable(item, value);
    if (mounted) {
      setState(() => _busyIds.remove(item.id));
      if (error != null) showAppNotice(context, error);
    }
  }

  Future<bool> _confirmAndDelete(SellerMenuItem item) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: cream,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: const Text(
              'Hapus menu ini?',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            content: Text(
              '${item.name} tidak akan tampil lagi di warungmu.',
              style: const TextStyle(color: muted, height: 1.4),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                style: TextButton.styleFrom(foregroundColor: coral),
                child: const Text('Hapus', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ) ??
        false;

    if (!confirmed) return false;

    final error = await widget.store.deleteMenu(item);
    if (!mounted) return error == null;
    if (error != null) {
      showAppNotice(context, error);
      return false;
    }
    showAppNotice(context, '${item.name} berhasil dihapus.');
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final categories = store.categories;
        final selectedCategory =
            _category > 0 && _category <= categories.length ? _category : 0;
        final query = _search.text.trim().toLowerCase();
        final list = store.menu.where((m) {
          if (selectedCategory > 0 &&
              m.categoryId != categories[selectedCategory - 1].id) {
            return false;
          }
          return query.isEmpty || m.name.toLowerCase().contains(query);
        }).toList();

        return Stack(
          fit: StackFit.expand,
          children: [
            Column(
              children: [
                RootHeader(
                  title: 'Menu',
                  subtitle: '${store.availableCount} dari ${store.menu.length} menu tersedia',
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Cari menu',
                      isDense: true,
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Hapus pencarian',
                              icon: const Icon(Icons.close_rounded, size: 20),
                              onPressed: () => setState(_search.clear),
                            ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: const BorderSide(color: Color(0xFFF0D9D9)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: const BorderSide(color: Color(0xFFF0D9D9)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: const BorderSide(color: burgundy, width: 1.4),
                      ),
                    ),
                  ),
                ),
                ChipRow(
                  labels: ['Semua', ...categories.map((c) => c.name)],
                  selected: selectedCategory,
                  onSelected: (i) => setState(() => _category = i),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: RefreshIndicator(
                    color: burgundy,
                    onRefresh: store.loadMenu,
                    child: store.menuLoading && store.menu.isEmpty
                        ? const SkeletonPulse(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
                              child: Column(
                                children: [
                                  SkeletonBox(height: 92, radius: 20),
                                  SizedBox(height: 12),
                                  SkeletonBox(height: 92, radius: 20),
                                  SizedBox(height: 12),
                                  SkeletonBox(height: 92, radius: 20),
                                ],
                              ),
                            ),
                          )
                        : store.menuError != null && store.menu.isEmpty
                            ? ListView(
                                padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
                                physics: const AlwaysScrollableScrollPhysics(),
                                children: [
                                  EmptyPanel(
                                    icon: Icons.cloud_off_rounded,
                                    title: 'Menu belum bisa dimuat',
                                    body: store.menuError!,
                                    actionLabel: 'Coba lagi',
                                    onAction: store.loadMenu,
                                  ),
                                ],
                              )
                            : store.restaurantId == null
                                ? ListView(
                                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
                                    physics: const AlwaysScrollableScrollPhysics(),
                                    children: const [
                                      EmptyPanel(
                                        icon: Icons.storefront_outlined,
                                        title: 'Belum ada warung aktif',
                                        body: 'Menu dapat dikelola setelah warung berstatus aktif.',
                                      ),
                                    ],
                                  )
                                : list.isEmpty
                                    ? ListView(
                                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
                                        physics: const AlwaysScrollableScrollPhysics(),
                                        children: [
                                          EmptyPanel(
                                            icon: Icons.restaurant_menu_rounded,
                                            title: query.isEmpty
                                                ? 'Belum ada menu'
                                                : 'Menu tidak ditemukan',
                                            body: query.isEmpty
                                                ? 'Tambahkan menu pertamamu supaya pelanggan bisa memesan.'
                                                : 'Coba kata kunci lain atau ganti kategori.',
                                            actionLabel: query.isEmpty ? 'Tambah menu' : null,
                                            onAction: _openForm,
                                          ),
                                        ],
                                      )
                                    : ListView.builder(
                                        padding: const EdgeInsets.fromLTRB(20, 6, 20, 110),
                                        physics: const AlwaysScrollableScrollPhysics(),
                                        itemCount: list.length,
                                        itemBuilder: (context, i) {
                                          final item = list[i];
                                          return Padding(
                                            key: ValueKey(item.id),
                                            padding: const EdgeInsets.only(bottom: 12),
                                            child: Reveal(
                                              delay: Duration(
                                                milliseconds: 45 * (i < 6 ? i : 6),
                                              ),
                                              child: _MenuRow(
                                                item: item,
                                                busy: _busyIds.contains(item.id),
                                                onTap: () => _openForm(item),
                                                onToggle: (v) => _toggle(item, v),
                                                onConfirmDelete: () => _confirmAndDelete(item),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                  ),
                ),
              ],
            ),
            if (store.restaurantId != null)
              Positioned(
                right: 20,
                bottom: 16,
                child: _AddButton(onTap: () => _openForm()),
              ),
          ],
        );
      },
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Tambah menu',
      child: Material(
        color: burgundy,
        borderRadius: BorderRadius.circular(999),
        elevation: 4,
        shadowColor: authRedDark.withValues(alpha: 0.4),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 20, 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add_rounded, color: Colors.white, size: 22),
                SizedBox(width: 6),
                Text(
                  'Tambah menu',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.item,
    required this.busy,
    required this.onTap,
    required this.onToggle,
    required this.onConfirmDelete,
  });

  final SellerMenuItem item;
  final bool busy;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;
  final Future<bool> Function() onConfirmDelete;

  @override
  Widget build(BuildContext context) {
    final off = !item.available || item.soldOut;
    final stockLabel = item.soldOut
        ? 'Stok habis'
        : item.stock == null
            ? 'Stok tidak dibatasi'
            : 'Stok ${item.stock}';

    return Dismissible(
      key: ValueKey('dismiss-${item.id}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => onConfirmDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(
          color: coral,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      child: SellerCard(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Opacity(
              opacity: off ? 0.45 : 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox.square(
                  dimension: 60,
                  child: AppImage(
                    url: item.imageUrl,
                    fallback: DishThumb(category: item.category, seed: item.id),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: off ? muted : ink,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    formatRupiah(item.price),
                    style: const TextStyle(
                      color: burgundy,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      StatusPill(
                        label: stockLabel,
                        color: item.soldOut ? coral : muted,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                SellerSwitch(
                  value: item.available,
                  semanticLabel: 'Tampilkan ${item.name}',
                  onChanged: busy ? null : onToggle,
                ),
                Text(
                  item.available ? 'Tampil' : 'Disembunyikan',
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
