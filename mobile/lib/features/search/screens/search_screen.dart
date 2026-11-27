import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../services/api_client.dart';
import '../../../services/cart_badge_store.dart';
import '../../cart/screens/cart_screen.dart';
import '../../favorites/favorites_store.dart';
import '../../home/models/catalog_models.dart';
import '../../home/widgets/dish_card.dart';
import '../../menu/screens/dish_detail_screen.dart';
import '../../restaurants/screens/restaurant_detail_screen.dart';
import '../../restaurants/widgets/restaurant_card.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;

  List<Stall> _restaurants = const [];
  List<Dish> _dishes = const [];
  List<Stall> _menuStalls = const [];
  List<MenuCategory> _categories = const [];
  int? _categoryId;
  int _tab = 0;
  bool _loading = false;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    FavoritesStore.instance.ensureLoaded();
    _loadCategories();
    _runSearch();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final rows = await ApiClient.instance.menuCategories();
      if (mounted) {
        setState(() {
          _categories = rows.map(MenuCategory.fromJson).toList();
        });
      }
    } catch (_) {
      // Filter kategori bersifat tambahan.
    }
  }

  Future<void> _runSearch() async {
    final query = _search.text.trim();
    if (_tab == 1 && query.isEmpty && _categoryId == null) {
      setState(() {
        _loading = false;
        _ready = true;
        _dishes = const [];
        _error = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (_tab == 0) {
        final rows = await ApiClient.instance.restaurants(
          q: query,
          perPage: 30,
        );
        if (!mounted) return;
        setState(() {
          _restaurants = rows.map(Stall.fromJson).toList();
          _loading = false;
          _ready = true;
        });
      } else {
        final rows = await ApiClient.instance.restaurants(perPage: 12);
        final stalls = rows.map(Stall.fromJson).toList();
        _menuStalls = stalls;
        final lists = await Future.wait(
          stalls.take(8).map((stall) async {
            try {
              final menus = await ApiClient.instance.menuItems(
                stall.id,
                q: query,
                categoryId: _categoryId,
                perPage: 12,
              );
              return menus.map((row) => Dish.fromJson(row, stall)).toList();
            } catch (_) {
              return <Dish>[];
            }
          }),
        );
        if (!mounted) return;
        setState(() {
          _dishes = _interleave(lists);
          _loading = false;
          _ready = true;
        });
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
        _ready = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Tidak dapat mencari. Periksa koneksi API.';
        _loading = false;
        _ready = true;
      });
    }
  }

  List<Dish> _interleave(List<List<Dish>> lists) {
    final result = <Dish>[];
    var round = 0;
    while (result.length < 40) {
      var added = false;
      for (final list in lists) {
        if (round < list.length && result.length < 40) {
          result.add(list[round]);
          added = true;
        }
      }
      if (!added) break;
      round++;
    }
    return result;
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _runSearch);
    setState(() {});
  }

  void _switchTab(int tab) {
    if (_tab == tab) return;
    setState(() => _tab = tab);
    _runSearch();
  }

  Future<bool> _add(Dish dish) async {
    try {
      await ApiClient.instance.addToCart(dish.id);
      await CartBadgeStore.instance.refresh();
      if (mounted) showAppNotice(context, '${dish.name} masuk ke keranjang.');
      return true;
    } on ApiException catch (error) {
      if (mounted) showAppNotice(context, error.message);
      return false;
    }
  }

  Future<void> _toggleDishFavorite(Dish dish) async {
    await FavoritesStore.instance.toggleDish(dish);
    if (mounted) setState(() {});
  }

  Future<void> _toggleRestaurantFavorite(Stall stall) async {
    await FavoritesStore.instance.toggleRestaurant(stall);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: Column(
        children: [
          RootHeader(
            title: 'Cari',
            subtitle: 'Warung dan makanan di sekitar kamu',
            trailing: AnimatedBuilder(
              animation: CartBadgeStore.instance,
              builder: (context, _) => _CartButton(
                count: CartBadgeStore.instance.count,
                onTap: () => Navigator.of(context).push(
                  customerRoute(const CartScreen()),
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: burgundy,
              onRefresh: _runSearch,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                children: [
                  TextField(
                    controller: _search,
                    onChanged: _onChanged,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: _tab == 0
                          ? 'Cari warung'
                          : 'Cari makanan atau minuman',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Hapus pencarian',
                              onPressed: () {
                                _search.clear();
                                _onChanged('');
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _tabs(),
                  if (_tab == 1) ...[
                    const SizedBox(height: 12),
                    _categoryStrip(),
                  ],
                  const SizedBox(height: 16),
                  if (_loading)
                    _skeleton()
                  else if (_error != null)
                    EmptyPanel(
                      icon: Icons.wifi_off_rounded,
                      title: 'Pencarian gagal',
                      body: _error!,
                      actionLabel: 'Coba lagi',
                      onAction: _runSearch,
                    )
                  else if (_tab == 0)
                    _restaurantResults()
                  else
                    _dishResults(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabs() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF2E6E2)),
      ),
      child: Row(
        children: [
          _tabButton('Warung', 0),
          _tabButton('Menu', 1),
        ],
      ),
    );
  }

  Widget _tabButton(String label, int index) {
    final selected = _tab == index;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _switchTab(index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? burgundy : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : muted,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoryStrip() {
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _CategoryChip(
            label: 'Semua',
            selected: _categoryId == null,
            onTap: () {
              setState(() => _categoryId = null);
              _runSearch();
            },
          ),
          for (final category in _categories) ...[
            const SizedBox(width: 8),
            _CategoryChip(
              label: category.name,
              selected: _categoryId == category.id,
              onTap: () {
                setState(() => _categoryId = category.id);
                _runSearch();
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _restaurantResults() {
    if (!_ready) return const SizedBox.shrink();
    if (_restaurants.isEmpty) {
      return EmptyPanel(
        icon: Icons.storefront_rounded,
        title: 'Warung tidak ditemukan',
        body: _search.text.trim().isEmpty
            ? 'Belum ada warung aktif yang bisa ditampilkan.'
            : 'Tidak ada warung yang cocok dengan "${_search.text.trim()}".',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_restaurants.length} warung ditemukan',
          style: const TextStyle(
            color: muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < _restaurants.length; i++) ...[
          RestaurantCard(
            stall: _restaurants[i],
            favorite: FavoritesStore.instance.isRestaurantFavorite(
              _restaurants[i].id,
            ),
            onFavorite: () => _toggleRestaurantFavorite(_restaurants[i]),
            onTap: () => Navigator.of(context).push(
              customerRoute(RestaurantDetailScreen(stall: _restaurants[i])),
            ),
          ),
          if (i != _restaurants.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _dishResults() {
    if (!_ready) return const SizedBox.shrink();
    if (_search.text.trim().isEmpty && _categoryId == null) {
      return const EmptyPanel(
        icon: Icons.ramen_dining_rounded,
        title: 'Mulai cari makanan',
        body: 'Ketik nama makanan atau pilih kategori untuk melihat menu.',
      );
    }
    if (_dishes.isEmpty) {
      return EmptyPanel(
        icon: Icons.search_off_rounded,
        title: 'Menu tidak ditemukan',
        body: _search.text.trim().isEmpty
            ? 'Belum ada menu pada kategori ini.'
            : 'Tidak ada menu yang cocok dengan "${_search.text.trim()}".',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_dishes.length} menu ditemukan',
          style: const TextStyle(
            color: muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < _dishes.length; i++) ...[
          DishCard(
            dish: _dishes[i],
            favorite: FavoritesStore.instance.isDishFavorite(_dishes[i].id),
            onFavorite: () => _toggleDishFavorite(_dishes[i]),
            onAdd: () => _add(_dishes[i]),
            onTap: () {
              final stall = _menuStalls.firstWhere(
                (item) => item.id == _dishes[i].stallId,
                orElse: () => Stall(
                  id: _dishes[i].stallId,
                  name: _dishes[i].stallName,
                  isOpen: _dishes[i].stallOpen,
                  menuCount: 0,
                ),
              );
              Navigator.of(context).push(
                customerRoute(
                  DishDetailScreen(dish: _dishes[i], stall: stall),
                ),
              );
            },
          ),
          if (i != _dishes.length - 1) const SizedBox(height: 16),
        ],
      ],
    );
  }

  Widget _skeleton() {
    return SkeletonPulse(
      child: Column(
        children: [
          for (var i = 0; i < 3; i++) ...[
            const SkeletonBox(height: 108, radius: 20),
            if (i != 2) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? burgundy : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? burgundy : const Color(0xFFF0D9D9),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _CartButton extends StatelessWidget {
  const _CartButton({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 46,
        height: 46,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.shopping_basket_outlined,
                color: Colors.white,
                size: 22,
              ),
            ),
            if (count > 0)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    count > 99 ? '99+' : '$count',
                    style: const TextStyle(
                      color: authRed,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
