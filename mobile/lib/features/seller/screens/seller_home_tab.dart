import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/reveal.dart';
import '../../../core/widgets/skeleton.dart';
import '../seller_controller.dart';
import '../seller_store.dart';
import '../../profile/screens/notifications_screen.dart';
import '../widgets/seller_widgets.dart';

class SellerHomeTab extends StatelessWidget {
  const SellerHomeTab({
    super.key,
    required this.controller,
    required this.store,
    required this.onOpenOrder,
    required this.onAction,
    required this.onSeeOrders,
    required this.onSeeEarnings,
  });

  final SellerController controller;
  final SellerStore store;
  final void Function(Map<String, dynamic> order) onOpenOrder;
  final OrderActionCallback onAction;
  final VoidCallback onSeeOrders;
  final VoidCallback onSeeEarnings;

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 11) return 'Selamat pagi';
    if (h < 15) return 'Selamat siang';
    if (h < 18) return 'Selamat sore';
    return 'Selamat malam';
  }

  Future<void> _refresh() async {
    await controller.loadRestaurants();
    if (controller.restaurantId != null) {
      await store.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, store]),
      builder: (context, _) {
        return RefreshIndicator(
          color: burgundy,
          onRefresh: _refresh,
          child: ListView(
            padding: EdgeInsets.zero,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              RootHeader(
                title: controller.restaurantName,
                subtitle: _greeting,
                trailing: controller.restaurant == null
                    ? null
                    : Row(mainAxisSize: MainAxisSize.min, children: [NotificationIconButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NotificationsScreen(onOrderNotification: onSeeOrders, onPayoutNotification: onSeeEarnings)))), _OpenToggle(store: store)]),
              ),
              const SizedBox(height: 18),
              if (controller.restaurants.length > 1) ...[
                _RestaurantPicker(controller: controller),
                const SizedBox(height: 16),
              ],
              if (controller.loading)
                const _HomeSkeleton()
              else if (controller.error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: EmptyPanel(
                    icon: Icons.cloud_off_rounded,
                    title: 'Data belum bisa dimuat',
                    body: controller.error!,
                    actionLabel: 'Coba lagi',
                    onAction: _refresh,
                  ),
                )
              else if (controller.restaurant == null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _InactiveRestaurantPanel(
                    restaurants: controller.restaurants,
                  ),
                )
              else
                ..._content(context),
              const SizedBox(height: 28),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _content(BuildContext context) {
    final fresh = controller.ordersIn(OrderGroup.fresh);
    final processing = controller.ordersIn(OrderGroup.processing).length;
    final ready = controller.ordersIn(OrderGroup.ready).length;

    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: StatTile(
                    label: 'Pesanan baru',
                    value: fresh.length,
                    icon: Icons.notifications_active_outlined,
                    emphasis: fresh.isNotEmpty,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: StatTile(
                    label: 'Sedang diproses',
                    value: processing,
                    icon: Icons.soup_kitchen_outlined,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: StatTile(
                    label: 'Siap diambil atau diantar',
                    value: ready,
                    icon: Icons.shopping_bag_outlined,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: StatTile(
                    label: 'Nilai pesanan',
                    value: controller.orderValue,
                    icon: Icons.payments_outlined,
                    money: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 26),
      SectionTitle(
        title: 'Perlu tindakan',
        action: fresh.length > 3 ? 'Lihat semua' : null,
        onAction: onSeeOrders,
      ),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: fresh.isEmpty
            ? const _QuietRow(
                icon: Icons.check_circle_outline_rounded,
                text: 'Tidak ada pesanan yang menunggu. Pesanan baru akan muncul di sini.',
              )
            : Column(
                children: [
                  for (var i = 0; i < fresh.length && i < 3; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Reveal(
                        delay: Duration(milliseconds: 70 * i),
                        child: SellerOrderCard(
                          order: fresh[i],
                          compact: true,
                          busy: controller.changingStatus,
                          onAction: onAction,
                          onOpen: () => onOpenOrder(fresh[i]),
                        ),
                      ),
                    ),
                ],
              ),
      ),
      const SizedBox(height: 14),
      SectionTitle(
        title: 'Penjualan 7 hari terakhir',
        action: 'Detail',
        onAction: onSeeEarnings,
      ),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: SellerCard(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
          child: SalesBars(
            values: store.weekValues,
            labels: store.weekLabels,
          ),
        ),
      ),
      const SizedBox(height: 26),
      const SectionTitle(title: 'Menu terlaris'),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: SellerCard(
          child: _BestSellers(items: store.bestSellers),
        ),
      ),
    ];
  }
}

class _OpenToggle extends StatelessWidget {
  const _OpenToggle({required this.store});

  final SellerStore store;

