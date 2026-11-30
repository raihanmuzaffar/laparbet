import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../core/widgets/reveal.dart';
import '../seller_store.dart';
import 'seller_menu_customization_screen.dart';
import '../widgets/seller_widgets.dart';

/// Tambah atau ubah satu menu. Jika [item] null, layar ini membuat menu baru.
class SellerMenuFormScreen extends StatefulWidget {
  const SellerMenuFormScreen({super.key, required this.store, this.item});

  final SellerStore store;
  final SellerMenuItem? item;

  @override
  State<SellerMenuFormScreen> createState() => _SellerMenuFormScreenState();
}

class _SellerMenuFormScreenState extends State<SellerMenuFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late final _price = TextEditingController(
    text: widget.item == null ? '' : '${widget.item!.price}',
  );
  late final _description = TextEditingController(
    text: widget.item?.description ?? '',
  );

  int? _categoryId;
  String? _pickedImagePath;
  late bool _limitStock = widget.item == null
      ? true
      : widget.item!.stock != null;
  late int _stock = widget.item?.stock ?? 20;
  late bool _available = widget.item?.available ?? true;
  bool _deleting = false;

  bool get _editing => widget.item != null;

  @override
  void initState() {
    super.initState();
    _syncDefaultCategory();
    if (widget.store.categories.isEmpty) {
      widget.store.loadMenu().then((_) {
        if (mounted) {
          setState(_syncDefaultCategory);
        }
      });
    }
  }

  void _syncDefaultCategory() {
    final categories = widget.store.categories;
    if (categories.isEmpty) return;
    if (_categoryId != null && categories.any((c) => c.id == _categoryId)) {
      return;
    }
    final itemCat = widget.item?.categoryId;
    if (itemCat != null && categories.any((c) => c.id == itemCat)) {
      _categoryId = itemCat;
    } else {
      _categoryId = categories.first.id;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked != null && mounted) {
        setState(() => _pickedImagePath = picked.path);
      }
    } catch (_) {
      if (mounted) {
        showAppNotice(context, 'Tidak dapat membuka galeri foto.');
      }
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (widget.store.savingMenu || _deleting) return;
    if (!_formKey.currentState!.validate()) {
      HapticFeedback.lightImpact();
      return;
    }

    final categoryId = _categoryId;
    if (categoryId == null) {
      showAppNotice(context, 'Pilih kategori menu terlebih dahulu.');
      return;
    }

    final name = _name.text.trim();
    final price = int.parse(_price.text.trim());
    final error = await widget.store.saveMenu(
      item: widget.item,
      name: name,
      price: price,
      categoryId: categoryId,
      description: _description.text.trim(),
      stock: _limitStock ? _stock : null,
      available: _available,
      imageFilePath: _pickedImagePath,
    );

    if (!mounted) return;
    if (error != null) {
      showAppNotice(context, error);
      return;
    }

    Navigator.of(context).pop();
    showAppNotice(
      context,
      _editing ? 'Perubahan $name disimpan' : '$name ditambahkan ke menu',
    );
  }

  Future<void> _confirmDelete() async {
    final item = widget.item;
    if (item == null || _deleting || widget.store.savingMenu) return;

    final ok =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: cream,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            title: const Text(
              'Hapus menu ini?',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            content: Text(
              '${item.name} tidak akan tampil lagi di warungmu.',
              style: const TextStyle(color: muted, height: 1.4),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                style: TextButton.styleFrom(foregroundColor: coral),
                child: const Text(
                  'Hapus',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ) ??
        false;

    if (!ok || !mounted) return;
    setState(() => _deleting = true);
    final error = await widget.store.deleteMenu(item);
    if (!mounted) return;
    setState(() => _deleting = false);

    if (error != null) {
      showAppNotice(context, error);
      return;
    }
    Navigator.of(context).pop();
    showAppNotice(context, '${item.name} berhasil dihapus.');
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8, left: 2),
    child: Text(
      text,
      style: const TextStyle(
        color: ink,
        fontSize: 13.5,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  Widget _photoPreview(String categoryName) {
    final fallback = DishThumb(
      category: categoryName,
      seed: widget.item?.id ?? 1,
      size: 76,
    );

    if (_pickedImagePath != null) {
      return Image.file(
        File(_pickedImagePath!),
        width: 76,
        height: 76,
        fit: BoxFit.cover,
      );
    }

    return SizedBox.square(
      dimension: 76,
      child: AppImage(url: widget.item?.imageUrl, fallback: fallback),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final categories = widget.store.categories;
        final selectedCategoryName =
            categories
                .where((c) => c.id == _categoryId)
                .map((c) => c.name)
                .firstOrNull ??
            widget.item?.category ??
            'Makanan';
        final busy = widget.store.savingMenu || _deleting;

        return Scaffold(
          backgroundColor: cream,
          appBar: CustomerAppBar(
            title: _editing ? 'Ubah menu' : 'Tambah menu',
            actions: _editing
                ? [
                    IconButton(
                      tooltip: 'Hapus menu',
                      onPressed: busy ? null : _confirmDelete,
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: coral,
                      ),
                    ),
                  ]
                : null,
          ),
          body: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                Reveal(
                  child: GestureDetector(
                    onTap: busy ? null : _pickPhoto,
                    child: Container(
                      height: 132,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: const Color(0xFFEBCFCB)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: _photoPreview(selectedCategoryName),
                          ),
                          const SizedBox(width: 16),
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Foto menu',
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _pickedImagePath != null
                                    ? 'Foto baru dipilih • ketuk untuk ganti'
                                    : widget.item?.imageUrl != null
                                    ? 'Ketuk untuk mengganti foto'
                                    : 'Ketuk untuk memilih foto (maks 5 MB)',
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Reveal(
                  delay: const Duration(milliseconds: 60),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label('Nama menu'),
                      TextFormField(
                        controller: _name,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          hintText: 'Contoh: Nasi goreng spesial',
                        ),
                        validator: (v) => (v == null || v.trim().length < 2)
                            ? 'Isi nama menu minimal 2 huruf.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      _label('Harga'),
                      TextFormField(
                        controller: _price,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          prefixText: 'Rp ',
                          hintText: '15000',
                        ),
                        validator: (v) {
                          final n = int.tryParse((v ?? '').trim());
                          if (n == null || n <= 0) {
                            return 'Isi harga dengan angka lebih dari 0.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      _label('Deskripsi singkat'),
                      TextFormField(
                        controller: _description,
                        maxLines: 3,
                        maxLength: 500,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          hintText: 'Bahan, rasa, atau ukuran porsi',
                        ),
                      ),
                      if (_editing && widget.store.restaurantId != null) ...[
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: busy
                              ? null
                              : () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        SellerMenuCustomizationScreen(
                                          restaurantId:
                                              widget.store.restaurantId!,
                                          menuId: widget.item!.id,
                                          menuName: widget.item!.name,
                                        ),
                                  ),
                                ),
                          icon: const Icon(Icons.tune_rounded),
                          label: const Text('Atur varian dan topping'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Reveal(
                  delay: const Duration(milliseconds: 120),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label('Kategori'),
                      if (categories.isEmpty)
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Kategori belum dimuat.',
                                style: TextStyle(color: muted, fontSize: 13),
                              ),
                            ),
                            TextButton(
                              onPressed: widget.store.loadMenu,
                              child: const Text('Muat ulang'),
                            ),
                          ],
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final c in categories)
                              GestureDetector(
                                onTap: () => setState(() => _categoryId = c.id),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _categoryId == c.id
                                        ? burgundy
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: _categoryId == c.id
                                          ? burgundy
                                          : const Color(0xFFF0D9D9),
                                    ),
                                  ),
                                  child: Text(
                                    c.name,
                                    style: TextStyle(
                                      color: _categoryId == c.id
                                          ? Colors.white
                                          : ink,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      const SizedBox(height: 22),
                      SettingGroup(
                        children: [
                          SettingRow(
                            icon: Icons.inventory_2_outlined,
                            title: 'Batasi stok',
                            subtitle: _limitStock
                                ? 'Menu otomatis habis saat stok 0'
                                : 'Menu bisa dipesan tanpa batas',
                            trailing: SellerSwitch(
                              value: _limitStock,
                              semanticLabel: 'Batasi stok',
                              onChanged: (v) => setState(() => _limitStock = v),
                            ),
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 240),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topCenter,
                            child: _limitStock
                                ? Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 12,
                                    ),
                                    decoration: const BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(color: sellerBorder),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Expanded(
                                          child: Text(
                                            'Jumlah stok',
                                            style: TextStyle(
                                              color: ink,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        QtyStepper(
                                          value: _stock,
                                          min: 0,
                                          max: 999,
                                          onChanged: (v) =>
                                              setState(() => _stock = v),
                                        ),
                                      ],
                                    ),
                                  )
                                : const SizedBox(width: double.infinity),
                          ),
                          SettingRow(
                            icon: Icons.visibility_outlined,
                            title: 'Tampilkan di menu',
                            subtitle: 'Matikan untuk menyembunyikan sementara',
                            last: true,
                            trailing: SellerSwitch(
                              value: _available,
                              semanticLabel: 'Tampilkan di menu',
                              onChanged: (v) => setState(() => _available = v),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: sellerBorder)),
              ),
              child: AppButton(
                label: _editing ? 'Simpan perubahan' : 'Simpan menu',
                loading: busy,
                onPressed: busy ? null : _save,
              ),
            ),
          ),
        );
      },
    );
  }
}
