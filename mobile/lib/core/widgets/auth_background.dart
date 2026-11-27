import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/app_colors.dart';

/// Latar merah khas layar autentikasi: warna dasar solid dengan lapisan
/// gelombang gelap di atas dan bawah yang bergeser pelan.
class AuthBackground extends StatefulWidget {
  const AuthBackground({super.key, required this.child});

  final Widget child;

  @override
  State<AuthBackground> createState() => _AuthBackgroundState();
}

class _AuthBackgroundState extends State<AuthBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  )..repeat();

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: ColoredBox(
        color: authRed,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: AnimatedBuilder(
                animation: _drift,
                builder: (context, _) => CustomPaint(
                  painter: _WavePainter(still ? 0 : _drift.value),
                ),
              ),
            ),
            widget.child,
          ],
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  const _WavePainter(this.t);

  final double t;

  Path _band(Size size, {required bool top, required double edge,
      required double amp, required double freq, required double phase,
      double tilt = 0}) {
    final w = size.width;
    final h = size.height;
    final path = Path();
    final start = top ? 0.0 : h;
    path.moveTo(0, start);
    for (double x = 0; x <= w; x += 6) {
      final u = x / w;
      final y = h * edge +
          math.sin(u * math.pi * 2 * freq + phase) * h * amp +
          (u - 0.5) * h * tilt;
      path.lineTo(x, y);
    }
    path.lineTo(w, start);
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final phase = t * math.pi * 2;

    // Pita atas, dua lapis dengan kemiringan berlawanan.
    canvas.drawPath(
      _band(size, top: true, edge: 0.17, amp: 0.012, freq: 1.1,
          phase: phase, tilt: 0.05),
      Paint()..color = authRedDark.withValues(alpha: 0.55),
    );
    canvas.drawPath(
      _band(size, top: true, edge: 0.10, amp: 0.010, freq: 1.7,
          phase: -phase + 1.2, tilt: -0.04),
      Paint()..color = Colors.black.withValues(alpha: 0.14),
    );

    // Pita bawah.
    canvas.drawPath(
      _band(size, top: false, edge: 0.88, amp: 0.011, freq: 1.3,
          phase: -phase + 0.6, tilt: -0.04),
      Paint()..color = authRedDark.withValues(alpha: 0.45),
    );
    canvas.drawPath(
      _band(size, top: false, edge: 0.94, amp: 0.008, freq: 2.0,
          phase: phase + 2.0, tilt: 0.03),
      Paint()..color = Colors.black.withValues(alpha: 0.16),
    );

    // Dua cincin tipis sebagai penanda struktur, bukan dekorasi ramai.
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: 0.07);
    canvas.drawCircle(
      Offset(size.width * 1.02, size.height * 0.30),
      size.width * 0.34,
      ring,
    );
    canvas.drawCircle(
      Offset(-size.width * 0.04, size.height * 0.74),
      size.width * 0.26,
      ring,
    );
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.t != t;
}
