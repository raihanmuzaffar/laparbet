import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/reveal.dart';
import '../seller_store.dart';
import '../widgets/seller_widgets.dart';

class SellerHoursScreen extends StatefulWidget {
  const SellerHoursScreen({super.key, required this.store});

  final SellerStore store;

  @override
  State<SellerHoursScreen> createState() => _SellerHoursScreenState();
}

class _SellerHoursScreenState extends State<SellerHoursScreen> {
  late final List<OpeningHour> _hours = [for (final h in widget.store.hours) h.copy()];

  Future<void> _pick(OpeningHour hour, bool start) async {
    final current = start ? hour.from : hour.to;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
      helpText: start ? 'Jam buka ${hour.day}' : 'Jam tutup ${hour.day}',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    final minutes = picked.hour * 60 + picked.minute;
    setState(() {
      if (start) {
        hour.from = minutes;
        if (hour.to <= hour.from) hour.to = (hour.from + 60).clamp(0, 24 * 60 - 1).toInt();
      } else {
        if (minutes <= hour.from) {
          showAppNotice(context, 'Jam tutup harus setelah jam buka.');
          return;
        }
        hour.to = minutes;
      }
    });
  }

  void _copyToAll() {
    final base = _hours.first;
    setState(() {
      for (final h in _hours.skip(1)) {
        h.open = base.open;
        h.from = base.from;
        h.to = base.to;
      }
    });
    showAppNotice(context, 'Jam hari Senin diterapkan ke semua hari.');
  }

  Future<void> _save() async {
    if (widget.store.savingSettings) return;
    final error = await widget.store.applyHours(_hours);
    if (!mounted) return;
    if (error != null) {
      showAppNotice(context, error);
      return;
    }
    Navigator.of(context).pop();
    showAppNotice(context, 'Jam operasional disimpan.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: const CustomerAppBar(title: 'Jam operasional'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          const Text(
            'Di luar jam ini, warungmu tidak menerima pesanan baru.',
            style: TextStyle(color: muted, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 16),
          Reveal(
            child: SettingGroup(
              children: [
                for (var i = 0; i < _hours.length; i++)
                  _HourRow(
                    hour: _hours[i],
                    last: i == _hours.length - 1,
                    onToggle: (v) => setState(() => _hours[i].open = v),
                    onPickStart: () => _pick(_hours[i], true),
                    onPickEnd: () => _pick(_hours[i], false),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _copyToAll,
              icon: const Icon(Icons.copy_all_rounded, size: 18),
              label: const Text('Samakan semua hari dengan Senin'),
              style: TextButton.styleFrom(
                foregroundColor: burgundy,
                textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) => SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: sellerBorder)),
            ),
            child: AppButton(
              label: 'Simpan jam operasional',
              loading: widget.store.savingSettings,
              onPressed: widget.store.savingSettings ? null : _save,
            ),
          ),
        ),
      ),
    );
  }
}

class _HourRow extends StatelessWidget {
  const _HourRow({
    required this.hour,
    required this.last,
    required this.onToggle,
    required this.onPickStart,
    required this.onPickEnd,
  });

  final OpeningHour hour;
  final bool last;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;

  Widget _time(String text, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: dustyPink,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            text,
            style: const TextStyle(color: burgundy, fontSize: 13, fontWeight: FontWeight.w800),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: sellerBorder)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 70,
            child: Text(
              hour.day,
              style: TextStyle(
                color: hour.open ? ink : muted,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: hour.open
                  ? Row(
                      key: const ValueKey('open'),
                      children: [
                        _time(OpeningHour.clock(hour.from), onPickStart),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text('sampai', style: TextStyle(color: muted, fontSize: 12)),
                        ),
                        _time(OpeningHour.clock(hour.to), onPickEnd),
                      ],
                    )
                  : const Align(
                      key: ValueKey('closed'),
                      alignment: Alignment.centerLeft,
                      child: Text('Tutup', style: TextStyle(color: muted, fontSize: 13)),
                    ),
            ),
          ),
          SellerSwitch(
            value: hour.open,
            semanticLabel: 'Buka hari ${hour.day}',
            onChanged: onToggle,
          ),
        ],
      ),
    );
  }
}
