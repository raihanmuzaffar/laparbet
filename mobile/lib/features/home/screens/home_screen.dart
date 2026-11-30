import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/reveal.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../services/api_client.dart';
import '../../../services/cart_badge_store.dart';
import '../../favorites/favorites_store.dart';
import '../models/catalog_models.dart';
import '../widgets/dish_card.dart';
import '../widgets/home_header.dart';
import '../widgets/home_message.dart';
import '../widgets/stall_tile.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.user,
    required this.onOpenCart,
    required this.onOpenOrders,
    required this.onOpenAddresses,
    required this.onOpenSearch,
    required this.onOpenFavorites,
    required this.onOpenRestaurantList,
    required this.onOpenRestaurant,
    required this.onOpenDish,
    required this.onOpenChats,
  });

  final Map<String, dynamic> user;
  final VoidCallback onOpenCart;
  final VoidCallback onOpenOrders;
  final VoidCallback onOpenAddresses;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenFavorites;
  final VoidCallback onOpenRestaurantList;
  final ValueChanged<Stall> onOpenRestaurant;
  final void Function(Dish dish, Stall stall) onOpenDish;
  final VoidCallback onOpenChats;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _maxDishes = 10;
  static const _stallsToSample = 4;
  static const _hPadding = 20.0;
  static const _gridGap = 12.0;

  List<Stall> _stalls = const [];
  List<Dish> _dishes = const [];

  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    CartBadgeStore.instance.addListener(_onStoreChanged);
    FavoritesStore.instance.addListener(_onStoreChanged);
    _load();
  }

  @override
  void dispose() {
    CartBadgeStore.instance.removeListener(_onStoreChanged);
    FavoritesStore.instance.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      await FavoritesStore.instance.ensureLoaded();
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
      await CartBadgeStore.instance.refresh();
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

  Stall _stallFor(Dish dish) {
    for (final stall in _stalls) {
      if (stall.id == dish.stallId) return stall;
    }
    return Stall(
      id: dish.stallId,
      name: dish.stallName,
      isOpen: dish.stallOpen,
      menuCount: 0,
    );
  }

  Future<bool> _addToCart(Dish dish) async {
    try {
      await ApiClient.instance.addToCart(dish.id);
      await CartBadgeStore.instance.refresh();
      if (!mounted) return true;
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

  Future<void> _toggleFavorite(Dish dish) async {
    await FavoritesStore.instance.toggleDish(dish);
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.user['name']?.toString() ?? 'Pengguna';
    final failed = _error != null && _stalls.isEmpty;
    final media = MediaQuery.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: cream,
        body: RefreshIndicator(
          color: burgundy,
          edgeOffset: media.padding.top + 20,
          onRefresh: _load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: HomeHeader(
                  name: name,
                  cartCount: CartBadgeStore.instance.count,
                  onSearch: widget.onOpenSearch,
                  onCart: widget.onOpenCart,
                  onChat: widget.onOpenChats,
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Reveal(
                    delay: const Duration(milliseconds: 100),
                    child: HomeQuickActions(
                      onOrders: widget.onOpenOrders,
                      onFavorites: widget.onOpenFavorites,
                      onAddresses: widget.onOpenAddresses,
                      onRestaurants: widget.onOpenRestaurantList,
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
              if (failed)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: _hPadding),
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
                const SliverToBoxAdapter(child: SizedBox(height: 28)),
                ..._dishSection(),
              ],
              SliverToBoxAdapter(
                child: SizedBox(height: media.padding.bottom + 28),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, {String? action, VoidCallback? onAction}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _hPadding),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: ink,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
          ),
          if (action != null)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      action,
                      style: const TextStyle(
                        color: authRed,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: authRed,
                    ),
                  ],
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
          onAction: widget.onOpenRestaurantList,
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 12)),
      SliverToBoxAdapter(child: _stallStrip()),
    ];
  }

  Widget _stallStrip() {
    if (_loading && _stalls.isEmpty) {
      return SkeletonPulse(
        child: SizedBox(
          height: StallTile.height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: _hPadding),
            itemCount: 4,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) => const SkeletonBox(
              width: StallTile.width,
              height: StallTile.height,
              radius: 16,
            ),
          ),
        ),
      );
    }

    if (_stalls.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: _hPadding),
        child: HomeMessage(
          icon: Icons.storefront_rounded,
          title: 'Belum ada warung',
          body: 'Warung yang sudah buka akan muncul di sini.',
        ),
      );
    }

    return SizedBox(
      height: StallTile.height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: _hPadding),
        itemCount: _stalls.length,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final stall = _stalls[index];
          return Reveal(
            delay: Duration(milliseconds: 60 * index.clamp(0, 6).toInt()),
            offset: 0,
            child: StallTile(
              stall: stall,
              onTap: () => widget.onOpenRestaurant(stall),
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
      if (_loading && _dishes.isEmpty)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: _hPadding),
          sliver: SliverToBoxAdapter(child: _dishSkeleton()),
        )
      else if (_dishes.isEmpty)
        const SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: _hPadding),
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
          padding: const EdgeInsets.symmetric(horizontal: _hPadding),
          sliver: SliverLayoutBuilder(
            builder: (context, constraints) {
              final cardWidth = (constraints.crossAxisExtent - _gridGap) / 2;
              return SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: _gridGap,
                  crossAxisSpacing: _gridGap,
                  mainAxisExtent: DishCard.heightFor(cardWidth),
                ),
                itemCount: _dishes.length,
                itemBuilder: (context, index) {
                  final dish = _dishes[index];
                  return Reveal(
                    delay: Duration(
                      milliseconds: 60 * index.clamp(0, 3).toInt(),
                    ),
                    child: DishCard(
                      dish: dish,
                      favorite: FavoritesStore.instance.isDishFavorite(dish.id),
                      onFavorite: () => _toggleFavorite(dish),
                      onAdd: () => _addToCart(dish),
                      onTap: () => widget.onOpenDish(dish, _stallFor(dish)),
                    ),
                  );
                },
              );
            },
          ),
        ),
    ];
  }

  Widget _dishSkeleton() {
    Widget card() => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          AspectRatio(
            aspectRatio: 1.25,
            child: SkeletonBox(radius: 16),
          ),
          SizedBox(height: 10),
          SkeletonBox(width: 110, height: 13, radius: 6),
          SizedBox(height: 8),
          SkeletonBox(width: 70, height: 11, radius: 6),
        ],
      ),
    );

    Widget row() => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [card(), const SizedBox(width: _gridGap), card()],
    );

    return SkeletonPulse(
      child: Column(children: [row(), const SizedBox(height: 20), row()]),
    );
  }
}
