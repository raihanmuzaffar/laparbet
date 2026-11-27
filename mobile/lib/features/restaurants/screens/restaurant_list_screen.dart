import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_route.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../services/api_client.dart';
import '../../favorites/favorites_store.dart';
import '../../home/models/catalog_models.dart';
import '../widgets/restaurant_card.dart';
import 'restaurant_detail_screen.dart';

class RestaurantListScreen extends StatefulWidget {
  const RestaurantListScreen({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  State<RestaurantListScreen> createState() => _RestaurantListScreenState();
}

class _RestaurantListScreenState extends State<RestaurantListScreen> {
  late final TextEditingController _search = TextEditingController(
    text: widget.initialQuery ?? '',
  );
  Timer? _debounce;

  List<Stall> _stalls = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await FavoritesStore.instance.ensureLoaded();
      final rows = await ApiClient.instance.restaurants(
        q: _search.text,
        perPage: 30,
      );
      if (!mounted) return;
      setState(() {
        _stalls = rows.map(Stall.fromJson).toList();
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
        _error = 'Tidak dapat memuat daftar warung.';
        _loading = false;
      });
    }
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _load);
    setState(() {});
  }

  Future<void> _toggleFavorite(Stall stall) async {
    await FavoritesStore.instance.toggleRestaurant(stall);
    if (mounted) setState(() {});
  }

  void _open(Stall stall) {
    Navigator.of(context).push(
      customerRoute(RestaurantDetailScreen(stall: stall)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: const CustomerAppBar(title: 'Daftar Warung'),
      body: RefreshIndicator(
        color: burgundy,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 30),
          children: [
            TextField(
              controller: _search,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Cari nama warung',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        onPressed: () {
                          _search.clear();
                          _onSearch('');
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            if (_loading && _stalls.isEmpty)
              _skeleton()
            else if (_error != null)
              EmptyPanel(
                icon: Icons.wifi_off_rounded,
                title: 'Gagal memuat warung',
                body: _error!,
                actionLabel: 'Coba lagi',
                onAction: _load,
              )
            else if (_stalls.isEmpty)
              EmptyPanel(
                icon: Icons.storefront_rounded,
                title: 'Warung tidak ditemukan',
                body: _search.text.trim().isEmpty
                    ? 'Belum ada warung aktif di sekitar kamu.'
                    : 'Tidak ada warung yang cocok dengan "${_search.text.trim()}".',
                actionLabel: _search.text.trim().isEmpty ? null : 'Hapus kata kunci',
                onAction: _search.text.trim().isEmpty
                    ? null
                    : () {
                        _search.clear();
                        _load();
                      },
              )
            else ...[
              Text(
                '${_stalls.length} warung ditemukan',
                style: const TextStyle(
                  color: muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < _stalls.length; i++) ...[
                RestaurantCard(
                  stall: _stalls[i],
                  favorite: FavoritesStore.instance.isRestaurantFavorite(
                    _stalls[i].id,
                  ),
                  onFavorite: () => _toggleFavorite(_stalls[i]),
                  onTap: () => _open(_stalls[i]),
                ),
                if (i != _stalls.length - 1) const SizedBox(height: 10),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _skeleton() {
    return SkeletonPulse(
      child: Column(
        children: [
          for (var i = 0; i < 4; i++) ...[
            const SkeletonBox(height: 108, radius: 20),
            if (i != 3) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}
