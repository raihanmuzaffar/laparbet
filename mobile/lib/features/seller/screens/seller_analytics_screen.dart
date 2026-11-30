import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../services/api_client.dart';

class SellerAnalyticsScreen extends StatefulWidget {
  const SellerAnalyticsScreen({super.key, required this.restaurantId});
  final int restaurantId;

  @override
  State<SellerAnalyticsScreen> createState() => _SellerAnalyticsScreenState();
}

class _SellerAnalyticsScreenState extends State<SellerAnalyticsScreen> {
  String _period = '30 hari';
  DateTime? _customFrom;
  DateTime? _customTo;
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _data = {};

  DateTime get _from {
    final now = DateTime.now();
    return switch (_period) {
      'Hari ini' => DateTime(now.year, now.month, now.day),
      '7 hari' => DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6)),
      'Bulan ini' => DateTime(now.year, now.month),
      'Rentang khusus' => _customFrom ?? DateTime(now.year, now.month, now.day).subtract(const Duration(days: 29)),
      _ => DateTime(now.year, now.month, now.day).subtract(const Duration(days: 29)),
    };
  }
  DateTime get _to => _period == 'Rentang khusus' ? _customTo ?? DateTime.now() : DateTime.now();

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await ApiClient.instance.sellerAnalytics(restaurantId: widget.restaurantId, from: _from, to: _to);
      if (mounted) setState(() { _data = data; _loading = false; });
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _loading = false; });
    }
  }

  int _number(String key) => (_data[key] as num?)?.toInt() ?? 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: cream,
    appBar: AppBar(title: const Text('Analitik penjualan'), backgroundColor: cream, foregroundColor: ink),
    body: RefreshIndicator(onRefresh: _load, child: _loading ? const Center(child: CircularProgressIndicator()) : _error != null ? ListView(children: [const SizedBox(height: 100), Center(child: Text(_error!)), TextButton(onPressed: _load, child: const Text('Coba lagi'))]) : ListView(padding: const EdgeInsets.all(18), children: [
      DropdownButtonFormField<String>(initialValue: _period, decoration: const InputDecoration(labelText: 'Periode'), items: const ['Hari ini', '7 hari', '30 hari', 'Bulan ini', 'Rentang khusus'].map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(), onChanged: (p) { if (p != null) setState(() => _period = p); _load(); }),
      if (_period == 'Rentang khusus') TextButton.icon(onPressed: () async {
        final now = DateTime.now();
        final range = await showDateRangePicker(context: context, firstDate: DateTime(now.year - 5), lastDate: now, initialDateRange: DateTimeRange(start: _customFrom ?? _from, end: _customTo ?? now));
        if (range != null && mounted) { setState(() { _customFrom = range.start; _customTo = range.end; }); _load(); }
      }, icon: const Icon(Icons.date_range), label: Text('${(_customFrom ?? _from).toIso8601String().substring(0, 10)} — ${(_customTo ?? DateTime.now()).toIso8601String().substring(0, 10)}')),
      const SizedBox(height: 16),
      Wrap(spacing: 10, runSpacing: 10, children: [
        _Stat('Total order', '${_number('total_orders')}', Icons.receipt_long_outlined),
        _Stat('Selesai', '${_number('completed_orders')}', Icons.check_circle_outline),
        _Stat('Dibatalkan', '${_number('cancelled_orders')}', Icons.cancel_outlined),
        _Stat('Rata-rata order', formatRupiah(_number('average_order_value')), Icons.trending_up),
      ]),
      const SizedBox(height: 18),
      _Section(title: 'Pendapatan', children: [
        _Value('Subtotal pesanan selesai', _number('sales_subtotal')),
        _Value('Midtrans eligible', _number('eligible_midtrans')),
        _Value('COD (terpisah)', _number('cod_revenue')),
        _Value('Payout committed', _number('payout_total')),
        _Value('Saldo withdrawable', _number('withdrawable_balance'), bold: true),
      ]),
      const SizedBox(height: 18),
      _Section(title: 'Tren pendapatan harian', children: [
        _TrendChart(rows: (_data['sales_trend'] as List? ?? []).whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList()),
      ]),
      const SizedBox(height: 18),
      _Section(title: 'Perbandingan periode sebelumnya', children: [
        _Value('Pendapatan periode lalu', ((_data['previous_period'] as Map?)?['sales_subtotal'] as num?)?.toInt() ?? 0),
        _Value('Order selesai periode lalu', ((_data['previous_period'] as Map?)?['completed_orders'] as num?)?.toInt() ?? 0),
      ]),
      const SizedBox(height: 18),
      _Section(title: 'Status pesanan', children: [for (final e in (_data['orders_by_status'] as Map? ?? {}).entries) _Value(e.key.toString(), (e.value as num?)?.toInt() ?? 0)]),
      const SizedBox(height: 18),
      _Section(title: 'Produk terlaris', children: [
        if ((_data['top_products'] as List? ?? []).isEmpty) const Text('Belum ada penjualan selesai pada periode ini.', style: TextStyle(color: muted))
        else for (final row in _data['top_products'] as List) if (row is Map) ListTile(contentPadding: EdgeInsets.zero, title: Text(row['name']?.toString() ?? 'Menu'), subtitle: Text('${row['quantity_sold'] ?? 0} terjual'), trailing: Text(formatRupiah((row['subtotal'] as num?)?.toInt() ?? 0))),
      ]),
    ])),
  );
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.rows});
  final List<Map<String, dynamic>> rows;
  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const Text('Belum ada pendapatan selesai pada periode ini.', style: TextStyle(color: muted));
    final maxValue = rows.map((r) => (r['revenue'] as num?)?.toDouble() ?? 0).fold<double>(0, (a, b) => math.max(a, b).toDouble());
    return SizedBox(height: 160, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final row in rows.take(14)) Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
        Flexible(child: FractionallySizedBox(heightFactor: maxValue == 0 ? 0 : ((row['revenue'] as num?)?.toDouble() ?? 0) / maxValue, child: Container(decoration: BoxDecoration(color: burgundy, borderRadius: BorderRadius.circular(6))))),
        const SizedBox(height: 6), Text(row['day']?.toString().substring(5) ?? '', style: const TextStyle(fontSize: 9, color: muted)),
      ]))),
    ]));
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.icon);
  final String label; final String value; final IconData icon;
  @override
  Widget build(BuildContext context) => SizedBox(width: 164, child: Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, color: burgundy), const SizedBox(height: 10), Text(value, style: const TextStyle(fontWeight: FontWeight.w800, color: ink)), Text(label, style: const TextStyle(fontSize: 12, color: muted))]))));
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title; final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: ink)), const SizedBox(height: 10), ...children])));
}

class _Value extends StatelessWidget {
  const _Value(this.label, this.value, {this.bold = false});
  final String label; final int value; final bool bold;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [Expanded(child: Text(label, style: TextStyle(color: ink, fontWeight: bold ? FontWeight.w800 : FontWeight.w500))), Text(formatRupiah(value), style: TextStyle(color: ink, fontWeight: bold ? FontWeight.w800 : FontWeight.w600))]));
}
