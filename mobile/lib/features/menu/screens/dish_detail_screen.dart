import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../services/api_client.dart';
import '../../../services/cart_badge_store.dart';
import '../../cart/screens/cart_screen.dart';
import '../../favorites/favorites_store.dart';
import '../../home/models/catalog_models.dart';
import '../../restaurants/screens/restaurant_detail_screen.dart';

class DishDetailScreen extends StatefulWidget {
  const DishDetailScreen({super.key, required this.dish, required this.stall});

  final Dish dish;
  final Stall stall;

  @override
  State<DishDetailScreen> createState() => _DishDetailScreenState();
}

class _DishDetailScreenState extends State<DishDetailScreen> {
  final TextEditingController _notes = TextEditingController();
  int _quantity = 1;
  bool _saving = false;
  bool _loadingCustomizations = true;
  List<Map<String, dynamic>> _groups = const [];
  final Set<int> _selectedOptions = {};
  String? _customizationError;

  @override
  void initState() {
    super.initState();
    FavoritesStore.instance.ensureLoaded();
    _loadCustomizations();
  }

  Future<void> _loadCustomizations() async {
    try {
      final data = await ApiClient.instance.menuCustomizations(widget.dish.id);
      if (!mounted) return;
      setState(() {
        _groups = (data['groups'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loadingCustomizations = false;
      });
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _customizationError = error.message;
          _loadingCustomizations = false;
        });
      }
    }
  }

  int get _unitPrice =>
      widget.dish.price +
      _groups.fold<int>(0, (sum, group) {
        final options = (group['options'] as List? ?? const [])
            .whereType<Map>();
        return sum +
            options
                .where(
                  (option) =>
                      _selectedOptions.contains((option['id'] as num).toInt()),
                )
                .fold<int>(
                  0,
                  (price, option) =>
                      price + ((option['price'] as num?)?.toInt() ?? 0),
                );
      });

  bool get _selectionValid => _groups.every((group) {
    final groupId = (group['id'] as num).toInt();
    final selected = _selectedOptions
        .where(
          (id) => ((group['options'] as List? ?? const []).whereType<Map>().any(
            (option) => (option['id'] as num?)?.toInt() == id,
          )),
        )
        .length;
    final min =
        (group['min_selections'] as num?)?.toInt() ??
        (group['is_required'] == true ? 1 : 0);
    final max = (group['max_selections'] as num?)?.toInt() ?? 1;
    return selected >= min && selected <= max && groupId > 0;
  });

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _toggleFavorite() async {
    await FavoritesStore.instance.toggleDish(widget.dish);
    if (mounted) setState(() {});
  }

  Future<void> _add() async {
    if (!widget.stall.isOpen) {
      showAppNotice(context, 'Warung sedang tutup.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ApiClient.instance.addToCart(
        widget.dish.id,
        quantity: _quantity,
        notes: _notes.text,
        customizationOptionIds: _selectedOptions.toList()..sort(),
      );
      await CartBadgeStore.instance.refresh();
      if (!mounted) return;
      showAppNotice(
        context,
        '$_quantity ${widget.dish.name} masuk ke keranjang.',
      );
    } on ApiException catch (error) {
      if (mounted) showAppNotice(context, error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dish = widget.dish;
    final favorite = FavoritesStore.instance.isDishFavorite(dish.id);
    final total = _unitPrice * _quantity;

    return Scaffold(
      backgroundColor: cream,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 290,
            pinned: true,
            backgroundColor: cream,
            surfaceTintColor: Colors.transparent,
            foregroundColor: ink,
            leading: _CircleIcon(
              icon: Icons.arrow_back_ios_new_rounded,
              onTap: () => Navigator.of(context).maybePop(),
            ),
            actions: [
              _CircleIcon(
                icon: favorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: favorite ? authRed : ink,
                onTap: _toggleFavorite,
              ),
              const SizedBox(width: 8),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  AppImage(url: dish.imageUrl),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x44000000), Color(0x00000000)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          dish.name,
                          style: const TextStyle(
                            color: ink,
                            fontSize: 24,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        formatRupiah(dish.price),
                        style: const TextStyle(
                          color: authRed,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (dish.category != null)
                        StatusPill(label: dish.category!, color: burgundy),
                      if (dish.prepMinutes != null)
                        StatusPill(
                          label: '${dish.prepMinutes} menit',
                          color: const Color(0xFFB57616),
                        ),
                      StatusPill(
                        label: dish.stallOpen ? 'Warung buka' : 'Warung tutup',
                        color: dish.stallOpen ? authCustomerGreen : muted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (dish.description != null &&
                      dish.description!.trim().isNotEmpty) ...[
                    Text(
                      dish.description!,
                      style: const TextStyle(
                        color: ink,
                        fontSize: 13,
                        height: 1.6,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_loadingCustomizations)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_customizationError != null)
                    TextButton.icon(
                      onPressed: _loadCustomizations,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Muat ulang pilihan menu'),
                    )
                  else
                    for (final group in _groups) ...[
                      SectionTitle(
                        title:
                            '${group['name']}${group['is_required'] == true ? ' *' : ''}',
                        padding: EdgeInsets.zero,
                      ),
                      const SizedBox(height: 6),
                      for (final rawOption
                          in (group['options'] as List? ?? const []))
                        if (rawOption is Map)
                          Builder(
                            builder: (context) {
                              final option = Map<String, dynamic>.from(
                                rawOption,
                              );
                              final id = (option['id'] as num).toInt();
                              final available = option['is_available'] != false;
                              final selected = _selectedOptions.contains(id);
                              return CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                value: selected,
                                title: Text(
                                  '${option['name']}${(option['price'] as num? ?? 0) > 0 ? ' (+${formatRupiah((option['price'] as num).toInt())})' : ''}',
                                ),
                                subtitle: available
                                    ? null
                                    : const Text('Habis'),
                                onChanged: !available
                                    ? null
                                    : (value) => setState(() {
                                        final max =
                                            (group['max_selections'] as num?)
                                                ?.toInt() ??
                                            1;
                                        final groupIds =
                                            (group['options'] as List)
                                                .whereType<Map>()
                                                .map(
                                                  (item) => (item['id'] as num)
                                                      .toInt(),
                                                )
                                                .toSet();
                                        if (value == true) {
                                          _selectedOptions.removeWhere(
                                            (old) =>
                                                max == 1 &&
                                                groupIds.contains(old),
                                          );
                                          if (_selectedOptions
                                                  .where(groupIds.contains)
                                                  .length <
                                              max) {
                                            _selectedOptions.add(id);
                                          }
                                        } else {
                                          _selectedOptions.remove(id);
                                        }
                                      }),
                              );
                            },
                          ),
                      const SizedBox(height: 10),
                    ],
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.of(context).push(
                      customerRoute(
                        RestaurantDetailScreen(stall: widget.stall),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFF2E6E2)),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(
                              width: 42,
                              height: 42,
                              child: AppImage(url: widget.stall.logoUrl),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.stall.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: ink,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.stall.city ?? 'Lihat warung',
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: muted),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  const SectionTitle(title: 'Jumlah', padding: EdgeInsets.zero),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      QtyStepper(
                        value: _quantity,
                        onChanged: (value) => setState(() => _quantity = value),
                      ),
                      const Spacer(),
                      Text(
                        formatRupiah(total),
                        style: const TextStyle(
                          color: burgundy,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const SectionTitle(
                    title: 'Catatan',
                    padding: EdgeInsets.zero,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _notes,
                    maxLines: 3,
                    maxLength: 300,
                    decoration: const InputDecoration(
                      hintText: 'Contoh: tanpa sambal, nasi dipisah',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Color(0x1A590912),
                blurRadius: 18,
                offset: Offset(0, -4),
              ),
            ],
          ),
          child: Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () =>
                    Navigator.of(context)
                        .push(customerRoute(const CartScreen())),
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: dustyPink,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.shopping_basket_outlined,
                    color: burgundy,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  label: widget.stall.isOpen
                      ? 'Tambah ${formatRupiah(total)}'
                      : 'Warung sedang tutup',
                  loading: _saving,
                  onPressed:
                      widget.stall.isOpen &&
                          !_loadingCustomizations &&
                          _selectionValid
                      ? _add
                      : null,
                  icon: Icons.add_rounded,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleIcon extends StatelessWidget {
  const _CircleIcon({
    required this.icon,
    required this.onTap,
    this.color = ink,
  });

  final IconData icon;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 20),
        ),
      ),
    );
  }
}
