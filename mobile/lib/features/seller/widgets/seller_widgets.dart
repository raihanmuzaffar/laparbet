import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/customer_ui.dart';
import '../seller_controller.dart';

const sellerBorder = Color(0xFFF2E6E2);
const sellerBarIdle = Color(0xFFF3CDD0);

/// 980000 -> "Rp980 rb", 3120000 -> "Rp3,1 jt"
String compactRp(int value) {
  if (value >= 1000000) {
    final v = (value / 100000).round() / 10;
    return 'Rp${v.toString().replaceAll('.', ',')} jt';
  }
  if (value >= 1000) return 'Rp${(value / 1000).round()} rb';
  return 'Rp$value';
}

String relativeTime(Object? raw) {
  final date = raw == null ? null : DateTime.tryParse(raw.toString());
  if (date == null) return '';
  final diff = DateTime.now().difference(date.toLocal());
  if (diff.inMinutes < 1) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  return '${diff.inDays} hari lalu';
}

String customerNameOf(Map<String, dynamic> order) {
  final user = order['user'];
  if (user is Map && user['name'] != null) return user['name'].toString();
  return order['recipient_name']?.toString() ?? 'Pelanggan';
}

List<Map<String, dynamic>> itemsOf(Map<String, dynamic> order) {
  final items = order['items'];
  if (items is! List) return const [];
  return items.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

// ---------------------------------------------------------------------------
// Navigasi bawah
// ---------------------------------------------------------------------------

class SellerNavBar extends StatelessWidget {
  const SellerNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    this.pendingOrders = 0,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final int pendingOrders;

  static const labels = ['Ringkasan', 'Pesanan', 'Menu', 'Pendapatan', 'Toko'];
  static const _icons = [
    Icons.space_dashboard_outlined,
    Icons.receipt_long_outlined,
    Icons.restaurant_menu_outlined,
    Icons.account_balance_wallet_outlined,
    Icons.storefront_outlined,
  ];
  static const _active = [
    Icons.space_dashboard_rounded,
    Icons.receipt_long_rounded,
    Icons.restaurant_menu_rounded,
    Icons.account_balance_wallet_rounded,
    Icons.storefront_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: sellerBorder)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: _NavItem(
                    icon: _icons[i],
                    activeIcon: _active[i],
                    label: labels[i],
                    selected: i == selectedIndex,
                    badge: i == 1 ? pendingOrders : 0,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.badge,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? burgundy : muted;
    return Semantics(
      button: true,
      selected: selected,
      label: badge > 0 ? '$label, $badge baru' : label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        highlightShape: BoxShape.rectangle,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: selected ? 56 : 44,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? dustyPink : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(selected ? activeIcon : icon, size: 22, color: color),
                ),
                Positioned(
                  right: selected ? 6 : 0,
                  top: -3,
                  child: AnimatedScale(
                    scale: badge > 0 ? 1 : 0,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutBack,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 16),
                      height: 16,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: coral,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Text(
                        badge > 9 ? '9+' : '$badge',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          height: 1,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 10.5,
                height: 1.1,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Kontrol kecil
// ---------------------------------------------------------------------------

class SellerSwitch extends StatelessWidget {
  const SellerSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return Semantics(
      toggled: value,
      enabled: enabled,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                onChanged!(!value);
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: 46,
            height: 27,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: value ? burgundy : const Color(0xFFE3D3D0),
              borderRadius: BorderRadius.circular(999),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 21,
                height: 21,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Chip filter yang bisa digulir mendatar.
class ChipRow extends StatelessWidget {
  const ChipRow({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.counts,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;
  final List<int>? counts;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: labels.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final on = i == selected;
          final count = counts?[i] ?? 0;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelected(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? burgundy : Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: on ? burgundy : const Color(0xFFF0D9D9)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    labels[i],
                    style: TextStyle(
                      color: on ? Colors.white : ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (counts != null && count > 0) ...[
                    const SizedBox(width: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: on ? Colors.white.withValues(alpha: 0.22) : dustyPink,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(
                          color: on ? Colors.white : burgundy,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Dua atau tiga pilihan dengan penanda yang meluncur.
class SegmentedPill extends StatelessWidget {
  const SegmentedPill({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dustyPink,
        borderRadius: BorderRadius.circular(999),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / labels.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                left: w * selected,
                top: 0,
                bottom: 0,
                width: w,
                child: Container(
                  decoration: BoxDecoration(
                    color: burgundy,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelected(i),
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 200),
                            style: TextStyle(
                              color: i == selected ? Colors.white : burgundy,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                            child: Text(labels[i]),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class SellerCard extends StatelessWidget {
  const SellerCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Ink(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: sellerBorder),
          ),
          child: child,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Statistik
// ---------------------------------------------------------------------------

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.money = false,
    this.emphasis = false,
  });

  final String label;
  final int value;
  final IconData icon;
  final bool money;
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    final fg = emphasis ? Colors.white : ink;
    final sub = emphasis ? Colors.white.withValues(alpha: 0.8) : muted;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: emphasis ? burgundy : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: emphasis ? burgundy : sellerBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: emphasis ? Colors.white.withValues(alpha: 0.16) : dustyPink,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 19, color: emphasis ? Colors.white : burgundy),
          ),
          const SizedBox(height: 12),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.toDouble()),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                money ? formatRupiah(v.round()) : '${v.round()}',
                style: TextStyle(
                  color: fg,
                  fontSize: 22,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: sub, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// Diagram batang. Batang tumbuh saat pertama tampil; ketuk untuk melihat nilainya.
class SalesBars extends StatefulWidget {
  const SalesBars({super.key, required this.values, required this.labels});

  final List<int> values;
  final List<String> labels;

  @override
  State<SalesBars> createState() => _SalesBarsState();
}

class _SalesBarsState extends State<SalesBars> {
  int _selected = 0;

  int _bestIndex(List<int> values) {
    if (values.isEmpty) return 0;
    var best = 0;
    for (var i = 1; i < values.length; i++) {
      if (values[i] > values[best]) best = i;
    }
    return best;
  }

  @override
  void initState() {
    super.initState();
    _selected = _bestIndex(widget.values);
  }

  @override
  void didUpdateWidget(SalesBars old) {
    super.didUpdateWidget(old);
    if (old.values.length != widget.values.length ||
        _selected >= widget.values.length) {
      _selected = _bestIndex(widget.values);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.values.isEmpty || widget.labels.isEmpty) {
      return const SizedBox(
        height: 190,
        child: Center(
          child: Text(
            'Belum ada data penjualan.',
            style: TextStyle(color: muted, fontSize: 13),
          ),
        ),
      );
    }

    return TweenAnimationBuilder<double>(
      key: ValueKey(widget.values.length),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 750),
      curve: Curves.easeOutCubic,
      builder: (context, grow, _) => LayoutBuilder(
        builder: (context, box) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            final slot = box.maxWidth / widget.values.length;
            final i = (d.localPosition.dx / slot).floor();
            if (i >= 0 && i < widget.values.length && i != _selected) {
              HapticFeedback.selectionClick();
              setState(() => _selected = i);
            }
          },
          child: CustomPaint(
            size: Size(box.maxWidth, 190),
            painter: _BarsPainter(
              values: widget.values,
              labels: widget.labels,
              selected: _selected.clamp(0, widget.values.length - 1),
              grow: grow,
            ),
          ),
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.values,
    required this.labels,
    required this.selected,
    required this.grow,
  });

  final List<int> values;
  final List<String> labels;
  final int selected;
  final double grow;

  @override
  void paint(Canvas canvas, Size size) {
    final n = math.min(values.length, labels.length);
    if (n == 0) return;
    final rawMax = values.take(n).reduce(math.max).toDouble();
    final maxV = rawMax <= 0 ? 1.0 : rawMax;
    const top = 34.0;
    const bottom = 24.0;
    final chartH = size.height - top - bottom;
    final slot = size.width / n;
    final barW = math.min(slot * 0.52, 34.0);

    // Garis bantu.
    final guide = Paint()
      ..color = sellerBorder
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = top + chartH * i / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), guide);
    }

    for (var i = 0; i < n; i++) {
      final cx = slot * i + slot / 2;
      final h = chartH * (values[i] / maxV) * grow;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - barW / 2, top + chartH - h, barW, h),
        topLeft: const Radius.circular(8),
        topRight: const Radius.circular(8),
        bottomLeft: const Radius.circular(3),
        bottomRight: const Radius.circular(3),
      );
      canvas.drawRRect(rect, Paint()..color = i == selected ? authRed : sellerBarIdle);

      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 11,
            color: i == selected ? ink : muted,
            fontWeight: i == selected ? FontWeight.w800 : FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, size.height - tp.height - 2));
    }

    // Balon nilai di atas batang terpilih.
    final cx = slot * selected + slot / 2;
    final label = TextPainter(
      text: TextSpan(
        text: compactRp(values[selected]),
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 11.5,
          color: Colors.white,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final bw = label.width + 18;
    final barTop = top + chartH - chartH * (values[selected] / maxV) * grow;
    final bx = (cx - bw / 2).clamp(0.0, size.width - bw).toDouble();
    final by = math.max(0.0, barTop - 30);
    final bubble = RRect.fromRectAndRadius(
      Rect.fromLTWH(bx, by, bw, 22),
      const Radius.circular(8),
    );
    canvas.drawRRect(bubble, Paint()..color = ink);
    label.paint(canvas, Offset(bx + 9, by + (22 - label.height) / 2));
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.selected != selected || old.grow != grow || old.values != values;
}

// ---------------------------------------------------------------------------
// Foto menu: piring sederhana berwarna sesuai kategori
// ---------------------------------------------------------------------------

class DishThumb extends StatelessWidget {
  const DishThumb({super.key, required this.category, required this.seed, this.size = 60});

  final String category;
  final int seed;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _ThumbPainter(category, seed)),
    );
  }
}

class _ThumbPainter extends CustomPainter {
  const _ThumbPainter(this.category, this.seed);

  final String category;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final rect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(s * 0.26));
    final bg = switch (category) {
      'Minuman' => const Color(0xFFFFE3D4),
      'Camilan' => const Color(0xFFFFEFC9),
      _ => dustyPink,
    };
    canvas.drawRRect(rect, Paint()..color = bg);
    canvas.save();
    canvas.clipRRect(rect);

    final c = size.center(Offset.zero);
    final rnd = math.Random(seed * 7919);

    if (category == 'Minuman') {
      // Gelas dengan es dan sedotan.
      final glass = Path()
        ..moveTo(c.dx - s * 0.17, c.dy - s * 0.22)
        ..lineTo(c.dx + s * 0.17, c.dy - s * 0.22)
        ..lineTo(c.dx + s * 0.13, c.dy + s * 0.26)
        ..quadraticBezierTo(c.dx, c.dy + s * 0.30, c.dx - s * 0.13, c.dy + s * 0.26)
        ..close();
      final tint = [
        const Color(0xFFD98A3D),
        const Color(0xFFF3A33B),
        const Color(0xFFB8744A),
      ][seed % 3];
      canvas.drawPath(glass, Paint()..color = Colors.white);
      canvas.save();
      canvas.clipPath(glass);
      canvas.drawRect(
        Rect.fromLTRB(0, c.dy - s * 0.08, s, s),
        Paint()..color = tint,
      );
      canvas.restore();
      canvas.drawLine(
        Offset(c.dx + s * 0.04, c.dy - s * 0.1),
        Offset(c.dx + s * 0.13, c.dy - s * 0.34),
        Paint()
          ..color = authRed
          ..strokeWidth = s * 0.04
          ..strokeCap = StrokeCap.round,
      );
      for (var i = 0; i < 3; i++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(c.dx - s * 0.06 + i * s * 0.06, c.dy + s * 0.02 + (i % 2) * s * 0.08),
              width: s * 0.07,
              height: s * 0.07,
            ),
            Radius.circular(s * 0.015),
          ),
          Paint()..color = Colors.white.withValues(alpha: 0.7),
        );
      }
    } else {
      // Piring dari atas.
      canvas.drawCircle(c, s * 0.34, Paint()..color = Colors.white);
      canvas.drawCircle(
        c,
        s * 0.34,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.02
          ..color = const Color(0xFFF0CFCB),
      );
      final food = category == 'Camilan' ? const Color(0xFFE8A53C) : const Color(0xFFE48A3A);
      canvas.drawCircle(c.translate(0, s * 0.01), s * 0.22, Paint()..color = food);
      final dots = [
        const Color(0xFFFFD27A),
        authCustomerGreen,
        coral,
        Colors.white,
      ];
      for (var i = 0; i < 7; i++) {
        final a = rnd.nextDouble() * math.pi * 2;
        final r = rnd.nextDouble() * s * 0.17;
        canvas.drawCircle(
          c.translate(math.cos(a) * r, math.sin(a) * r),
          s * (0.022 + rnd.nextDouble() * 0.02),
          Paint()..color = dots[(i + seed) % dots.length],
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ThumbPainter old) =>
      old.category != category || old.seed != seed;
}

// ---------------------------------------------------------------------------
// Kartu pesanan
// ---------------------------------------------------------------------------

typedef OrderActionCallback = Future<bool> Function(Map<String, dynamic> order, String action);

class SellerOrderCard extends StatelessWidget {
  const SellerOrderCard({
    super.key,
    required this.order,
    required this.busy,
    required this.onAction,
    required this.onOpen,
    this.compact = false,
  });

  final Map<String, dynamic> order;
  final bool busy;
  final OrderActionCallback onAction;
  final VoidCallback onOpen;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final status = order['status']?.toString() ?? 'pending';
    final items = itemsOf(order);
    final shown = items.take(2).toList();
    final more = items.length - shown.length;
    final actions = SellerController.actionsFor(order);
    final when = relativeTime(order['created_at']);

    return SellerCard(
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order['order_number']?.toString() ?? 'Pesanan',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              StatusPill(
                label: orderStatusLabel(
                  status,
                  deliveryMethod: order['delivery_method']?.toString(),
                ),
                color: statusColor(status),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              customerNameOf(order),
              deliveryLabel(order['delivery_method']?.toString()),
              if (when.isNotEmpty) when,
            ].join(', '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: muted, fontSize: 12.5),
          ),
          if (!compact) ...[
            const SizedBox(height: 12),
            for (final item in shown)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      decoration: BoxDecoration(
                        color: dustyPink,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        '${toInt(item['quantity'])}×',
                        style: const TextStyle(
                          color: burgundy,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        item['menu_name']?.toString() ?? 'Menu',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: ink, fontSize: 13.5),
                      ),
                    ),
                  ],
                ),
              ),
            if (more > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '+ $more menu lainnya',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  formatRupiah(toInt(order['total'])),
                  style: const TextStyle(
                    color: ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              for (final a in actions) ...[
                const SizedBox(width: 8),
                SmallActionButton(
                  label: a.label,
                  destructive: a.destructive,
                  filled: !a.destructive,
                  busy: busy,
                  onPressed: () => onAction(order, a.action),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class SmallActionButton extends StatelessWidget {
  const SmallActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.destructive = false,
    this.filled = true,
    this.busy = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool destructive;
  final bool filled;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? coral : burgundy;
    return SizedBox(
      height: 38,
      child: TextButton(
        onPressed: busy ? null : onPressed,
        style: TextButton.styleFrom(
          foregroundColor: filled ? Colors.white : color,
          backgroundColor: filled ? color : Colors.transparent,
          disabledBackgroundColor: filled ? color.withValues(alpha: 0.4) : Colors.transparent,
          disabledForegroundColor: filled ? Colors.white70 : color.withValues(alpha: 0.4),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
            side: filled ? BorderSide.none : BorderSide(color: color.withValues(alpha: busy ? 0.4 : 1)),
          ),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        ),
        child: Text(label),
      ),
    );
  }
}

/// Garis kemajuan tahapan pesanan untuk sheet detail pesanan.
class OrderProgress extends StatelessWidget {
  const OrderProgress({super.key, required this.status, this.deliveryMethod});

  final String status;
  final String? deliveryMethod;

  bool get _hasDeliveryStage => deliveryMethod == 'restaurant_delivery';

  List<String> get _labels => _hasDeliveryStage
      ? const ['Diterima', 'Disiapkan', 'Siap', 'Diantar', 'Selesai']
      : const ['Diterima', 'Disiapkan', 'Siap', 'Selesai'];

  int get _step => switch (status) {
    'pending' => -1,
    'confirmed' => 0,
    'preparing' => 1,
    'ready_for_pickup' || 'picked_up' => 2,
    'on_the_way' => _hasDeliveryStage ? 3 : 2,
    'delivered' => _hasDeliveryStage ? 4 : 3,
    _ => -1,
  };

  @override
  Widget build(BuildContext context) {
    final failed = status == 'cancelled' || status == 'rejected';
    if (failed) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: coral.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const Icon(Icons.block_rounded, color: coral, size: 18),
            const SizedBox(width: 8),
            Text(
              orderStatusLabel(status),
              style: const TextStyle(color: coral, fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return Row(
      children: [
        for (var i = 0; i < _labels.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: i <= _step ? 1 : 0),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: Color.lerp(const Color(0xFFF0D9D9), burgundy, v),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _labels[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: i <= _step ? ink : muted,
                    fontSize: 11,
                    fontWeight: i == _step ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (i < _labels.length - 1) const SizedBox(width: 5),
        ],
      ],
    );
  }
}

/// Baris pengaturan di dalam kelompok putih.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.last = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final color = danger ? coral : ink;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          border: last ? null : const Border(bottom: BorderSide(color: sellerBorder)),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: danger ? coral.withValues(alpha: 0.1) : dustyPink,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 19, color: danger ? coral : burgundy),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle!,
                        style: const TextStyle(color: muted, fontSize: 12, height: 1.3),
                      ),
                    ),
                ],
              ),
            ),
            if (trailing != null)
              trailing!
            else if (onTap != null)
              const Icon(Icons.chevron_right_rounded, color: muted),
          ],
        ),
      ),
    );
  }
}

