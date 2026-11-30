import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../services/api_client.dart';

class CourierEarningsScreen extends StatefulWidget {
  const CourierEarningsScreen({super.key});

  @override
  State<CourierEarningsScreen> createState() => _CourierEarningsScreenState();
}

class _CourierEarningsScreenState extends State<CourierEarningsScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _summary = const {};
  List<Map<String, dynamic>> _rows = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await Future.wait([
        ApiClient.instance.courierEarningsSummary(),
        ApiClient.instance.courierEarnings(),
      ]);
      if (!mounted) return;
      setState(() {
        _summary = result[0] as Map<String, dynamic>;
        _rows = result[1] as List<Map<String, dynamic>>;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    }
  }

  String _money(dynamic value) => formatRupiah(toInt(value));

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: cream,
    appBar: AppBar(
      backgroundColor: cream,
      foregroundColor: ink,
      title: const Text('Pendapatan kurir'),
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator(color: burgundy))
        : _error != null
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 10),
                FilledButton(onPressed: _load, child: const Text('Coba lagi')),
              ],
            ),
          )
        : RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                if (_summary['rate_configured'] != true)
                  Card(
                    color: Colors.orange.shade50,
                    child: const ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text('Tarif belum tersedia'),
                      subtitle: Text(
                        'Admin perlu mengaktifkan tarif jasa kurir sebelum earning dapat terbentuk.',
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: _metric(
                        'Total',
                        _money(_summary['total_earnings']),
                        Icons.savings_outlined,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _metric(
                        'Tersedia',
                        _money(_summary['available_balance']),
                        Icons.account_balance_wallet_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _metric(
                  'Sedang diproses',
                  _money(_summary['processing_balance']),
                  Icons.hourglass_top_outlined,
                ),
                const SizedBox(height: 18),
                const Text(
                  'Riwayat earning',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 8),
                if (_rows.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Belum ada earning yang memenuhi syarat.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted),
                      ),
                    ),
                  )
                else
                  ..._rows.map(
                    (row) => Card(
                      child: ListTile(
                        leading: const Icon(
                          Icons.local_shipping_outlined,
                          color: burgundy,
                        ),
                        title: Text(
                          _money(row['amount']),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          '${row['kind'] ?? 'delivery'} · ${row['status'] ?? '-'}\nPesanan ${row['order'] is Map ? row['order']['order_number'] ?? '-' : '-'}',
                        ),
                        isThreeLine: true,
                      ),
                    ),
                  ),
              ],
            ),
          ),
  );

  Widget _metric(String label, String value, IconData icon) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(icon, color: burgundy),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: muted, fontSize: 12)),
                Text(
                  value,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
