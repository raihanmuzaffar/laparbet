import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../services/api_client.dart';
import '../../../services/cart_badge_store.dart';
import '../../home/models/catalog_models.dart';
import '../../home/widgets/dish_card.dart';
import '../../menu/screens/dish_detail_screen.dart';
import '../../restaurants/screens/restaurant_detail_screen.dart';
import '../../restaurants/widgets/restaurant_card.dart';
import '../favorites_store.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key, this.onBrowse});

  final VoidCallback? onBrowse;

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  @override
  void initState() {
    super.initState();
    FavoritesStore.instance.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    });
    FavoritesStore.instance.addListener(_onChanged);
  }

  @override
  void dispose() {
    FavoritesStore.instance.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<bool> _addDish(Dish dish) async {
    try {
      await ApiClient.instance.addToCart(dish.id);
      await CartBadgeStore.instance.refresh();
      if (mounted) showAppNotice(context, '${dish.name} masuk ke keranjang.');
      return true;
    } catch (error) {
      if (mounted) showAppNotice(context, error.toString());
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = FavoritesStore.instance;
    final restaurants = store.restaurants;
    final dishes = store.dishes;
    final empty = restaurants.isEmpty && dishes.isEmpty;

    return Scaffold(
      backgroundColor: cream,
      body: Column(
        children: [
          const RootHeader(
            title: 'Favorit',
            subtitle: 'Warung dan menu yang kamu simpan',
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
              children: [
                if (empty)
                  EmptyPanel(
                    icon: Icons.favorite_border_rounded,
                    title: 'Belum ada favorit',
                    body: 'Tekan ikon hati pada warung atau menu untuk menyimpannya di sini.',
                    actionLabel: widget.onBrowse == null ? null : 'Cari warung',
                    onAction: widget.onBrowse,
                  )
                else ...[
                  if (restaurants.isNotEmpty) ...[
                    const SectionTitle(
                      title: 'Warung favorit',
                      padding: EdgeInsets.zero,
                    ),
                    const SizedBox(height: 10),
                    for (var i = 0; i < restaurants.length; i++) ...[
                      RestaurantCard(
                        stall: restaurants[i],
                        favorite: true,
                        onFavorite: () =>
                            store.toggleRestaurant(restaurants[i]),
                        onTap: () => Navigator.of(context).push(
                          customerRoute(
                            RestaurantDetailScreen(stall: restaurants[i]),
                          ),
                        ),
                      ),
                      if (i != restaurants.length - 1)
                        const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 20),
                  ],
                  if (dishes.isNotEmpty) ...[
                    const SectionTitle(
                      title: 'Menu favorit',
                      padding: EdgeInsets.zero,
                    ),
                    const SizedBox(height: 10),
                    for (var i = 0; i < dishes.length; i++) ...[
                      DishCard(
                        dish: dishes[i],
                        favorite: true,
                        onFavorite: () => store.toggleDish(dishes[i]),
                        onAdd: () => _addDish(dishes[i]),
                        onTap: () => Navigator.of(context).push(
                          customerRoute(
                            DishDetailScreen(
                              dish: dishes[i],
                              stall: Stall(
                                id: dishes[i].stallId,
                                name: dishes[i].stallName,
                                isOpen: dishes[i].stallOpen,
                                menuCount: 0,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (i != dishes.length - 1)
                        const SizedBox(height: 16),
                    ],
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
