import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_image.dart';
import '../models/catalog_models.dart';

class StallTile extends StatelessWidget {
  const StallTile({super.key, required this.stall, required this.onTap});

  static const double width = 148;
  static const double height = 136;

  final Stall stall;
  final VoidCallback onTap;

  static const _border = Color(0xFFF2E6E2);

  @override
  Widget build(BuildContext context) {
    final initial = stall.name.trim().isEmpty
        ? '?'
        : stall.name.trim()[0].toUpperCase();
    final radius = BorderRadius.circular(16);

    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: radius,
          border: Border.all(color: _border),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Opacity(
                          opacity: stall.isOpen ? 1 : 0.55,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 46,
                              height: 46,
                              child: AppImage(
                                url: stall.logoUrl,
                                fallback: ColoredBox(
                                  color: dustyPink,
                                  child: Center(
                                    child: Text(
                                      initial,
                                      style: const TextStyle(
                                        color: burgundy,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const Spacer(),
                        _StatusPill(open: stall.isOpen),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: Text(
                        stall.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: ink,
                          fontSize: 13,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (stall.menuCount > 0)
                      Text(
                        '${stall.menuCount} menu',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: muted, fontSize: 11),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.open});

  final bool open;

  @override
  Widget build(BuildContext context) {
    final color = open ? authCustomerGreen : muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        open ? 'Buka' : 'Tutup',
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}