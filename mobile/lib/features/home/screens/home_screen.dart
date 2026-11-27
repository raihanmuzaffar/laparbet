import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/reveal.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../services/api_client.dart';
import '../models/catalog_models.dart';
import '../widgets/dish_card.dart';
import '../widgets/home_header.dart';
import '../widgets/home_message.dart';
import '../widgets/home_nav_bar.dart';
import '../widgets/profile_sheet.dart';
import '../widgets/stall_tile.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.user, required this.onLogout});

  final Map<String, dynamic> user;
  final VoidCallback onLogout;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _maxDishes = 10;
  static const _stallsToSample = 4;

  List<Stall> _stalls = const [];
  List<Dish> _dishes = const [];
  final Set<int> _favorites = {};

  bool _loading = true;
  String? _error;
  int _cartCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final rows = await ApiClient.instance.restaurants(perPage: 12);
      final stalls = rows.map(Stall.fromJson).toList();

      // Ambil menu dari beberapa warung yang buka dan punya menu.
      final sample = stalls.where((s) => s.menuCount > 0).toList()
        ..sort((a, b) => (b.isOpen ? 1 : 0) - (a.isOpen ? 1 : 0));
      final menus = await Future.wait(
        sample.take(_stallsToSample).map(_menusFor),
      );

      if (!mounted) return;
      setState(() {
        _stalls = stalls;
        _dishes = _interleave(menus);
        _loading = false;
      });
      _loadCartCount();
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Tidak dapat terhubung ke server. Periksa koneksi API.';
          _loading = false;
        });
      }
    }
  }

  Future<List<Dish>> _menusFor(Stall stall) async {
    try {
      final rows = await ApiClient.instance.menuItems(stall.id, perPage: 5);
      return rows.map((row) => Dish.fromJson(row, stall)).toList();
    } catch (_) {
      return const <Dish>[];
    }
  }

  /// Selang-seling antar warung supaya daftar tidak didominasi satu warung.
  List<Dish> _interleave(List<List<Dish>> lists) {
    final result = <Dish>[];
    var round = 0;
    while (result.length < _maxDishes) {
      var added = false;
      for (final list in lists) {
        if (round < list.length && result.length < _maxDishes) {
          result.add(list[round]);
          added = true;
        }
      }
      if (!added) break;
      round++;
    }
    return result;
  }

  Future<void> _loadCartCount() async {
    try {
      final count = await ApiClient.instance.cartItemCount();
      if (mounted) setState(() => _cartCount = count);
    } catch (_) {
      // Keranjang hanya untuk pelanggan; badge dibiarkan kosong bila gagal.
    }
  }

  Future<bool> _addToCart(Dish dish) async {
    try {
      await ApiClient.instance.addToCart(dish.id);
      if (!mounted) return true;
      setState(() => _cartCount += 1);
      showAppNotice(context, '${dish.name} masuk ke keranjang.');
      return true;
    } on ApiException catch (error) {
      if (mounted) showAppNotice(context, error.message);
      return false;
    } catch (_) {
      if (mounted) {
        showAppNotice(context, 'Tidak dapat terhubung ke server.');
      }
      return false;
    }
  }

  void _toggleFavorite(Dish dish) {
    setState(() {
      if (!_favorites.remove(dish.id)) _favorites.add(dish.id);
    });
  }

  void _soon(String what) => showAppNotice(context, '$what segera hadir.');

  void _onNavSelected(int index) {
    if (index == 0) return;
    if (index == HomeNavBar.labels.length - 1) {
      showProfileSheet(context, user: widget.user, onLogout: widget.onLogout);
      return;
    }
    _soon('Halaman ${HomeNavBar.labels[index]}');
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.user['name']?.toString() ?? 'Pengguna';
    final failed = _error != null && _stalls.isEmpty;

    return Scaffold(
      backgroundColor: cream,
      body: RefreshIndicator(
        color: burgundy,
        edgeOffset: MediaQuery.of(context).padding.top + 20,
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: HomeHeader(
                name: name,
                cartCount: _cartCount,
                onBell: () => _soon('Notifikasi'),
                onCart: () => _soon('Halaman keranjang'),
                onOrders: () => _soon('Halaman pesanan'),
                onPayments: () => _soon('Riwayat pembayaran'),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
            if (failed)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverToBoxAdapter(
                  child: HomeMessage(
                    icon: Icons.wifi_off_rounded,
                    title: 'Gagal memuat beranda',
                    body: _error!,
                    actionLabel: 'Coba lagi',
                    onAction: _load,
                  ),
                ),
              )
            else ...[
              ..._stallSection(),
              const SliverToBoxAdapter(child: SizedBox(height: 26)),
              ..._dishSection(),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 28)),
          ],
        ),
      ),
      bottomNavigationBar: HomeNavBar(
        selectedIndex: 0,
        onSelected: _onNavSelected,
      ),
    );
  }

  Widget _sectionTitle(String title, {String? action, VoidCallback? onAction}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: ink,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
          ),
          if (action != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  '$action ›',
                  style: const TextStyle(
                    color: authRed,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _stallSection() {
    return [
      SliverToBoxAdapter(
        child: _sectionTitle(
          'Warung Online',
          action: _stalls.isEmpty ? null : 'Lihat semua',
          onAction: () => _soon('Daftar semua warung'),
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 12)),
      SliverToBoxAdapter(child: _stallStrip()),
    ];
  }

  Widget _stallStrip() {
    if (_loading) {
      return SkeletonPulse(
        child: SizedBox(
          height: 132,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: 4,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) =>
                const SkeletonBox(width: 98, height: 132, radius: 18),
          ),
        ),
      );
    }

    if (_stalls.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 20),
        child: HomeMessage(
          icon: Icons.storefront_rounded,
          title: 'Belum ada warung',
          body: 'Warung yang sudah buka akan muncul di sini.',
        ),
      );
    }

    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: _stalls.length,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final stall = _stalls[index];
          return Reveal(
            delay: Duration(milliseconds: 60 * index.clamp(0, 6).toInt()),
            offset: 0,
            child: StallTile(
              stall: stall,
              onTap: () => _soon('Halaman ${stall.name}'),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _dishSection() {
    return [
      SliverToBoxAdapter(child: _sectionTitle('Menu Pilihan')),
      const SliverToBoxAdapter(child: SizedBox(height: 12)),
      if (_loading)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverToBoxAdapter(child: _dishSkeleton()),
        )
      else if (_dishes.isEmpty)
        const SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverToBoxAdapter(
            child: HomeMessage(
              icon: Icons.ramen_dining_rounded,
              title: 'Belum ada menu',
              body: 'Menu dari warung yang buka akan tampil di sini.',
            ),
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList.separated(
            itemCount: _dishes.length,
            separatorBuilder: (context, index) => const SizedBox(height: 18),
            itemBuilder: (context, index) {
              final dish = _dishes[index];
              return Reveal(
                delay: Duration(milliseconds: 80 * index.clamp(0, 3).toInt()),
                child: DishCard(
                  dish: dish,
                  favorite: _favorites.contains(dish.id),
                  onFavorite: () => _toggleFavorite(dish),
                  onAdd: () => _addToCart(dish),
                ),
              );
            },
          ),
        ),
    ];
  }

  Widget _dishSkeleton() {
    Widget card() => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AspectRatio(
          aspectRatio: 16 / 10,
          child: SkeletonBox(radius: 22),
        ),
        const SizedBox(height: 12),
        const SkeletonBox(width: 180, height: 16, radius: 6),
        const SizedBox(height: 8),
        const SkeletonBox(width: 110, height: 12, radius: 6),
      ],
    );

    return SkeletonPulse(
      child: Column(children: [card(), const SizedBox(height: 22), card()]),
    );
  }
}
