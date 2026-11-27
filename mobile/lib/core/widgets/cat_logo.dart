import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// Maskot kucing LAPARBET, digambar dengan CustomPainter sehingga bisa
/// dianimasikan (kedip sebelah mata, lidah, telinga bergerak).
class CatLogo extends StatelessWidget {
  const CatLogo({
    super.key,
    required this.size,
    this.wink = 1,
    this.twitch = 0,
  });

  final double size;

  /// 0 = kedua mata terbuka, 1 = mata kanan berkedip + lidah keluar.
  final double wink;

  /// -1..1, gerakan telinga kanan.
  final double twitch;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _CatLogoPainter(wink: wink, twitch: twitch)),
    );
  }
}

class _CatLogoPainter extends CustomPainter {
  const _CatLogoPainter({required this.wink, required this.twitch});

  final double wink;
  final double twitch;

  static const _fur = Color(0xFFFFF6F3);
  static const _inner = Color(0xFFF7B5B9);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    Offset p(double x, double y) => Offset(x * s, y * s);

    final fill = Paint()
      ..color = _fur
      ..style = PaintingStyle.fill;
    final round = Paint()
      ..color = _fur
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.05
      ..strokeJoin = StrokeJoin.round;
    final innerFill = Paint()..color = _inner;

    // Kumis (di belakang kepala).
    final whisker = Paint()
      ..color = _fur.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * 0.022;
    canvas.drawLine(p(0.16, 0.63), p(0.02, 0.58), whisker);
    canvas.drawLine(p(0.16, 0.69), p(0.03, 0.73), whisker);
    canvas.drawLine(p(0.84, 0.63), p(0.98, 0.58), whisker);
    canvas.drawLine(p(0.84, 0.69), p(0.97, 0.73), whisker);

    Path tri(bool right, List<List<double>> pts) {
      final path = Path();
      for (var i = 0; i < pts.length; i++) {
        final o = p(right ? 1 - pts[i][0] : pts[i][0], pts[i][1]);
        if (i == 0) {
          path.moveTo(o.dx, o.dy);
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      return path..close();
    }

    Path ear(bool right) => tri(right, [
          [0.15, 0.55],
          [0.19, 0.13],
          [0.45, 0.30],
        ]);

    Path earInner(bool right) => tri(right, [
          [0.22, 0.42],
          [0.24, 0.22],
          [0.37, 0.31],
        ]);

    // Telinga kiri.
    canvas.drawPath(ear(false), fill);
    canvas.drawPath(ear(false), round);
    canvas.drawPath(earInner(false), innerFill);

    // Telinga kanan (berputar sedikit saat twitch).
    canvas.save();
    final pivot = p(0.80, 0.42);
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(twitch * 0.12);
    canvas.translate(-pivot.dx, -pivot.dy);
    canvas.drawPath(ear(true), fill);
    canvas.drawPath(ear(true), round);
    canvas.drawPath(earInner(true), innerFill);
    canvas.restore();

    // Kepala.
    final head = Rect.fromCenter(
      center: p(0.5, 0.60),
      width: s * 0.80,
      height: s * 0.68,
    );
    canvas.drawOval(head, fill);

    // Pipi.
    final blush = Paint()..color = _inner.withValues(alpha: 0.75);
    canvas.drawCircle(p(0.25, 0.67), s * 0.045, blush);
    canvas.drawCircle(p(0.75, 0.67), s * 0.045, blush);

    final ink = Paint()
      ..color = authRed
      ..style = PaintingStyle.fill;
    final inkStroke = Paint()
      ..color = authRed
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Mata kiri (selalu terbuka).
    canvas.drawCircle(p(0.34, 0.57), s * 0.06, ink);
    canvas.drawCircle(
      p(0.32, 0.55),
      s * 0.017,
      Paint()..color = Colors.white,
    );

    // Mata kanan: membulat -> menutup menjadi busur "^".
    final double open = (1 - wink).clamp(0.0, 1.0).toDouble();
    final eyeCenter = p(0.66, 0.57);
    if (open > 0.18) {
      canvas.drawOval(
        Rect.fromCenter(
          center: eyeCenter,
          width: s * 0.12,
          height: s * 0.12 * open,
        ),
        ink,
      );
    } else {
      inkStroke.strokeWidth = s * 0.03;
      final a = p(0.60, 0.58);
      final c = p(0.66, 0.50);
      final b = p(0.72, 0.58);
      final arc = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(c.dx, c.dy, b.dx, b.dy);
      canvas.drawPath(arc, inkStroke);
    }

    // Hidung.
    final n1 = p(0.465, 0.645);
    final n2 = p(0.535, 0.645);
    final n3 = p(0.5, 0.685);
    final nose = Path()
      ..moveTo(n1.dx, n1.dy)
      ..lineTo(n2.dx, n2.dy)
      ..lineTo(n3.dx, n3.dy)
      ..close();
    canvas.drawPath(nose, ink);
    canvas.drawPath(
      nose,
      Paint()
        ..color = authRed
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = s * 0.015,
    );

    // Lidah (muncul bersama kedipan).
    if (wink > 0.05) {
      final t = Curves.easeOutBack.transform(wink.clamp(0.0, 1.0).toDouble());
      canvas.save();
      canvas.translate(p(0.575, 0.72).dx, p(0.575, 0.72).dy);
      canvas.scale(t);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(0, s * 0.03),
          width: s * 0.07,
          height: s * 0.085,
        ),
        Paint()..color = const Color(0xFFF2626C),
      );
      canvas.restore();
    }

    // Mulut "ω".
    inkStroke.strokeWidth = s * 0.024;
    final m0 = p(0.5, 0.685);
    final mc = p(0.5, 0.745);
    final ml = p(0.43, 0.73);
    final mr = p(0.57, 0.73);
    final mouth = Path()
      ..moveTo(m0.dx, m0.dy)
      ..quadraticBezierTo(mc.dx, mc.dy, ml.dx, ml.dy)
      ..moveTo(m0.dx, m0.dy)
      ..quadraticBezierTo(mc.dx, mc.dy, mr.dx, mr.dy);
    canvas.drawPath(mouth, inkStroke);

    // Titik kecil di dahi agar tidak terlalu datar.
    final mark = Paint()
      ..color = _inner
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * 0.02;
    canvas.drawLine(p(0.47, 0.40), p(0.47, 0.45), mark);
    canvas.drawLine(p(0.53, 0.40), p(0.53, 0.45), mark);
  }

  @override
  bool shouldRepaint(_CatLogoPainter old) =>
      old.wink != wink || old.twitch != twitch;
}
