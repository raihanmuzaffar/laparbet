import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../services/api_client.dart';

class SellerMenuCustomizationScreen extends StatefulWidget {
  const SellerMenuCustomizationScreen({
    super.key,
    required this.restaurantId,
    required this.menuId,
    required this.menuName,
  });
  final int restaurantId;
  final int menuId;
  final String menuName;
  @override
  State<SellerMenuCustomizationScreen> createState() =>
      _SellerMenuCustomizationScreenState();
}

class _SellerMenuCustomizationScreenState
    extends State<SellerMenuCustomizationScreen> {
  final List<_GroupDraft> _groups = [];
  bool _loading = true, _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final group in _groups) {
      group.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final menu = await ApiClient.instance.sellerMenuItem(
        restaurantId: widget.restaurantId,
        menuItemId: widget.menuId,
      );
      final groups = (menu['customization_groups'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (group) => _GroupDraft.fromJson(Map<String, dynamic>.from(group)),
          )
          .toList();
      if (mounted) {
        setState(() {
          _groups
            ..clear()
            ..addAll(groups);
          _loading = false;
          _error = null;
        });
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    if (_saving ||
        _groups.any(
          (group) =>
              group.name.text.trim().isEmpty ||
              group.options.isEmpty ||
              int.tryParse(group.max.text) == null,
        )) {
      return;
    }
    setState(() => _saving = true);
    try {
      await ApiClient.instance.updateSellerMenuCustomizations(
        restaurantId: widget.restaurantId,
        menuItemId: widget.menuId,
        groups: _groups.map((group) => group.toJson()).toList(),
      );
      if (mounted) {
        showAppNotice(context, 'Pilihan menu berhasil disimpan.');
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (error) {
      if (mounted) showAppNotice(context, error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: cream,
    appBar: CustomerAppBar(title: 'Pilihan · ${widget.menuName}'),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!),
                TextButton(onPressed: _load, child: const Text('Coba lagi')),
              ],
            ),
          )
        : ListView(
            padding: const EdgeInsets.all(18),
            children: [
              const Text(
                'Atur varian, level pedas, atau topping. Harga tambahan dihitung ulang server saat checkout.',
                style: TextStyle(color: muted),
              ),
              const SizedBox(height: 14),
              for (var gi = 0; gi < _groups.length; gi++)
                _groupCard(gi, _groups[gi]),
              OutlinedButton.icon(
                onPressed: () => setState(() => _groups.add(_GroupDraft())),
                icon: const Icon(Icons.add),
                label: const Text('Tambah grup pilihan'),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const CircularProgressIndicator()
                    : const Text('Simpan pilihan'),
              ),
            ],
          ),
  );

  Widget _groupCard(int index, _GroupDraft group) => Card(
    color: Colors.white,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: group.name,
                  decoration: const InputDecoration(
                    labelText: 'Nama grup (contoh: Topping)',
                  ),
                ),
              ),
              IconButton(
                onPressed: () => setState(() {
                  _groups.removeAt(index).dispose();
                }),
                icon: const Icon(Icons.delete_outline, color: coral),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: group.max,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Maks. pilihan'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Wajib'),
                  value: group.required,
                  onChanged: (value) => setState(() => group.required = value),
                ),
              ),
            ],
          ),
          for (final option in group.options)
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: option.name,
                    decoration: const InputDecoration(
                      labelText: 'Nama pilihan',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: option.price,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Harga +Rp'),
                  ),
                ),
                Switch(
                  value: option.available,
                  onChanged: (value) =>
                      setState(() => option.available = value),
                ),
              ],
            ),
          TextButton.icon(
            onPressed: () => setState(() => group.options.add(_OptionDraft())),
            icon: const Icon(Icons.add),
            label: const Text('Tambah opsi'),
          ),
        ],
      ),
    ),
  );
}

class _GroupDraft {
  _GroupDraft({
    this.id,
    String name = '',
    this.required = false,
    String max = '1',
    List<_OptionDraft>? options,
  }) : name = TextEditingController(text: name),
       max = TextEditingController(text: max),
       options = options ?? [];
  final int? id;
  final TextEditingController name, max;
  bool required;
  final List<_OptionDraft> options;
  factory _GroupDraft.fromJson(Map<String, dynamic> json) => _GroupDraft(
    id: (json['id'] as num?)?.toInt(),
    name: json['name']?.toString() ?? '',
    required: json['is_required'] == true,
    max: '${json['max_selections'] ?? 1}',
    options: (json['options'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => _OptionDraft.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name.text.trim(),
    'is_required': required,
    'min_selections': required ? 1 : 0,
    'max_selections': int.tryParse(max.text) ?? 1,
    'options': options.map((option) => option.toJson()).toList(),
  };
  void dispose() {
    name.dispose();
    max.dispose();
    for (final option in options) {
      option.dispose();
    }
  }
}

class _OptionDraft {
  _OptionDraft({
    this.id,
    String name = '',
    String price = '0',
    this.available = true,
  }) : name = TextEditingController(text: name),
       price = TextEditingController(text: price);
  final int? id;
  final TextEditingController name, price;
  bool available;
  factory _OptionDraft.fromJson(Map<String, dynamic> json) => _OptionDraft(
    id: (json['id'] as num?)?.toInt(),
    name: json['name']?.toString() ?? '',
    price: '${json['price'] ?? 0}',
    available: json['is_available'] != false,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name.text.trim(),
    'price': int.tryParse(price.text) ?? 0,
    'is_available': available,
  };
  void dispose() {
    name.dispose();
    price.dispose();
  }
}
