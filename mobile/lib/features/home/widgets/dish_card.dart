import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_image.dart';
import '../models/catalog_models.dart';

/// Kartu menu untuk grid 2 kolom. Tinggi kartu tetap supaya baris sejajar;
/// gunakan [DishCard.heightFor] sebagai `mainAxisExtent` grid.
class DishCard extends StatelessWidget {
  const DishCard({
    super.key,
    required this.dish,
    required this.favorite,
    required this.onFavorite,
    required this.onAdd,
    this.onTap,
  });

  static const double _imageRatio = 1.25;

  /// Tinggi total kartu untuk lebar [width].
  static double heightFor(double width) => width / _imageRatio + 126;

  static const _border = Color(0xFFF2E6E2);

  final Dish dish;
  final bool favorite;
  final VoidCallback onFavorite;
  final VoidCallback? onTap;

  /// Mengembalikan true bila berhasil masuk keranjang.
  final Future<bool> Function() onAdd;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    final closed = !dish.stallOpen;

    return DecoratedBox(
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: _imageRatio,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AppImage(url: dish.imageUrl),
                      if (closed)
                        const ColoredBox(color: Color(0x4D000000)),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: _HeartButton(
                          active: favorite,
                          onTap: onFavorite,
                        ),
                      ),
                      if (closed)
                        const Positioned(
                          left: 8,
                          bottom: 8,
                          child: _ImageChip(
                            icon: Icons.lock_clock_rounded,
                            label: 'Warung tutup',
                          ),
                        )
                      else if (dish.prepMinutes != null)
                        Positioned(
                          left: 8,
                          bottom: 8,
                          child: _ImageChip(
                            icon: Icons.schedule_rounded,
                            label: '${dish.prepMinutes} mnt',
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 10, 6, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 34,
                          child: Text(
                            dish.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: ink,
                              fontSize: 13.5,
                              height: 1.25,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const Icon(
                              Icons.storefront_rounded,
                              size: 12,
                              color: muted,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                dish.stallName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                formatRupiah(dish.price),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: authRed,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            _AddButton(onAdd: onAdd),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ImageChip extends StatelessWidget {
  const _ImageChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeartButton extends StatelessWidget {
  const _HeartButton({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: active ? 'Hapus dari favorit' : 'Tambah ke favorit',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.94),
            shape: BoxShape.circle,
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutBack,
            transitionBuilder: (child, animation) =>
                ScaleTransition(scale: animation, child: child),
            child: Icon(
              active ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              key: ValueKey(active),
              size: 18,
              color: active ? authRed : muted,
            ),
          ),
        ),
      ),
    );
  }
}

enum _AddState { idle, loading, done }

class _AddButton extends StatefulWidget {
  const _AddButton({required this.onAdd});

  final Future<bool> Function() onAdd;

  @override
  State<_AddButton> createState() => _AddButtonState();
}

class _AddButtonState extends State<_AddButton> {
  _AddState _state = _AddState.idle;

  Future<void> _tap() async {
    if (_state != _AddState.idle) return;
    setState(() => _state = _AddState.loading);

    final ok = await widget.onAdd();
    if (!mounted) return;
    setState(() => _state = ok ? _AddState.done : _AddState.idle);

    if (ok) {
      await Future<void>.delayed(const Duration(milliseconds: 1400));
      if (mounted) setState(() => _state = _AddState.idle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = _state == _AddState.done;

    // Area sentuh 40x40, visual lingkaran 32.
    return Semantics(
      button: true,
      label: 'Tambah ke keranjang',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: done ? authCustomerGreen : burgundy,
                shape: BoxShape.circle,
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: switch (_state) {
                  _AddState.loading => const SizedBox(
                    key: ValueKey('loading'),
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                  _AddState.done => const Icon(
                    Icons.check_rounded,
                    key: ValueKey('done'),
                    size: 18,
                    color: Colors.white,
                  ),
                  _AddState.idle => const Icon(
                    Icons.add_rounded,
                    key: ValueKey('idle'),
                    size: 20,
                    color: Colors.white,
                  ),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}