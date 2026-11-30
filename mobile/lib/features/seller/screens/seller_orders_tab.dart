import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/reveal.dart';
import '../../../core/widgets/skeleton.dart';
import '../seller_controller.dart';
import '../widgets/seller_widgets.dart';

class SellerOrdersTab extends StatefulWidget {
  const SellerOrdersTab({
    super.key,
    required this.controller,
    required this.onOpenOrder,
    required this.onAction,
  });

  final SellerController controller;
  final void Function(Map<String, dynamic> order) onOpenOrder;
  final OrderActionCallback onAction;

  @override
  State<SellerOrdersTab> createState() => _SellerOrdersTabState();
}

class _SellerOrdersTabState extends State<SellerOrdersTab> {
  OrderGroup _group = OrderGroup.fresh;

  static const _labels = ['Baru', 'Diproses', 'Siap', 'Riwayat'];

  static const _empty = {
    OrderGroup.fresh: (
      Icons.notifications_none_rounded,
      'Belum ada pesanan baru',
      'Pesanan yang masuk akan tampil di sini dan menunggu konfirmasimu.',
    ),
    OrderGroup.processing: (
      Icons.soup_kitchen_outlined,
      'Tidak ada pesanan diproses',
      'Pesanan yang sudah kamu terima dan sedang disiapkan muncul di sini.',
    ),
    OrderGroup.ready: (
      Icons.shopping_bag_outlined,
      'Tidak ada pesanan siap',
      'Pesanan yang menunggu diambil atau sedang diantar muncul di sini.',
    ),
    OrderGroup.history: (
      Icons.history_rounded,
      'Riwayat masih kosong',
      'Pesanan selesai, ditolak, atau dibatalkan akan tersimpan di sini.',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final list = c.ordersIn(_group);
        final counts = [for (final g in OrderGroup.values) c.ordersIn(g).length];
        final empty = _empty[_group]!;

        return Column(
          children: [
            RootHeader(
              title: 'Pesanan',
              subtitle: c.restaurant == null
                  ? 'Belum ada warung aktif'
                  : '${c.orders.length} pesanan terbaru di ${c.restaurantName}',
            ),
            const SizedBox(height: 14),
            ChipRow(
              labels: _labels,
              selected: _group.index,
              counts: [counts[0], counts[1], counts[2], 0],
              onSelected: (i) => setState(() => _group = OrderGroup.values[i]),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: RefreshIndicator(
                color: burgundy,
                onRefresh: c.loadOrders,
                child: c.loading
                    ? const SkeletonPulse(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
                          child: Column(
                            children: [
                              SkeletonBox(height: 150, radius: 20),
                              SizedBox(height: 12),
                              SkeletonBox(height: 150, radius: 20),
                            ],
                          ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          if (c.error != null)
                            EmptyPanel(
                              icon: Icons.cloud_off_rounded,
                              title: 'Pesanan belum bisa dimuat',
                              body: c.error!,
                              actionLabel: 'Coba lagi',
                              onAction: c.loadRestaurants,
                            )
                          else if (c.restaurant == null)
                            const EmptyPanel(
                              icon: Icons.storefront_outlined,
                              title: 'Belum ada warung aktif',
                              body: 'Pesanan akan muncul setelah warung berstatus aktif.',
                            )
                          else if (list.isEmpty)
                            EmptyPanel(
                              icon: empty.$1,
                              title: empty.$2,
                              body: empty.$3,
                            )
                          else
                            for (var i = 0; i < list.length; i++)
                              Padding(
                                key: ValueKey('${_group.name}-${list[i]['id']}'),
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Reveal(
                                  delay: Duration(milliseconds: 60 * (i < 6 ? i : 6)),
                                  child: SellerOrderCard(
                                    order: list[i],
                                    busy: c.changingStatus,
                                    onAction: widget.onAction,
                                    onOpen: () => widget.onOpenOrder(list[i]),
                                  ),
                                ),
                              ),
                        ],
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}
