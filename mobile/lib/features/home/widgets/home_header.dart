import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key, required this.name, required this.onLogout});

  final String name;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(' ');
    final greetingName = parts.isEmpty || parts.first.isEmpty
        ? 'Pengguna'
        : parts.first;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Mau makan apa hari ini?',
                style: TextStyle(color: muted, fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(
                'Halo, $greetingName 👋',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: ink,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Keluar',
          onPressed: onLogout,
          style: IconButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: burgundy,
          ),
          icon: const Icon(Icons.logout_rounded),
        ),
      ],
    );
  }
}
