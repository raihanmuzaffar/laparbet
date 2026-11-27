import 'package:flutter/material.dart';

class SoftCircle extends StatelessWidget {
  const SoftCircle({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.65),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
