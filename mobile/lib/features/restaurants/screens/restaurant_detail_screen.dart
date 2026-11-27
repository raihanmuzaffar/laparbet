import 'dart:async';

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
import '../../cart/screens/cart_screen.dart';
import '../../favorites/favorites_store.dart';
import '../../home/models/catalog_models.dart';
import '../../menu/screens/dish_detail_screen.dart';

class RestaurantDetailScreen extends StatefulWidget {
  const RestaurantDetailScreen({super.key, required this.stall});

  final Stall stall;

  @override
  State<RestaurantDetailScreen> createState() => _RestaurantDetailScreenState();
}

class _RestaurantDetailScreenState extends State<RestaurantDetailScreen> {
  late Stall _stall = widget.stall;
  final TextEditingController _search = TextEditingController();
  final Set<int> _adding = {};
  Timer? _debounce;

  List<MenuCategory> _categories = const [];
  List<Dish> _dishes = const [];
  int? _categoryId;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await FavoritesStore.instance.ensureLoaded();
    try {
      final detail = await ApiClient.instance.restaurant(_stall.id);
      final categories = await ApiClient.instance.menuCategories();
      if (!mounted) return;
      setState(() {
        _stall = Stall.fromJson(detail);
        _categories = categories.map(MenuCategory.fromJson).toList();
      });
    } catch (_) {
      // Data awal dari daftar tetap dipakai bila detail gagal dimuat.
    }
    await _loadMenus();
  }

  Future<void> _loadMenus() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ApiClient.instance.menuItems(
        _stall.id,
        q: _search.text,
        categoryId: _categoryId,
        perPage: 40,
      );
      if (!mounted) return;
      setState(() {
        _dishes = rows.map((row) => Dish.fromJson(row, _stall)).toList();
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Tidak dapat memuat menu warung.';
        _loading = false;
      });
    }
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 320), _loadMenus);
    setState(() {});
  }

  Future<void> _toggleFavorite() async {
    await FavoritesStore.instance.toggleRestaurant(_stall);
    if (mounted) setState(() {});
  }

  Future<void> _add(Dish dish) async {
    if (!_stall.isOpen) {
      showAppNotice(context, 'Warung sedang tutup.');
      return;
    }
    setState(() => _adding.add(dish.id));
    try {
      await ApiClient.instance.addToCart(dish.id);
      await CartBadgeStore.instance.refresh();
      if (mounted) showAppNotice(context, '${dish.name} masuk ke keranjang.');
    } on ApiException catch (error) {
      if (mounted) showAppNotice(context, error.message);
    } finally {
      if (mounted) setState(() => _adding.remove(dish.id));
    }
  }

  void _openDish(Dish dish) {
    Navigator.of(context).push(
      customerRoute(
        DishDetailScreen(dish: dish, stall: _stall),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _cover()),
          SliverToBoxAdapter(child: _profile()),
          SliverToBoxAdapter(child: _menuTools()),
          if (_loading)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
              sliver: SliverToBoxAdapter(child: _skeleton()),
            )
          else if (_error != null)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
              sliver: SliverToBoxAdapter(
                child: EmptyPanel(
                  icon: Icons.wifi_off_rounded,
                  title: 'Menu gagal dimuat',
                  body: _error!,
                  actionLabel: 'Coba lagi',
                  onAction: _loadMenus,
                ),
              ),
            )
          else if (_dishes.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
              sliver: SliverToBoxAdapter(
                child: EmptyPanel(
                  icon: Icons.ramen_dining_rounded,
                  title: 'Menu tidak ditemukan',
                  body: _search.text.trim().isEmpty
                      ? 'Warung ini belum punya menu yang bisa dipesan.'
                      : 'Tidak ada menu yang cocok dengan "${_search.text.trim()}".',
                  actionLabel: _search.text.trim().isEmpty ? null : 'Hapus kata kunci',
                  onAction: _search.text.trim().isEmpty
                      ? null
                      : () {
                          _search.clear();
                          _loadMenus();
                        },
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
              sliver: SliverList.separated(
                itemCount: _dishes.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final dish = _dishes[index];
                  return _MenuRow(
                    dish: dish,
                    loading: _adding.contains(dish.id),
                    onTap: () => _openDish(dish),
                    onAdd: _stall.isOpen ? () => _add(dish) : null,
                  );
                },
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          customerRoute(const CartScreen()),
        ),
        backgroundColor: burgundy,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.shopping_basket_outlined),
        label: const Text(
          'Keranjang',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  Widget _cover() {
    final top = MediaQuery.of(context).padding.top;
    return SizedBox(
      height: 218,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AppImage(
            url: _stall.coverUrl ?? _stall.logoUrl,
            fallback: const ColoredBox(color: dustyPink),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x66000000), Color(0x00000000), Color(0xCC2B0A0D)],
                stops: [0, 0.42, 1],
              ),
            ),
          ),
          Positioned(
            top: top + 8,
            left: 12,
            child: _RoundIcon(
              icon: Icons.arrow_back_ios_new_rounded,
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ),
          Positioned(
            top: top + 8,
            right: 12,
            child: _RoundIcon(
              icon: FavoritesStore.instance.isRestaurantFavorite(_stall.id)
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: FavoritesStore.instance.isRestaurantFavorite(_stall.id)
                  ? authRed
                  : Colors.white,
              onTap: _toggleFavorite,
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 16,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    _stall.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 27,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                StatusPill(
                  label: _stall.isOpen ? 'Buka' : 'Tutup',
                  color: _stall.isOpen ? authCustomerGreen : muted,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _profile() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFF2E6E2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_stall.description != null &&
                _stall.description!.trim().isNotEmpty)
              Text(
                _stall.description!,
                style: const TextStyle(
                  color: ink,
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
            if (_stall.description != null &&
                _stall.description!.trim().isNotEmpty)
              const SizedBox(height: 10),
            _InfoLine(
              icon: Icons.place_outlined,
              text: [
                _stall.address,
                _stall.city,
              ].whereType<String>().where((v) => v.trim().isNotEmpty).join(', '),
            ),
            const SizedBox(height: 6),
            _InfoLine(
              icon: Icons.restaurant_menu_rounded,
              text: '${_stall.menuCount} menu tersedia',
            ),
            if (_stall.phone != null && _stall.phone!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              _InfoLine(icon: Icons.call_outlined, text: _stall.phone!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _menuTools() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(right: 20),
            child: SectionTitle(title: 'Menu Warung', padding: EdgeInsets.zero),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Cari menu di warung ini',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        onPressed: () {
                          _search.clear();
                          _loadMenus();
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 20),
              children: [
                _CategoryChip(
                  label: 'Semua',
                  selected: _categoryId == null,
                  onTap: () {
                    setState(() => _categoryId = null);
                    _loadMenus();
                  },
                ),
                for (final category in _categories) ...[
                  const SizedBox(width: 8),
                  _CategoryChip(
                    label: category.name,
                    selected: _categoryId == category.id,
                    onTap: () {
                      setState(() => _categoryId = category.id);
                      _loadMenus();
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _skeleton() {
    return SkeletonPulse(
      child: Column(
        children: [
          for (var i = 0; i < 4; i++) ...[
            const SkeletonBox(height: 92, radius: 18),
            if (i != 3) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: muted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: muted, fontSize: 11.5, height: 1.35),
          ),
        ),
      ],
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

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.dish,
    required this.loading,
    required this.onTap,
    required this.onAdd,
  });

  final Dish dish;
  final bool loading;
  final VoidCallback onTap;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFF2E6E2)),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: AppImage(url: dish.imageUrl),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dish.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (dish.description != null &&
                        dish.description!.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        dish.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: muted,
                          fontSize: 10.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                    const SizedBox(height: 5),
                    Text(
                      formatRupiah(dish.price),
                      style: const TextStyle(
                        color: authRed,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: loading ? null : onAdd,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: onAdd == null ? muted : burgundy,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: loading
                      ? const Padding(
                          padding: EdgeInsets.all(9),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 21,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({
    required this.icon,
    required this.onTap,
    this.color = Colors.white,
  });

  final IconData icon;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.32),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 20),
      ),
    );
  }
}
