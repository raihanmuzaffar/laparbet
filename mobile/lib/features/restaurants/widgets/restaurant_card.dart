import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_image.dart';
import '../../home/models/catalog_models.dart';

class RestaurantCard extends StatelessWidget {
  const RestaurantCard({
    super.key,
    required this.stall,
    required this.onTap,
    required this.favorite,
    required this.onFavorite,
    this.showFavorite = true,
  });

  final Stall stall;
  final VoidCallback onTap;
  final bool favorite;
  final VoidCallback onFavorite;
  final bool showFavorite;

  @override
  Widget build(BuildContext context) {
    final initial = stall.name.trim().isEmpty
        ? '?'
        : stall.name.trim()[0].toUpperCase();

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFF2E6E2)),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  width: 86,
                  height: 86,
                  child: AppImage(
                    url: stall.coverUrl ?? stall.logoUrl,
                    fallback: ColoredBox(
                      color: dustyPink,
                      child: Center(
                        child: Text(
                          initial,
                          style: const TextStyle(
                            color: burgundy,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            stall.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: ink,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        if (showFavorite)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onFavorite,
                            child: SizedBox(
                              width: 34,
                              height: 34,
                              child: Icon(
                                favorite
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                size: 19,
                                color: favorite ? authRed : muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: stall.isOpen
                                ? authCustomerGreen
                                : muted,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          stall.isOpen ? 'Buka' : 'Tutup',
                          style: TextStyle(
                            color: stall.isOpen
                                ? authCustomerGreen
                                : muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (stall.city != null &&
                            stall.city!.trim().isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Container(
                            width: 3,
                            height: 3,
                            decoration: const BoxDecoration(
                              color: muted,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              stall.city!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: muted,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        const Icon(
                          Icons.restaurant_menu_rounded,
                          size: 13,
                          color: muted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${stall.menuCount} menu tersedia',
                          style: const TextStyle(
                            color: muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    if (stall.address != null &&
                        stall.address!.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        stall.address!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: muted, fontSize: 10.5),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
