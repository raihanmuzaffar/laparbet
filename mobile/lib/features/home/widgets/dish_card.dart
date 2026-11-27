import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_image.dart';
import '../models/catalog_models.dart';

class DishCard extends StatelessWidget {
  const DishCard({
    super.key,
    required this.dish,
    required this.favorite,
    required this.onFavorite,
    required this.onAdd,
  });

  final Dish dish;
  final bool favorite;
  final VoidCallback onFavorite;

  /// Mengembalikan true bila berhasil masuk keranjang.
  final Future<bool> Function() onAdd;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14590912),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(22),
            ),
            child: AspectRatio(
              aspectRatio: 16 / 10,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppImage(url: dish.imageUrl),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: _HeartButton(
                      active: favorite,
                      onTap: onFavorite,
                    ),
                  ),
                  if (dish.prepMinutes != null)
                    Positioned(
                      left: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.schedule_rounded,
                              size: 12,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${dish.prepMinutes} mnt',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        dish.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      formatRupiah(dish.price),
                      style: const TextStyle(
                        color: authRed,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.storefront_rounded, size: 14, color: muted),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        dish.stallName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (dish.category != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: dustyPink,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          dish.category!,
                          style: const TextStyle(
                            color: burgundy,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    const Spacer(),
                    _AddButton(onAdd: onAdd),
                  ],
                ),
              ],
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
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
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
              size: 20,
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
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (mounted) setState(() => _state = _AddState.idle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = _state == _AddState.done;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        width: 116,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: done ? authCustomerGreen : burgundy,
          borderRadius: BorderRadius.circular(999),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: switch (_state) {
            _AddState.loading => const SizedBox(
              key: ValueKey('loading'),
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
            _AddState.done => const Row(
              key: ValueKey('done'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_rounded, size: 16, color: Colors.white),
                SizedBox(width: 5),
                Text(
                  'Ditambah',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            _AddState.idle => const Row(
              key: ValueKey('idle'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add_rounded, size: 17, color: Colors.white),
                SizedBox(width: 4),
                Text(
                  'Tambah',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          },
        ),
      ),
    );
  }
}
