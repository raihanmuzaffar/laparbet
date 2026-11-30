import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/reveal.dart';
import '../../../services/api_client.dart';
import '../seller_controller.dart';
import '../seller_store.dart';
import '../widgets/seller_widgets.dart';
import 'seller_hours_screen.dart';
import 'seller_profile_screen.dart';
import 'seller_reviews_screen.dart';
import 'seller_courier_screen.dart';

class SellerStoreTab extends StatelessWidget {
  const SellerStoreTab({
    super.key,
    required this.controller,
    required this.store,
    required this.onLogout,
  });

  final SellerController controller;
  final SellerStore store;
  final VoidCallback onLogout;

  Future<void> _refresh() async {
    await controller.loadRestaurants();
    if (controller.restaurantId != null) {
      await store.load();
    }
  }

  Future<void> _runSetting(
    BuildContext context,
    Future<String?> Function() action,
  ) async {
    final error = await action();
    if (error != null && context.mounted) {
      showAppNotice(context, error);
    }
  }

  void _showHelpSheet(BuildContext context, Map<String, dynamic>? restaurant) {
    final status = restaurant?['status']?.toString() ?? '-';
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          20 + MediaQuery.of(sheetContext).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE3D3D0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Informasi & bantuan penjual',
              style: TextStyle(
                color: ink,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            SellerCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Status warung: $status',
                    style: const TextStyle(
                      color: ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '• Pastikan status warung "Buka" agar pelanggan bisa checkout.\n'
                    '• Pesanan dengan pembayaran Midtrans hanya dapat diterima setelah status pembayaran terverifikasi.\n'
                    '• Menolak pesanan otomatis mengembalikan stok menu terbatas.\n'
                    '• Pencairan saldo minimal Rp 10.000 dari pesanan yang sudah selesai.',
                    style: TextStyle(color: muted, fontSize: 13, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text(
          'Keluar dari akun?',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        content: const Text(
          'Kamu perlu masuk lagi untuk menerima pesanan.',
          style: TextStyle(color: muted, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: coral),
            child: const Text(
              'Keluar',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    if (ok == true) onLogout();
  }

  String _hoursSummary() {
    final open = store.hours.where((h) => h.open).toList();
    if (open.isEmpty) return 'Semua hari tutup';
    final first = open.first;
    final same = open.every((h) => h.from == first.from && h.to == first.to);
    return same
        ? '${open.length} hari buka, ${OpeningHour.clock(first.from)} - ${OpeningHour.clock(first.to)}'
        : '${open.length} hari buka';
  }

  (String, Color) _statusBadge(String? status) => switch (status) {
    'active' => ('Terverifikasi', authCustomerGreen),
    'rejected' => ('Ditolak', coral),
    'suspended' => ('Dinonaktifkan', coral),
    _ => ('Menunggu persetujuan', const Color(0xFFB57616)),
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, store]),
      builder: (context, _) {
        final restaurant =
            controller.restaurant ?? controller.restaurants.firstOrNull;
        final active = restaurant?['status'] == 'active';
        final address = restaurant?['address']?.toString();
        final logoUrl = ApiClient.storageUrl(
          store.logoPath ?? restaurant?['logo_path']?.toString(),
        );
        final name =
            restaurant?['name']?.toString() ?? controller.restaurantName;
        final initial = name.isNotEmpty
            ? name.substring(0, 1).toUpperCase()
            : 'W';
        final badge = _statusBadge(restaurant?['status']?.toString());
        final controlsEnabled = active && !store.savingSettings;

        return RefreshIndicator(
          color: burgundy,
          onRefresh: _refresh,
          child: ListView(
            padding: EdgeInsets.zero,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const RootHeader(
                title: 'Toko',
                subtitle: 'Profil, jam buka, dan pengaturan pesanan',
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Card(
                  color: Colors.white,
                  child: ListTile(
                    leading: const Icon(
                      Icons.delivery_dining_outlined,
                      color: burgundy,
                    ),
                    title: const Text(
                      'Manajemen Kurir',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: const Text(
                      'Daftar, tambah, dan pantau pengajuan kurir',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: controller.restaurantId == null
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SellerCourierScreen(
                                restaurantId: controller.restaurantId!,
                                restaurantName: name,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Reveal(
                  child: SellerCard(
                    onTap: controller.restaurant == null
                        ? null
                        : () => Navigator.of(context).push(
                            customerRoute(
                              SellerProfileScreen(
                                controller: controller,
                                store: store,
                              ),
                            ),
                          ),
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: SizedBox.square(
                                dimension: 58,
                                child: AppImage(
                                  url: logoUrl,
                                  fallback: Container(
                                    alignment: Alignment.center,
                                    color: burgundy,
                                    child: Text(
                                      initial,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 26,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: ink,
                                      fontSize: 18,
                                      height: 1.2,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  if (address != null &&
                                      address.isNotEmpty &&
                                      address != 'null')
                                    Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Text(
                                        address,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: muted,
                                          fontSize: 12.5,
                                          height: 1.3,
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 7),
                                  if (restaurant != null)
                                    StatusPill(
                                      label: badge.$1,
                                      color: badge.$2,
                                    ),
                                ],
                              ),
                            ),
                            if (controller.restaurant != null)
                              const Icon(
                                Icons.edit_outlined,
                                color: muted,
                                size: 20,
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Divider(height: 1, color: sellerBorder),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            _Fact(
                              value: store.averageRating
                                  .toStringAsFixed(1)
                                  .replaceAll('.', ','),
                              label: 'Rating',
                              icon: Icons.star_rounded,
                            ),
                            _Fact(
                              value: '${store.reviewCount}',
                              label: 'Ulasan',
                              icon: Icons.chat_bubble_outline_rounded,
                            ),
                            _Fact(
                              value: '${store.menu.length}',
                              label: 'Menu',
                              icon: Icons.restaurant_menu_rounded,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (controller.restaurant != null) ...[
                const SizedBox(height: 22),
                const SectionTitle(title: 'Operasional'),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SettingGroup(
                    children: [
                      SettingRow(
                        icon: Icons.storefront_outlined,
                        title: 'Edit profil & alamat warung',
                        subtitle: 'Nama, kontak, alamat, logo, dan foto sampul',
                        onTap: () => Navigator.of(context).push(
                          customerRoute(
                            SellerProfileScreen(
                              controller: controller,
                              store: store,
                            ),
                          ),
                        ),
                      ),
                      SettingRow(
                        icon: Icons.power_settings_new_rounded,
                        title: 'Terima pesanan',
                        subtitle: store.storeOpen
                            ? 'Warung sedang buka'
                            : 'Warung ditutup sementara',
                        trailing: SellerSwitch(
                          value: store.storeOpen,
                          semanticLabel: 'Terima pesanan',
                          onChanged: controlsEnabled
                              ? (v) =>
                                    _runSetting(context, () => store.setOpen(v))
                              : null,
                        ),
                      ),
                      SettingRow(
                        icon: Icons.schedule_rounded,
                        title: 'Jam operasional',
                        subtitle: _hoursSummary(),
                        onTap: () => Navigator.of(
                          context,
                        ).push(customerRoute(SellerHoursScreen(store: store))),
                      ),
                      SettingRow(
                        icon: Icons.star_outline_rounded,
                        title: 'Ulasan pelanggan',
                        subtitle: '${store.unansweredReviews} belum dibalas',
                        last: true,
                        onTap: () => Navigator.of(context).push(
                          customerRoute(SellerReviewsScreen(store: store)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                const SectionTitle(title: 'Pengaturan pesanan'),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SettingGroup(
                    children: [
                      SettingRow(
                        icon: Icons.bolt_rounded,
                        title: 'Terima otomatis',
                        subtitle:
                            'Pesanan langsung dikonfirmasi tanpa menunggu kamu',
                        trailing: SellerSwitch(
                          value: store.autoAccept,
                          semanticLabel: 'Terima otomatis',
                          onChanged: controlsEnabled
                              ? (v) => _runSetting(
                                  context,
                                  () => store.setAutoAccept(v),
                                )
                              : null,
                        ),
                      ),
                      SettingRow(
                        icon: Icons.shopping_bag_outlined,
                        title: 'Layani ambil sendiri',
                        subtitle: 'Pelanggan bisa mengambil pesanan di warung',
                        trailing: SellerSwitch(
                          value: store.acceptPickup,
                          semanticLabel: 'Layani ambil sendiri',
                          onChanged: controlsEnabled
                              ? (v) => _runSetting(
                                  context,
                                  () => store.setAcceptPickup(v),
                                )
                              : null,
                        ),
                      ),
                      SettingRow(
                        icon: Icons.timer_outlined,
                        title: 'Waktu siap rata-rata',
                        subtitle: 'Ditampilkan ke pelanggan saat memesan',
                        last: true,
                        trailing: QtyStepper(
                          value: store.prepMinutes,
                          min: 5,
                          max: 180,
                          compact: true,
                          onChanged: (v) {
                            if (controlsEnabled) {
                              _runSetting(context, () => store.setPrep(v));
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 6, 22, 0),
                  child: Text(
                    'Waktu siap dalam menit, naik atau turun per 1 menit.',
                    style: TextStyle(
                      color: muted.withValues(alpha: 0.9),
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              const SectionTitle(title: 'Akun'),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SettingGroup(
                  children: [
                    SettingRow(
                      icon: Icons.help_outline_rounded,
                      title: 'Panduan penjual',
                      onTap: () => _showHelpSheet(context, restaurant),
                    ),
                    SettingRow(
                      icon: Icons.logout_rounded,
                      title: 'Keluar',
                      danger: true,
                      last: true,
                      onTap: () => _confirmLogout(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
            ],
          ),
        );
      },
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.value, required this.label, required this.icon});

  final String value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 17,
                color: icon == Icons.star_rounded
                    ? const Color(0xFFF0A24B)
                    : burgundy,
              ),
              const SizedBox(width: 5),
              Text(
                value,
                style: const TextStyle(
                  color: ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: muted, fontSize: 12)),
        ],
      ),
    );
  }
}
