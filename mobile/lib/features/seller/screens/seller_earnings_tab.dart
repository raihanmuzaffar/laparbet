import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/auth_background.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/reveal.dart';
import '../../../core/widgets/skeleton.dart';
import '../seller_store.dart';
import 'seller_analytics_screen.dart';
import '../widgets/seller_widgets.dart';

class SellerEarningsTab extends StatefulWidget {
  const SellerEarningsTab({super.key, required this.store});

  final SellerStore store;

  @override
  State<SellerEarningsTab> createState() => _SellerEarningsTabState();
}

class _SellerEarningsTabState extends State<SellerEarningsTab> {
  int _period = 0;

  void _withdraw() {
    final store = widget.store;
    if (store.pendingWithdrawal == null && store.balance < store.minimumPayout) return;
    if (store.pendingWithdrawal == null &&
        store.restaurantStatus != null &&
        store.restaurantStatus != 'active') {
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => _WithdrawSheet(
        store: widget.store,
        onDone: (amount) {
          Navigator.of(sheetContext).pop();
          showAppNotice(
            context,
            'Permintaan pencairan ${formatRupiah(amount)} berhasil dikirim.',
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final values = _period == 0 ? store.weekValues : store.monthValues;
        final labels = _period == 0 ? store.weekLabels : store.monthLabels;
        final periodTotal = values.fold<int>(0, (a, b) => a + b);

        return RefreshIndicator(
          color: burgundy,
          onRefresh: store.loadEarnings,
          child: ListView(
            padding: EdgeInsets.zero,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const RootHeader(
                title: 'Pendapatan',
                subtitle: 'Saldo dan ringkasan penjualan warungmu',
              ),
              const SizedBox(height: 18),
              if (store.restaurantId != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SellerAnalyticsScreen(restaurantId: store.restaurantId!))),
                      icon: const Icon(Icons.analytics_outlined),
                      label: const Text('Analitik lengkap'),
                    ),
                  ),
                ),
              if (store.earningsLoading && store.gross == 0 && store.payouts.isEmpty)
                const SkeletonPulse(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      children: [
                        SkeletonBox(height: 170, radius: 26),
                        SizedBox(height: 16),
                        SkeletonBox(height: 220, radius: 20),
                      ],
                    ),
                  ),
                )
              else if (store.earningsError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: EmptyPanel(
                    icon: Icons.cloud_off_rounded,
                    title: 'Pendapatan belum bisa dimuat',
                    body: store.earningsError!,
                    actionLabel: 'Coba lagi',
                    onAction: store.loadEarnings,
                  ),
                )
              else if (store.restaurantId == null)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: EmptyPanel(
                    icon: Icons.storefront_outlined,
                    title: 'Belum ada warung aktif',
                    body: 'Pendapatan warung akan tampil setelah warungmu aktif.',
                  ),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Reveal(
                    child: _BalanceCard(
                      balance: store.balance,
                      completedOrders: store.completedOrders,
                      canWithdraw: store.pendingWithdrawal != null ||
                          (store.balance >= store.minimumPayout &&
                              (store.restaurantStatus == null ||
                                  store.restaurantStatus == 'active')),
                      blockedReason:
                          store.restaurantStatus != null &&
                                  store.restaurantStatus != 'active'
                              ? 'Pencairan ditahan sampai admin meninjau status warung.'
                              : 'Saldo belum mencapai minimum ${formatRupiah(store.minimumPayout)}.',
                      onWithdraw: _withdraw,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SegmentedPill(
                    labels: const ['7 hari', '4 minggu'],
                    selected: _period,
                    onSelected: (i) => setState(() => _period = i),
                  ),
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: _MiniStat(
                          label: 'Omzet Midtrans siap cair',
                          value: formatRupiah(store.eligibleMidtransGross),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MiniStat(
                          label: 'Omzet COD (tunai)',
                          value: formatRupiah(store.codGross),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: _MiniStat(
                          label: 'Sudah dicairkan',
                          value: formatRupiah(store.paidWithdrawn),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MiniStat(
                          label: 'Menunggu',
                          value: formatRupiah(store.pendingWithdrawn),
                        ),
                      ),
                    ],
                  ),
                ),
                if (store.processingWithdrawn > 0) ...[
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _MiniStat(
                      label: 'Sedang diproses',
                      value: formatRupiah(store.processingWithdrawn),
                    ),
                  ),
                ],
                if (store.balanceReviewRequired) ...[
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _MiniStat(
                      label: 'Perlu peninjauan saldo',
                      value: 'Defisit ${formatRupiah(store.balanceDeficit)}',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SellerCard(
                    padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _period == 0 ? 'Penjualan 7 hari terakhir' : 'Penjualan 4 minggu terakhir',
                                  style: const TextStyle(color: muted, fontSize: 12),
                                ),
                              ),
                              Text(
                                formatRupiah(periodTotal),
                                style: const TextStyle(
                                  color: ink,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        SalesBars(values: values, labels: labels),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                const SectionTitle(title: 'Riwayat pencairan'),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: store.payouts.isEmpty
                      ? const EmptyPanel(
                          icon: Icons.account_balance_wallet_outlined,
                          title: 'Belum ada pencairan saldo',
                          body: 'Riwayat permintaan pencairan saldo warungmu akan tampil di sini.',
                        )
                      : SettingGroup(
                          children: [
                            for (var i = 0; i < store.payouts.length; i++)
                              _PayoutRow(
                                payout: store.payouts[i],
                                last: i == store.payouts.length - 1,
                              ),
                          ],
                        ),
                ),
              ],
              const SizedBox(height: 28),
            ],
          ),
        );
      },
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.completedOrders,
    required this.canWithdraw,
    required this.blockedReason,
    required this.onWithdraw,
  });

  final int balance;
  final int completedOrders;
  final bool canWithdraw;
  final String blockedReason;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: SizedBox(
        height: 170,
        child: AuthBackground(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Saldo yang bisa dicairkan',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: balance.toDouble()),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatRupiah(v.round()),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    const Icon(Icons.receipt_long_outlined, color: Colors.white70, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        canWithdraw ? '$completedOrders pesanan selesai' : blockedReason,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: canWithdraw ? 13 : 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: canWithdraw ? onWithdraw : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                        decoration: BoxDecoration(
                          color: canWithdraw
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Cairkan',
                          style: TextStyle(
                            color: canWithdraw ? authRed : Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SellerCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: muted, fontSize: 12)),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                color: ink,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PayoutRow extends StatelessWidget {
  const _PayoutRow({required this.payout, required this.last});

  final Payout payout;
  final bool last;

  static String _statusLabel(String status) => switch (status) {
        'pending' => 'Menunggu',
        'processing' => 'Diproses',
        'paid' => 'Dicairkan',
        'rejected' => 'Ditolak',
        _ => status,
      };

  static Color _statusColor(String status) => switch (status) {
        'paid' => authCustomerGreen,
        'rejected' => coral,
        'processing' => burgundy,
        _ => const Color(0xFFB57616),
      };

  @override
  Widget build(BuildContext context) {
    final out = payout.amount < 0;
    return Container(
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
              color: (out ? coral : authCustomerGreen).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              out ? Icons.north_east_rounded : Icons.south_west_rounded,
              size: 18,
              color: out ? coral : authCustomerGreen,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  payout.title,
                  style: const TextStyle(color: ink, fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(payout.when, style: const TextStyle(color: muted, fontSize: 12)),
                if (payout.rejectionReason != null && payout.rejectionReason!.isNotEmpty)
                  Text('Alasan: ${payout.rejectionReason}', style: const TextStyle(color: coral, fontSize: 11)),
                if (payout.transferReference != null && payout.transferReference!.isNotEmpty)
                  Text('Referensi: ${payout.transferReference}', style: const TextStyle(color: muted, fontSize: 11)),
                if (payout.paidAt != null && payout.status == 'paid')
                  Text('Dibayar ${payout.paidAt}', style: const TextStyle(color: muted, fontSize: 11)),
                for (final event in payout.history.take(3))
                  Text(event, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 10)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${out ? '-' : '+'}${formatRupiah(payout.amount.abs())}',
                style: TextStyle(
                  color: out ? ink : authCustomerGreen,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              StatusPill(
                label: _statusLabel(payout.status),
                color: _statusColor(payout.status),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WithdrawSheet extends StatefulWidget {
  const _WithdrawSheet({required this.store, required this.onDone});

  final SellerStore store;
  final ValueChanged<int> onDone;

  @override
  State<_WithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends State<_WithdrawSheet> {
  static const int _minAmount = 50000;
  final TextEditingController _custom = TextEditingController();
  int _amount = 0;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final pending = widget.store.pendingWithdrawal;
    if (pending != null) {
      _amount = pending.amount;
      _custom.text = pending.amount.toString();
    }
  }

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  List<int> get _options {
    final b = widget.store.balance;
    if (b < _minAmount) return const [];
    return {
      for (final v in [50000, 100000, 250000, 500000])
        if (v <= b) v,
      b,
    }.toList();
  }

  void _selectPreset(int value) {
    setState(() {
      _amount = value;
      _custom.text = '$value';
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final pending = widget.store.pendingWithdrawal;
    final parsed = pending?.amount ?? (int.tryParse(_custom.text.trim()) ?? _amount);
    if (pending == null && parsed < _minAmount) {
      setState(() => _error = 'Minimum pencairan adalah ${formatRupiah(_minAmount)}.');
      return;
    }
    if (pending == null && parsed > widget.store.balance) {
      setState(() => _error = 'Jumlah melebihi saldo yang tersedia.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final error = await widget.store.withdraw(parsed);
    if (!mounted) return;
    setState(() => _submitting = false);

    if (error != null) {
      setState(() => _error = error);
      return;
    }
    widget.onDone(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final balance = widget.store.balance;
    final options = _options;
    final canWithdraw = balance >= _minAmount;
    final pending = widget.store.pendingWithdrawal;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        16 + MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).padding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE3D3D0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Cairkan saldo',
            style: TextStyle(color: ink, fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.4),
          ),
          const SizedBox(height: 4),
          Text(
            'Saldo tersedia ${formatRupiah(balance)} • Minimum ${formatRupiah(_minAmount)}',
            style: const TextStyle(color: muted, fontSize: 13),
          ),
          if (pending != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: dustyPink, borderRadius: BorderRadius.circular(14)),
              child: Text(
                'Pencairan ${formatRupiah(pending.amount)} belum mendapat hasil pasti. Ulangi untuk memeriksa hasil dengan operasi yang sama.',
                style: const TextStyle(color: burgundy, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (!canWithdraw && pending == null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: dustyPink,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'Saldo belum mencapai batas minimum pencairan ${formatRupiah(_minAmount)}.',
                style: const TextStyle(color: burgundy, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in options)
                  GestureDetector(
                    onTap: _submitting || pending != null ? null : () => _selectPreset(v),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                      decoration: BoxDecoration(
                        color: _amount == v ? burgundy : Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: _amount == v ? burgundy : const Color(0xFFF0D9D9),
                        ),
                      ),
                      child: Text(
                        v == balance ? 'Semua' : compactRp(v),
                        style: TextStyle(
                          color: _amount == v ? Colors.white : ink,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _custom,
              enabled: !_submitting && pending == null,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                prefixText: 'Rp ',
                labelText: 'Nominal pencairan',
                hintText: 'Minimal 50000',
              ),
              onChanged: (value) {
                setState(() {
                  _amount = int.tryParse(value.trim()) ?? 0;
                  _error = null;
                });
              },
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: const TextStyle(color: coral, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 18),
          AppButton(
            label: pending != null
                ? 'Ulangi pencairan ${formatRupiah(pending.amount)}'
                : _amount <= 0 ? 'Pilih jumlah' : 'Cairkan ${formatRupiah(_amount)}',
            loading: _submitting,
            onPressed: (pending == null && !canWithdraw) || _amount <= 0 || _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}
