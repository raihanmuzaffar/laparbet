import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

// Ruang gambar logis; hasilnya diskalakan ke ukuran widget.
const _kW = 260.0;
const _kH = 220.0;

const _blob = Color(0xFFFDEBE4);
const _blobDot = Color(0xFFF8D3C6);
const _yellow = Color(0xFFFFC24B);
const _amber = Color(0xFFF2A81F);
const _butter = Color(0xFFFFE9B8);
const _bun = Color(0xFFF2A33A);
const _green = Color(0xFF5DB867);
const _tire = Color(0xFF3B1F24);
const _track = Color(0xFFEBDAD5);

/// Ilustrasi vektor untuk satu halaman onboarding.
/// [loop] adalah animasi berulang 0..1 (idle); bila [still], pose diam.
class SceneIllustration extends StatelessWidget {
  const SceneIllustration({
    super.key,
    required this.index,
    required this.loop,
    required this.still,
  });

  final int index;
  final Animation<double> loop;
  final bool still;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _ScenePainter(
          index,
          still ? const AlwaysStoppedAnimation<double>(0.12) : loop,
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.index, this.anim) : super(repaint: anim);

  final int index;
  final Animation<double> anim;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final s = math.min(math.min(size.width / _kW, size.height / _kH), 1.5);
    canvas.save();
    canvas.translate((size.width - _kW * s) / 2, (size.height - _kH * s) / 2);
    canvas.scale(s);

    final t = anim.value;
    _backdrop(canvas, t);
    switch (index) {
      case 0:
        _warung(canvas, t);
      case 1:
        _order(canvas, t);
      case 2:
        _delivery(canvas, t);
      default:
        _seller(canvas, t);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.index != index || old.anim != anim;
}

// ───────────────────────── helpers ─────────────────────────

/// Gelombang sinus periodik: [k] siklus per putaran loop.
double _w(double t, int k, [double phase = 0]) =>
    math.sin((t * k + phase) * 2 * math.pi);

double _lerp(double a, double b, double t) => a + (b - a) * t;

Paint _fill(Color color) => Paint()..color = color;

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

void _rr(Canvas c, Rect r, double radius, Color color) {
  c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)), _fill(color));
}

