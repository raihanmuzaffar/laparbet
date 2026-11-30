import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/app_route.dart';
import '../features/checkout/screens/address_list_screen.dart';
import '../features/favorites/screens/favorites_screen.dart';
import '../features/home/screens/home_screen.dart';
import '../features/home/widgets/home_nav_bar.dart';
import '../features/menu/screens/dish_detail_screen.dart';
import '../features/orders/screens/order_history_screen.dart';
import '../features/profile/screens/profile_screen.dart';
import '../features/restaurants/screens/restaurant_detail_screen.dart';
import '../features/restaurants/screens/restaurant_list_screen.dart';
import '../features/search/screens/search_screen.dart';
import '../services/cart_badge_store.dart';
import '../features/cart/screens/cart_screen.dart';
import '../features/home/models/catalog_models.dart';
import '../features/chat/chat_conversations_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.user,
    required this.onLogout,
    this.onUserUpdated,
  });

  final Map<String, dynamic> user;
  final VoidCallback onLogout;
  final ValueChanged<Map<String, dynamic>>? onUserUpdated;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late Map<String, dynamic> _user = widget.user;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    CartBadgeStore.instance.refresh();
  }

  void _go(int index) {
    if (index == _index) return;
    setState(() => _index = index);
  }

  void _openCart() {
    Navigator.of(context).push(customerRoute(const CartScreen()));
  }

  void _openRestaurant(Stall stall) {
    Navigator.of(context)
        .push(customerRoute(RestaurantDetailScreen(stall: stall)));
  }

  void _openDish(Dish dish, Stall stall) {
    Navigator.of(context)
        .push(customerRoute(DishDetailScreen(dish: dish, stall: stall)));
  }

  void _openAddresses() {
    Navigator.of(context).push(customerRoute(const AddressListScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: IndexedStack(
        index: _index,
        children: [
          HomeScreen(
            user: _user,
            onOpenCart: _openCart,
            onOpenOrders: () => _go(3),
            onOpenAddresses: _openAddresses,
            onOpenSearch: () => _go(1),
            onOpenFavorites: () => _go(2),
            onOpenRestaurantList: () =>
                Navigator.of(context)
                    .push(customerRoute(const RestaurantListScreen())),
            onOpenRestaurant: _openRestaurant,
            onOpenDish: _openDish,
            onOpenChats: () =>
                Navigator.of(context)
                    .push(customerRoute(const ChatConversationsScreen())),
          ),
          const SearchScreen(),
          FavoritesScreen(onBrowse: () => _go(1)),
          const OrderHistoryScreen(),
          ProfileScreen(
            user: _user,
            onLogout: widget.onLogout,
            onUserUpdated: (user) {
              setState(() => _user = user);
              widget.onUserUpdated?.call(user);
            },
            onOrders: () => _go(3),
            onFavorites: () => _go(2),
          ),
        ],
      ),
      bottomNavigationBar: HomeNavBar(selectedIndex: _index, onSelected: _go),
    );
  }
}
