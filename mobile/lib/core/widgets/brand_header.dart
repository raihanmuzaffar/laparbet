import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 94,
          height: 94,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFB51D2A), deepBurgundy],
            ),
            borderRadius: BorderRadius.circular(28),
            boxShadow: const [
              BoxShadow(
                color: Color(0x338E101B),
                blurRadius: 20,
                offset: Offset(0, 9),
              ),
            ],
          ),
          child: const Icon(Icons.room_service_rounded, color: cream, size: 49),
        ),
        const SizedBox(height: 15),
        RichText(
          text: const TextSpan(
            style: TextStyle(
              fontSize: 31,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.1,
            ),
            children: [
              TextSpan(
                text: 'LAPAR',
                style: TextStyle(color: burgundy),
              ),
              TextSpan(
                text: 'BET',
                style: TextStyle(color: coral),
              ),
            ],
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'PESAN MAKANAN DENGAN MUDAH',
          style: TextStyle(
            color: muted,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
      ],
    );
  }
}