void _text(
  Canvas c,
  String s,
  Offset center,
  double size,
  Color color, {
  FontWeight weight = FontWeight.w800,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(color: color, fontSize: size, fontWeight: weight),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  tp.dispose();
}

void _ground(Canvas c, double cx, double y, double width) {
  c.drawOval(
    Rect.fromCenter(center: Offset(cx, y), width: width, height: 10),
    _fill(const Color(0x1F590912)),
  );
}

void _phone(Canvas c, Rect r) {
  c.drawRRect(
    RRect.fromRectAndRadius(r.shift(const Offset(0, 6)), const Radius.circular(20)),
    _fill(const Color(0x22590912)),
  );
  _rr(c, r, 20, burgundy);
  _rr(c, r.deflate(5), 15, Colors.white);
  _rr(
    c,
    Rect.fromCenter(center: Offset(r.center.dx, r.top + 11), width: 26, height: 5),
    3,
    burgundy,
  );
}

void _backdrop(Canvas c, double t) {
  final blob = Path()
    ..moveTo(40, 112)
    ..cubicTo(30, 62, 84, 16, 138, 22)
    ..cubicTo(196, 28, 240, 62, 232, 116)
    ..cubicTo(226, 166, 184, 204, 130, 204)
    ..cubicTo(76, 204, 48, 160, 40, 112)
    ..close();
  c.drawPath(blob, _fill(_blob));

  const dots = <List<double>>[
    // x, y, radius, siklus, fase
    [48, 62, 4, 2, 0.0],
    [224, 150, 5, 2, 0.3],
    [62, 178, 3.5, 3, 0.6],
    [214, 72, 3, 3, 0.1],
    [30, 122, 3, 2, 0.8],
    [238, 106, 4, 2, 0.5],
  ];
  for (final d in dots) {
    c.drawCircle(
      Offset(d[0], d[1] + 3 * _w(t, d[3].toInt(), d[4])),
      d[2],
      _fill(_blobDot),
    );
  }
}

// ───────────────────────── 0. warung ─────────────────────────

void _warung(Canvas c, double t) {
  _ground(c, 130, 190, 176);
  _plant(c, const Offset(46, 186), t, 0.0);
  _plant(c, const Offset(214, 186), t, 0.4);

  // Badan warung.
  _rr(c, const Rect.fromLTWH(54, 104, 152, 82), 6, _butter);

  // Jendela.
  for (final x in const [66.0, 164.0]) {
    final r = Rect.fromLTWH(x, 124, 30, 40);
    RRect arch(Rect rect) => RRect.fromRectAndCorners(
      rect,
      topLeft: const Radius.circular(15),
      topRight: const Radius.circular(15),
      bottomLeft: const Radius.circular(4),
      bottomRight: const Radius.circular(4),
    );
    c.drawRRect(arch(r), _fill(Colors.white));
    final glow = 0.85 + 0.15 * _w(t, 3, x / 100);
    c.drawRRect(arch(r.deflate(4)), _fill(_yellow.withValues(alpha: glow)));
    c.drawLine(
      Offset(x + 15, 128),
      Offset(x + 15, 160),
      _stroke(Colors.white, 2),
    );
  }

  // Pintu dengan garpu dan pisau.
  c.drawRRect(
    RRect.fromRectAndCorners(
      const Rect.fromLTWH(112, 128, 36, 58),
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
    ),
    _fill(burgundy),
  );
  final cutlery = _stroke(_butter, 2.4);
  c.drawLine(const Offset(122, 142), const Offset(122, 176), cutlery);
  c.drawLine(const Offset(118, 142), const Offset(118, 152), cutlery);
  c.drawLine(const Offset(126, 142), const Offset(126, 152), cutlery);
  c.drawLine(const Offset(118, 152), const Offset(126, 152), cutlery);
  c.drawLine(const Offset(139, 160), const Offset(139, 176), cutlery);
  c.drawPath(
    Path()
      ..moveTo(138, 142)
      ..quadraticBezierTo(146, 150, 139, 161)
      ..close(),
    _fill(_butter),
  );

  // Tenda bergaris dengan tepi bergelombang.
  const topL = 66.0, topR = 194.0, botL = 40.0, botR = 220.0;
  for (var i = 0; i < 6; i++) {
    final a = i / 6, b = (i + 1) / 6;
    final tl = _lerp(topL, topR, a), tr = _lerp(topL, topR, b);
    final bl = _lerp(botL, botR, a), br = _lerp(botL, botR, b);
    final color = i.isEven ? authRed : Colors.white;
    c.drawPath(
      Path()
        ..moveTo(tl, 72)
        ..lineTo(tr, 72)
        ..lineTo(br, 108)
        ..lineTo(bl, 108)
        ..close(),
      _fill(color),
    );
    c.drawArc(
      Rect.fromCircle(center: Offset((bl + br) / 2, 108), radius: (br - bl) / 2),
      0,
      math.pi,
      true,
      _fill(color),
    );
  }
  _rr(c, const Rect.fromLTWH(60, 63, 140, 11), 5.5, burgundy);

  // Pin lokasi yang memantul.
  final p = Offset(198, 40 + 4 * _w(t, 2));
  c.drawPath(
    Path()
      ..moveTo(p.dx - 9, p.dy + 6)
      ..lineTo(p.dx, p.dy + 24)
      ..lineTo(p.dx + 9, p.dy + 6)
      ..close(),
    _fill(authRed),
  );
  c.drawCircle(p, 12, _fill(authRed));
  c.drawCircle(p, 4.6, _fill(Colors.white));
}

void _plant(Canvas c, Offset base, double t, double phase) {
  c.save();
  c.translate(base.dx, base.dy);
  for (final leaf in const [
    [-0.5, 30.0],
    [0.0, 38.0],
    [0.5, 30.0],
  ]) {
    c.save();
    c.rotate(leaf[0] + 0.06 * _w(t, 2, phase));
    final len = leaf[1];
    c.drawPath(
      Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(-7, -len * 0.5, 0, -len)
        ..quadraticBezierTo(7, -len * 0.5, 0, 0),
      _fill(_yellow),
    );
    c.restore();
  }
  c.restore();
}

// ───────────────────────── 1. pesanan ─────────────────────────

void _order(Canvas c, double t) {
  _ground(c, 130, 206, 110);
  _phone(c, const Rect.fromLTWH(80, 24, 100, 176));

  // Burger.
  c.drawArc(
    Rect.fromCenter(center: const Offset(130, 70), width: 56, height: 40),
    math.pi,
    math.pi,
    true,
    _fill(_bun),
  );
  for (final s in const [
    [-12.0, -12.0],
    [0.0, -17.0],
    [12.0, -12.0],
    [-5.0, -7.0],
    [7.0, -6.0],
  ]) {
    c.drawOval(
      Rect.fromCenter(center: Offset(130 + s[0], 70 + s[1]), width: 4, height: 2.4),
      _fill(_butter),
    );
  }
  for (var i = 0; i < 7; i++) {
    c.drawCircle(Offset(106 + i * 8, 72), 4.5, _fill(_green));
  }
  _rr(c, const Rect.fromLTWH(106, 75, 48, 4), 2, authRed);
  _rr(c, const Rect.fromLTWH(104, 79, 52, 11), 5.5, const Color(0xFF5B2A22));
  c.drawRRect(
    RRect.fromRectAndCorners(
      const Rect.fromLTWH(106, 91, 48, 10),
      topLeft: const Radius.circular(2),
      topRight: const Radius.circular(2),
      bottomLeft: const Radius.circular(7),
      bottomRight: const Radius.circular(7),
    ),
    _fill(_bun),
  );

  _rr(c, const Rect.fromLTWH(100, 113, 60, 6), 3, const Color(0xFFEFE3DF));
  _rr(c, const Rect.fromLTWH(112, 124, 36, 5), 2.5, const Color(0xFFF6EEEB));

  // Timeline status: diterima → disiapkan → diantar → tiba.
  const x0 = 98.0, x1 = 162.0, y = 152.0;
  final cycle = (t * 2) % 1;
  final p = Curves.easeInOut.transform((cycle / 0.8).clamp(0.0, 1.0));
  final current = (p * 3 + 0.001).floor().clamp(0, 3);

  c.drawLine(const Offset(x0, y), const Offset(x1, y), _stroke(_track, 4));
  c.drawLine(const Offset(x0, y), Offset(_lerp(x0, x1, p), y), _stroke(authRed, 4));

  final f = (t * 8) % 1;
  c.drawCircle(
    Offset(_lerp(x0, x1, current / 3), y),
    6 + 6 * f,
    _fill(authRed.withValues(alpha: 0.22 * (1 - f))),
  );
  for (var i = 0; i < 4; i++) {
    final center = Offset(_lerp(x0, x1, i / 3), y);
    final reached = p >= i / 3 - 0.001;
    c.drawCircle(center, 5.5, _fill(Colors.white));
    c.drawCircle(center, 5.5, _stroke(reached ? authRed : _track, 2.2));
    if (reached) c.drawCircle(center, 2.6, _fill(authRed));
  }

  const labels = ['Diterima', 'Disiapkan', 'Diantar', 'Tiba'];
  _rr(
    c,
    Rect.fromCenter(center: const Offset(130, 176), width: 70, height: 17),
    8.5,
    authRed.withValues(alpha: 0.12),
  );
  _text(c, labels[current], const Offset(130, 176), 9, authRed);

  // Gelembung centang.
  final bc = Offset(194, 50 + 3 * _w(t, 2, 0.2));
  c.save();
  c.translate(bc.dx, bc.dy);
  c.scale(1 + 0.05 * _w(t, 2));
  c.drawPath(
    Path()
      ..moveTo(-12, 10)
      ..lineTo(-19, 23)
      ..lineTo(-4, 15)
      ..close(),
    _fill(_yellow),
  );
  c.drawCircle(Offset.zero, 17, _fill(_yellow));
  c.drawPath(
    Path()
      ..moveTo(-8, 0)
      ..lineTo(-2, 6)
      ..lineTo(9, -6),
    _stroke(Colors.white, 3.4),
  );
  c.restore();
}

// ───────────────────────── 2. antar / ambil ─────────────────────────

void _delivery(Canvas c, double t) {
  _ground(c, 128, 183, 170);

  // Garis kecepatan.
  for (var i = 0; i < 3; i++) {
    final k = (t * 3 + i * 0.33) % 1;
    final y = 112.0 + i * 18;
    final x = 40 - k * 20;
    c.drawLine(
      Offset(x, y),
      Offset(x - 22, y),
      _stroke(const Color(0xFFF2B9A8).withValues(alpha: 1 - k), 3),
    );
  }

  c.save();
  c.translate(0, 1.5 * _w(t, 4));
  const rear = Offset(84, 162), front = Offset(188, 162);

  // Kotak pesanan.
  _rr(c, const Rect.fromLTWH(40, 72, 56, 42), 5, _yellow);
  _rr(c, const Rect.fromLTWH(40, 72, 56, 10), 4, _amber);
  c.drawCircle(const Offset(68, 98), 10, _fill(Colors.white));
  _text(c, 'L', const Offset(68, 98), 12, authRed);

  // Bodi.
  c.drawPath(
    Path()
      ..moveTo(60, 150)
      ..cubicTo(58, 128, 70, 120, 92, 120)
      ..lineTo(132, 120)
      ..cubicTo(142, 120, 148, 128, 152, 140)
      ..lineTo(158, 152)
      ..cubicTo(158, 158, 154, 160, 148, 160)
      ..lineTo(96, 160)
      ..cubicTo(78, 160, 62, 158, 60, 150)
      ..close(),
    _fill(authRed),
  );
  _rr(c, const Rect.fromLTWH(104, 152, 50, 7), 3, burgundy);
  _rr(c, const Rect.fromLTWH(86, 111, 50, 10), 5, burgundy);

  // Setang depan.
  c.drawLine(const Offset(150, 142), const Offset(166, 102), _stroke(authRed, 8));
  c.drawLine(const Offset(158, 100), const Offset(182, 96), _stroke(burgundy, 5));
  c.drawCircle(const Offset(173, 111), 5, _fill(_yellow));

  _wheel(c, rear, t);
  _wheel(c, front, t);
  c.drawArc(
    Rect.fromCircle(center: rear, radius: 22),
    math.pi * 1.1,
    math.pi * 0.8,
    false,
    _stroke(burgundy, 5),
  );
  c.drawArc(
    Rect.fromCircle(center: front, radius: 22),
    math.pi * 1.1,
    math.pi * 0.8,
    false,
    _stroke(authRed, 5),
  );
  c.restore();

  // Jam.
  const cc = Offset(206, 44);
  c.drawCircle(cc, 17, _fill(Colors.white));
  c.drawCircle(cc, 17, _stroke(_yellow, 4));
  final minute = t * 2 * math.pi * 6 - math.pi / 2;
  final hour = t * 2 * math.pi - math.pi / 2;
  c.drawLine(cc, cc + Offset(math.cos(minute), math.sin(minute)) * 11, _stroke(burgundy, 2.2));
  c.drawLine(cc, cc + Offset(math.cos(hour), math.sin(hour)) * 7, _stroke(burgundy, 2.6));
  c.drawCircle(cc, 2, _fill(burgundy));
}

void _wheel(Canvas c, Offset center, double t) {
  c.drawCircle(center, 17, _fill(_tire));
  c.drawCircle(center, 9.5, _fill(const Color(0xFFE9DCD8)));
  c.save();
  c.translate(center.dx, center.dy);
  c.rotate(t * 2 * math.pi * 6);
  final spoke = _stroke(_tire, 2);
  for (var i = 0; i < 3; i++) {
    c.drawLine(const Offset(0, -8), const Offset(0, 8), spoke);
    c.rotate(math.pi / 3);
  }
  c.restore();
  c.drawCircle(center, 2.5, _fill(_tire));
}

// ───────────────────────── 3. penjual ─────────────────────────

void _seller(Canvas c, double t) {
  _ground(c, 130, 204, 104);
  _phone(c, const Rect.fromLTWH(84, 26, 92, 168));

  // Header di layar.
  c.drawCircle(const Offset(102, 49), 6, _fill(const Color(0xFFFFD9CF)));
  _rr(c, const Rect.fromLTWH(113, 43, 38, 5), 2.5, const Color(0xFFEFE3DF));
  _rr(c, const Rect.fromLTWH(113, 51, 24, 4), 2, const Color(0xFFF6EEEB));

  // Kartu pendapatan.
  _rr(c, const Rect.fromLTWH(94, 64, 72, 42), 10, authRed);
  _text(c, 'Hari ini', const Offset(130, 77), 8, Colors.white.withValues(alpha: 0.85),
      weight: FontWeight.w600);
  _text(c, 'Rp 1,2 jt', const Offset(130, 93), 14, Colors.white);

  // Grafik batang.
  const heights = [16.0, 26.0, 20.0, 34.0, 28.0];
  const baseline = 176.0;
  for (var i = 0; i < heights.length; i++) {
    final h = heights[i] * (1 + 0.15 * _w(t, 2, i * 0.12));
    final x = 100.0 + i * 15;
    c.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(x - 4.5, baseline - h, 9, h),
        topLeft: const Radius.circular(3),
        topRight: const Radius.circular(3),
      ),
      _fill(i == 3 ? authRed : const Color(0xFFF3C9BE)),
    );
  }

  // Lonceng notifikasi.
  c.save();
  c.translate(62, 46);
  c.rotate(0.22 * _w(t, 3));
  c.translate(0, 12);
  c.drawPath(
    Path()
      ..moveTo(-11, 12)
      ..cubicTo(-11, -2, -6, -10, 0, -10)
      ..cubicTo(6, -10, 11, -2, 11, 12)
      ..close(),
    _fill(_yellow),
  );
  _rr(c, const Rect.fromLTWH(-13, 12, 26, 4), 2, _amber);
  c.drawCircle(const Offset(0, 20), 3, _fill(_amber));
  c.drawCircle(const Offset(9, -6), 4.5, _fill(authRed));
  c.restore();

  // Koin.
  final coin = Offset(200, 78 + 4 * _w(t, 2, 0.25));
  c.drawCircle(coin, 15, _fill(_yellow));
  c.drawCircle(coin, 15, _stroke(_amber, 3));
  _text(c, 'Rp', coin, 11, burgundy);

  // Kilau.
  for (final s in const [
    [206.0, 132.0, 5.0, 0.0],
    [52.0, 140.0, 4.0, 0.5],
  ]) {
    final k = s[2] * (0.7 + 0.3 * _w(t, 3, s[3]));
    final p = _stroke(_yellow, 2.2);
    c.drawLine(Offset(s[0] - k, s[1]), Offset(s[0] + k, s[1]), p);
    c.drawLine(Offset(s[0], s[1] - k), Offset(s[0], s[1] + k), p);
  }
}