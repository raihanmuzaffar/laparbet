import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// Gambar jaringan dengan latar pengganti dan fade-in. Bila URL kosong atau
/// gagal dimuat, yang tampil adalah [fallback] (bukan ikon gambar rusak).
class AppImage extends StatelessWidget {
  const AppImage({super.key, required this.url, this.fallback});

  final String? url;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final base = fallback ?? const _DefaultFallback();
    final source = url;
    if (source == null) return base;

    return Stack(
      fit: StackFit.expand,
      children: [
        base,
        Image.network(
          source,
          fit: BoxFit.cover,
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            if (wasSynchronouslyLoaded) return child;
            return AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOut,
              child: child,
            );
          },
          errorBuilder: (context, error, stackTrace) => base,
        ),
      ],
    );
  }
}

class _DefaultFallback extends StatelessWidget {
  const _DefaultFallback();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: dustyPink,
      child: Center(
        child: Icon(Icons.restaurant_rounded, color: Color(0x668E101B), size: 34),
      ),
    );
  }
}