class SettingGroup extends StatelessWidget {
  const SettingGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: sellerBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

/// Konfirmasi penolakan pesanan dengan alasan opsional (maks 500 karakter).
/// Mengembalikan null jika penjual membatalkan dialog.
Future<String?> showRejectOrderDialog(
  BuildContext context,
  Map<String, dynamic> order,
) {
  final controller = TextEditingController();
  const quickReasons = ['Stok habis', 'Warung sedang tutup', 'Antrean penuh'];
  final number = order['order_number']?.toString() ?? 'pesanan ini';

  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: cream,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: const Text(
        'Tolak pesanan?',
        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Stok menu pada $number akan dikembalikan otomatis.',
              style: const TextStyle(color: muted, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final r in quickReasons)
                  ActionChip(
                    label: Text(r, style: const TextStyle(fontSize: 12)),
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: sellerBorder),
                    onPressed: () {
                      controller.text = r;
                      controller.selection = TextSelection.collapsed(
                        offset: r.length,
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              maxLines: 2,
              maxLength: 500,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Alasan penolakan (opsional)',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
          style: TextButton.styleFrom(foregroundColor: coral),
          child: const Text(
            'Tolak pesanan',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  ).whenComplete(controller.dispose);
}

class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.stars, this.size = 14});

  final int stars;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 5; i++)
          Icon(
            i < stars ? Icons.star_rounded : Icons.star_outline_rounded,
            size: size,
            color: i < stars ? const Color(0xFFF0A24B) : const Color(0xFFE3D3D0),
          ),
      ],
    );
  }
}
