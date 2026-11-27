import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../widgets/home_header.dart';
import '../widgets/promo_banner.dart';
import '../widgets/restaurant_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.user, required this.onLogout});

  final Map<String, dynamic> user;
  final VoidCallback onLogout;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchController = TextEditingController();

  String _selectedCategory = 'Semua';
  int _selectedIndex = 0;

  static const _categories = [
    ('Semua', Icons.grid_view_rounded),
    ('Ayam', Icons.lunch_dining_rounded),
    ('Mie', Icons.ramen_dining_rounded),
    ('Minuman', Icons.local_cafe_rounded),
    ('Camilan', Icons.bakery_dining_rounded),
  ];

  static const _restaurants = [
    (
      name: 'Ayam Bakar Nusantara',
      category: 'Ayam • Indonesia',
      rating: '4.8',
      deliveryTime: '20–30 mnt',
      icon: Icons.dinner_dining_rounded,
      filter: 'Ayam',
    ),
    (
      name: 'Mie Aceh Bang Jali',
      category: 'Mie • Aceh',
      rating: '4.9',
      deliveryTime: '25–35 mnt',
      icon: Icons.ramen_dining_rounded,
      filter: 'Mie',
    ),
    (
      name: 'Kopi Sudut Kota',
      category: 'Kopi • Minuman',
      rating: '4.7',
      deliveryTime: '15–25 mnt',
      icon: Icons.local_cafe_rounded,
      filter: 'Minuman',
    ),
    (
      name: 'Roti Manis',
      category: 'Roti • Camilan',
      rating: '4.6',
      deliveryTime: '15–25 mnt',
      icon: Icons.bakery_dining_rounded,
      filter: 'Camilan',
    ),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onNavigationSelected(int index) {
    if (index == 0) {
      setState(() => _selectedIndex = index);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Halaman ini belum tersedia.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.user['name']?.toString() ?? 'Pengguna';
    final query = _searchController.text.trim().toLowerCase();

    final visibleRestaurants = _restaurants.where((restaurant) {
      final matchesCategory =
          _selectedCategory == 'Semua' ||
          restaurant.filter == _selectedCategory;

      final matchesSearch =
          query.isEmpty ||
          restaurant.name.toLowerCase().contains(query) ||
          restaurant.category.toLowerCase().contains(query);

      return matchesCategory && matchesSearch;
    }).toList();

    return Scaffold(
      backgroundColor: cream,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  HomeHeader(name: name, onLogout: widget.onLogout),
                  const SizedBox(height: 22),
                  TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Cari makanan atau restoran',
                      hintStyle: const TextStyle(color: muted, fontSize: 13),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: burgundy,
                      ),
                      suffixIcon: _searchController.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Hapus pencarian',
                              onPressed: () {
                                _searchController.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(vertical: 16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFFF0E4E1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFFF0E4E1)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(
                          color: burgundy,
                          width: 1.4,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  const PromoBanner(),
                  const SizedBox(height: 26),
                  const Text(
                    'Jelajahi kategori',
                    style: TextStyle(
                      color: ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 13),
                  SizedBox(
                    height: 42,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final category = _categories[index];
                        final selected = _selectedCategory == category.$1;

                        return ChoiceChip(
                          selected: selected,
                          showCheckmark: false,
                          onSelected: (_) {
                            setState(() {
                              _selectedCategory = category.$1;
                            });
                          },
                          avatar: Icon(
                            category.$2,
                            size: 17,
                            color: selected ? Colors.white : burgundy,
                          ),
                          label: Text(category.$1),
                          labelStyle: TextStyle(
                            color: selected ? Colors.white : ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          backgroundColor: Colors.white,
                          selectedColor: burgundy,
                          side: BorderSide(
                            color: selected
                                ? burgundy
                                : const Color(0xFFF0E4E1),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 26),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Restoran pilihan',
                          style: TextStyle(
                            color: ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${visibleRestaurants.length} tempat',
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  if (visibleRestaurants.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Column(
                        children: [
                          Icon(
                            Icons.search_off_rounded,
                            color: muted,
                            size: 34,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Restoran tidak ditemukan',
                            style: TextStyle(
                              color: ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Coba kata kunci atau kategori lain.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                        ],
                      ),
                    )
                  else
                    ...visibleRestaurants.map(
                      (restaurant) => Padding(
                        padding: const EdgeInsets.only(bottom: 11),
                        child: RestaurantCard(
                          name: restaurant.name,
                          category: restaurant.category,
                          rating: restaurant.rating,
                          deliveryTime: restaurant.deliveryTime,
                          icon: restaurant.icon,
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  const Center(
                    child: Text(
                      'Data restoran masih berupa contoh',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFF8E2E4),
        selectedIndex: _selectedIndex,
        onDestinationSelected: _onNavigationSelected,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'Pesanan',
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_border_rounded),
            selectedIcon: Icon(Icons.favorite_rounded),
            label: 'Favorit',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