  Future<void> _toggle(BuildContext context) async {
    if (store.savingSettings) return;
    HapticFeedback.mediumImpact();
    final error = await store.setOpen(!store.storeOpen);
    if (error != null && context.mounted) {
      showAppNotice(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = store.storeOpen;
    final busy = store.savingSettings;
    return Semantics(
      button: true,
      toggled: open,
      label: open ? 'Toko buka. Ketuk untuk menutup' : 'Toko tutup. Ketuk untuk membuka',
      child: GestureDetector(
        onTap: busy ? null : () => _toggle(context),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: busy ? 0.65 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.fromLTRB(12, 9, 14, 9),
            decoration: BoxDecoration(
              color: open ? Colors.white : Colors.black.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: open ? authCustomerGreen : Colors.white60,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Text(
                    open ? 'Buka' : 'Tutup',
                    key: ValueKey(open),
                    style: TextStyle(
                      color: open ? authRed : Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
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

class _InactiveRestaurantPanel extends StatelessWidget {
  const _InactiveRestaurantPanel({required this.restaurants});

  final List<Map<String, dynamic>> restaurants;

  @override
  Widget build(BuildContext context) {
    if (restaurants.isEmpty) {
      return const EmptyPanel(
        icon: Icons.storefront_outlined,
        title: 'Belum ada warung',
        body: 'Akun ini belum memiliki warung terdaftar.',
      );
    }
    final first = restaurants.first;
    final status = first['status']?.toString() ?? 'pending';
    final name = first['name']?.toString() ?? 'Warung';
    final reason = first['rejection_reason']?.toString();
    final (title, body) = switch (status) {
      'pending' => (
        '$name menunggu verifikasi',
        'Admin sedang meninjau pengajuan warungmu. Pesanan dan menu akan aktif setelah disetujui.',
      ),
      'rejected' => (
        'Pengajuan $name ditolak',
        (reason != null && reason.isNotEmpty)
            ? 'Alasan: $reason'
            : 'Pengajuan warung belum memenuhi syarat.',
      ),
      'suspended' => (
        '$name sedang dinonaktifkan',
        'Hubungi admin untuk mengaktifkan kembali warungmu.',
      ),
      _ => ('Belum ada warung aktif', 'Belum ada restoran aktif yang dapat dikelola.'),
    };

    return EmptyPanel(
      icon: Icons.storefront_outlined,
      title: title,
      body: body,
    );
  }
}

class _RestaurantPicker extends StatelessWidget {
  const _RestaurantPicker({required this.controller});

  final SellerController controller;

  @override
  Widget build(BuildContext context) {
    final list = controller.restaurants;
    final selected = list.indexWhere((r) => toInt(r['id']) == controller.restaurantId);
    return ChipRow(
      labels: [for (final r in list) r['name']?.toString() ?? 'Restoran'],
      selected: selected < 0 ? 0 : selected,
      onSelected: (i) => controller.selectRestaurant(toInt(list[i]['id'])),
    );
  }
}

class _QuietRow extends StatelessWidget {
  const _QuietRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dustyPink.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(icon, color: burgundy, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: ink, fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _BestSellers extends StatelessWidget {
  const _BestSellers({required this.items});

  final List<SellerMenuItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const _QuietRow(
        icon: Icons.restaurant_menu_outlined,
        text: 'Belum ada data menu terlaris. Tambahkan menu dan selesaikan pesanan.',
      );
    }

    final top = items.first.sold;
    return Column(
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == items.length - 1 ? 0 : 14),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox.square(
                    dimension: 46,
                    child: AppImage(
                      url: items[i].imageUrl,
                      fallback: DishThumb(
                        category: items[i].category,
                        seed: items[i].id,
                        size: 46,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              items[i].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: ink,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            '${items[i].sold} terjual',
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      TweenAnimationBuilder<double>(
                        tween: Tween(
                          begin: 0,
                          end: top <= 0 ? 0 : items[i].sold / top,
                        ),
                        duration: Duration(milliseconds: 600 + i * 120),
                        curve: Curves.easeOutCubic,
                        builder: (context, v, _) => ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: v,
                            minHeight: 6,
                            color: i == 0 ? authRed : authSalmon,
                            backgroundColor: dustyPink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    return const SkeletonPulse(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: SkeletonBox(height: 118, radius: 20)),
                SizedBox(width: 12),
                Expanded(child: SkeletonBox(height: 118, radius: 20)),
              ],
            ),
            SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: SkeletonBox(height: 118, radius: 20)),
                SizedBox(width: 12),
                Expanded(child: SkeletonBox(height: 118, radius: 20)),
              ],
            ),
            SizedBox(height: 26),
            SkeletonBox(height: 130, radius: 20),
            SizedBox(height: 12),
            SkeletonBox(height: 190, radius: 20),
          ],
        ),
      ),
    );
  }
}
