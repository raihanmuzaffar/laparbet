import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/utils/format.dart';
import '../../services/api_client.dart';
import 'seller_controller.dart';

class PendingWithdrawal {
  const PendingWithdrawal({required this.restaurantId, required this.amount, required this.key});

  final int restaurantId;
  final int amount;
  final String key;

  Map<String, dynamic> toJson() => {'restaurant_id': restaurantId, 'amount': amount, 'key': key};

  static PendingWithdrawal? fromJson(String? raw) {
    if (raw == null) return null;
    try {
      final value = jsonDecode(raw);
      if (value is! Map || value['restaurant_id'] is! num || value['amount'] is! num || value['key'] is! String) return null;
      return PendingWithdrawal(
        restaurantId: (value['restaurant_id'] as num).toInt(),
        amount: (value['amount'] as num).toInt(),
        key: value['key'] as String,
      );
    } catch (_) {
      return null;
    }
  }
}

abstract interface class WithdrawalStorage {
  Future<String?> read(int restaurantId);
  Future<void> write(int restaurantId, String value);
  Future<void> delete(int restaurantId);
}

class SecureWithdrawalStorage implements WithdrawalStorage {
  SecureWithdrawalStorage([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  String _key(int id) => 'laparbet_pending_withdrawal_$id';
  @override
  Future<String?> read(int restaurantId) => _storage.read(key: _key(restaurantId));
  @override
  Future<void> write(int restaurantId, String value) => _storage.write(key: _key(restaurantId), value: value);
  @override
  Future<void> delete(int restaurantId) => _storage.delete(key: _key(restaurantId));
}

abstract interface class WithdrawalApi {
  Future<Map<String, dynamic>> request(int restaurantId, int amount, String key);
}

class ApiWithdrawalApi implements WithdrawalApi {
  @override
  Future<Map<String, dynamic>> request(int restaurantId, int amount, String key) =>
      ApiClient.instance.requestSellerPayout(restaurantId: restaurantId, amount: amount, idempotencyKey: key);
}

String _newWithdrawalKey() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

class MenuCategoryOption {
  const MenuCategoryOption({required this.id, required this.name});

  factory MenuCategoryOption.fromJson(Map<String, dynamic> json) {
    return MenuCategoryOption(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? 'Lainnya',
    );
  }

  final int id;
  final String name;
}

class SellerMenuItem {
  const SellerMenuItem({
    required this.id,
    required this.name,
    required this.price,
    required this.categoryId,
    required this.category,
    this.description = '',
    this.imagePath,
    this.stock,
    this.available = true,
    this.sold = 0,
  });

  factory SellerMenuItem.fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    return SellerMenuItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? 'Menu',
      price: (json['price'] as num?)?.toInt() ?? 0,
      categoryId: (json['menu_category_id'] as num?)?.toInt() ?? 0,
      category: category is Map ? category['name']?.toString() ?? 'Lainnya' : 'Lainnya',
      description: json['description']?.toString() ?? '',
      imagePath: json['image_path']?.toString(),
      stock: (json['stock'] as num?)?.toInt(),
      available: json['is_available'] != false,
      sold: (json['sold_count'] as num?)?.toInt() ?? 0,
    );
  }

  final int id;
  final String name;
  final int price;
  final int categoryId;
  final String category;
  final String description;
  final String? imagePath;

  /// null berarti stok tidak dibatasi.
  final int? stock;
  final bool available;
  final int sold;

  String? get imageUrl => ApiClient.storageUrl(imagePath);

  bool get soldOut => stock != null && stock! <= 0;
}

class OpeningHour {
  OpeningHour(this.day, {this.open = true, this.from = 8 * 60, this.to = 21 * 60});

  factory OpeningHour.fromJson(Map<String, dynamic> json) {
    return OpeningHour(
      json['day']?.toString() ?? 'Senin',
      open: json['open'] != false,
      from: (json['from'] as num?)?.toInt() ?? 8 * 60,
      to: (json['to'] as num?)?.toInt() ?? 21 * 60,
    );
  }

  final String day;
  bool open;
  int from; // menit sejak 00.00
  int to;

  OpeningHour copy() => OpeningHour(day, open: open, from: from, to: to);

  Map<String, dynamic> toJson() => {
        'day': day,
        'open': open,
        'from': from,
        'to': to,
      };

  static String clock(int minutes) {
    final h = (minutes ~/ 60).toString().padLeft(2, '0');
    final m = (minutes % 60).toString().padLeft(2, '0');
    return '$h.$m';
  }

  String get label => open ? '${clock(from)} - ${clock(to)}' : 'Tutup';
}

class Review {
  Review({
    required this.id,
    required this.name,
    required this.stars,
    required this.text,
    required this.when,
    this.reply,
  });

  factory Review.fromJson(Map<String, dynamic> json) {
    final user = json['user'];
    return Review(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: user is Map ? user['name']?.toString() ?? 'Pelanggan' : 'Pelanggan',
      stars: (json['rating'] as num?)?.toInt() ?? 0,
      text: json['comment']?.toString() ?? '',
      when: _relative(json['created_at']),
      reply: json['reply']?.toString(),
    );
  }

  final int id;
  final String name;
  final int stars;
  final String text;
  final String when;
  String? reply;
}

class Payout {
  const Payout(this.id, this.title, this.when, this.amount, this.status, {this.rejectionReason, this.transferReference, this.paidAt, this.history = const []});

  final int id;
  final String title;
  final String when;
  final int amount; // negatif = pencairan
  final String status;
  final String? rejectionReason;
  final String? transferReference;
  final String? paidAt;
  final List<String> history;
}

String _relative(Object? raw) {
  final date = raw == null ? null : DateTime.tryParse(raw.toString());
  if (date == null) return '-';
  final diff = DateTime.now().difference(date.toLocal());
  if (diff.inMinutes < 1) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  return '${diff.inDays} hari lalu';
}

const _defaultDays = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

/// Data penjual yang dimuat dan disimpan melalui API Laravel.
class SellerStore extends ChangeNotifier {
  SellerStore(this.controller, {WithdrawalStorage? withdrawalStorage, WithdrawalApi? withdrawalApi, this.earningsReloader})
      : _withdrawalStorage = withdrawalStorage ?? SecureWithdrawalStorage(),
        _withdrawalApi = withdrawalApi ?? ApiWithdrawalApi() {
    controller.addListener(_onControllerChanged);
  }

  final SellerController controller;
  final WithdrawalStorage _withdrawalStorage;
  final WithdrawalApi _withdrawalApi;
  final Future<void> Function()? earningsReloader;
  PendingWithdrawal? pendingWithdrawal;
  bool withdrawalLoading = false;
  String? withdrawalStorageError;
  Future<void> _restoration = Future<void>.value();

  int? _restaurantId;

  bool menuLoading = false;
  String? menuError;

  bool reviewsLoading = false;
  String? reviewsError;

  bool earningsLoading = false;
  String? earningsError;

  bool savingSettings = false;
  bool savingMenu = false;

  List<MenuCategoryOption> categories = [];
  List<SellerMenuItem> menu = [];
  List<Review> reviews = [];
  Map<String, dynamic> reviewSummary = {};

  int balance = 0;
  int gross = 0;
  int withdrawn = 0;
  int paidWithdrawn = 0;
  int pendingWithdrawn = 0;
  int processingWithdrawn = 0;
  int rejectedWithdrawn = 0;
  int eligibleMidtransGross = 0;
  int codGross = 0;
  int minimumPayout = 50000;
  bool balanceReviewRequired = false;
  int balanceDeficit = 0;
  String? restaurantStatus;
  int completedOrders = 0;
  List<int> weekValues = const [0, 0, 0, 0, 0, 0, 0];
  List<String> weekLabels = const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
  List<int> monthValues = const [0, 0, 0, 0];
  List<String> monthLabels = const ['Mgg 1', 'Mgg 2', 'Mgg 3', 'Mgg 4'];
  List<Payout> payouts = [];

  bool storeOpen = false;
  bool autoAccept = false;
  bool acceptPickup = true;
  int prepMinutes = 20;
  String? logoPath;

  final List<OpeningHour> hours = [
    for (final day in _defaultDays) OpeningHour(day),
  ];

  int? get restaurantId => _restaurantId;

  @visibleForTesting
  void setRestaurantIdForTest(int? id) {
    _restaurantId = id;
  }

  @visibleForTesting
  Future<void> restorePendingWithdrawalForTest() async {
    final id = _restaurantId;
    if (id != null) _restoration = _restorePendingWithdrawal(id);
    await _restoration;
  }

  int get availableCount => menu.where((m) => m.available && !m.soldOut).length;

  double get averageRating {
    final value = reviewSummary['average'];
    if (value is num) return value.toDouble();
    if (reviews.isEmpty) return 0;
    return reviews.fold<int>(0, (s, r) => s + r.stars) / reviews.length;
  }

  int get reviewCount {
    final value = reviewSummary['total'];
    return value is num ? value.toInt() : reviews.length;
  }

  int get unansweredReviews => reviews.where((r) => r.reply == null || r.reply!.isEmpty).length;

  List<SellerMenuItem> get bestSellers {
    final list = [...menu]..sort((a, b) => b.sold.compareTo(a.sold));
    return list.take(4).toList();
  }

  List<int> ratingCounts() {
    final counts = reviewSummary['counts'];
    if (counts is Map) {
      return [
        for (var star = 5; star >= 1; star--)
          (counts['$star'] as num?)?.toInt() ?? 0,
      ];
    }
    return [
      for (var star = 5; star >= 1; star--)
        reviews.where((r) => r.stars == star).length,
    ];
  }

  void _onControllerChanged() {
    final id = controller.restaurantId;
    final restaurant = controller.restaurant;
    if (id == null || restaurant == null) {
      if (_restaurantId != null) {
        _restaurantId = null;
        menu = [];
        reviews = [];
        reviewSummary = {};
        payouts = [];
        balance = 0;
        gross = 0;
        withdrawn = 0;
        paidWithdrawn = 0;
        pendingWithdrawn = 0;
        processingWithdrawn = 0;
        rejectedWithdrawn = 0;
        eligibleMidtransGross = 0;
        codGross = 0;
        minimumPayout = 50000;
        balanceReviewRequired = false;
        balanceDeficit = 0;
        restaurantStatus = null;
        completedOrders = 0;
        notifyListeners();
      }
      return;
    }

    _applyRestaurant(restaurant);
    if (id != _restaurantId) {
      _restaurantId = id;
      _restoration = _restorePendingWithdrawal(id);
      load();
    } else {
      notifyListeners();
    }
  }

  Future<void> _restorePendingWithdrawal(int restaurantId) async {
    try {
      final raw = await _withdrawalStorage.read(restaurantId);
      final operation = PendingWithdrawal.fromJson(raw);
      if (raw != null &&
          (operation == null || operation.restaurantId != restaurantId)) {
        throw const FormatException('Data pencairan tertunda tidak valid.');
      }
      pendingWithdrawal = operation;
      withdrawalStorageError = null;
    } catch (_) {
      pendingWithdrawal = null;
      withdrawalStorageError = 'Tidak dapat memeriksa pencairan sebelumnya. Coba lagi sebelum membuat pencairan baru.';
    }
    notifyListeners();
  }

  void _applyRestaurant(Map<String, dynamic> restaurant) {
    storeOpen = restaurant['is_open'] == true;
    autoAccept = restaurant['auto_accept_orders'] == true;
    acceptPickup = restaurant['accept_pickup'] != false;
    prepMinutes = (restaurant['prep_time_minutes'] as num?)?.toInt() ?? 20;
    logoPath = restaurant['logo_path']?.toString();

    for (var i = 0; i < _defaultDays.length; i++) {
      hours[i] = OpeningHour(_defaultDays[i]);
    }

    final rawHours = restaurant['opening_hours'];
    if (rawHours is List && rawHours.isNotEmpty) {
      final parsed = <OpeningHour>[
        for (final item in rawHours.whereType<Map>())
          OpeningHour.fromJson(Map<String, dynamic>.from(item)),
      ];
      for (var i = 0; i < parsed.length; i++) {
        final h = parsed[i];
        final matchIndex = _defaultDays.indexWhere(
          (d) => d.toLowerCase() == h.day.toLowerCase(),
        );
        if (matchIndex >= 0) {
          hours[matchIndex] = h;
        } else if (i < hours.length) {
          hours[i] = h;
        }
      }
    }
  }

  Future<void> load() async {
    await Future.wait([
      loadMenu(),
      loadReviews(),
      loadEarnings(),
    ]);
  }

  Future<void> loadMenu() async {
    final id = _restaurantId;
    if (id == null) return;

    menuLoading = true;
    menuError = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        ApiClient.instance.sellerMenuItems(id),
        ApiClient.instance.menuCategories(),
      ]);

      menu = results[0].map(SellerMenuItem.fromJson).toList();
      categories = results[1].map(MenuCategoryOption.fromJson).toList();
      menuError = null;
    } on ApiException catch (e) {
      menuError = e.message;
    } catch (_) {
      menuError = 'Tidak dapat memuat menu. Periksa koneksi lalu coba lagi.';
    } finally {
      menuLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadReviews() async {
    final id = _restaurantId;
    if (id == null) return;

    reviewsLoading = true;
    reviewsError = null;
    notifyListeners();

    try {
      final data = await ApiClient.instance.sellerReviews(id);
      reviews = (data['reviews'] as List)
          .whereType<Map>()
          .map((row) => Review.fromJson(Map<String, dynamic>.from(row)))
          .toList();
      reviewSummary = Map<String, dynamic>.from(data['summary'] as Map? ?? const {});
      reviewsError = null;
    } on ApiException catch (e) {
      reviewsError = e.message;
    } catch (_) {
      reviewsError = 'Tidak dapat memuat ulasan. Periksa koneksi lalu coba lagi.';
    } finally {
      reviewsLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadEarnings() async {
    final id = _restaurantId;
    if (id == null) return;

    earningsLoading = true;
    earningsError = null;
    notifyListeners();

    try {
      final data = await ApiClient.instance.sellerEarnings(id);
      balance = (data['available_balance'] as num?)?.toInt() ?? 0;
      gross = (data['gross'] as num?)?.toInt() ?? 0;
      withdrawn = (data['withdrawn'] as num?)?.toInt() ?? 0;
      paidWithdrawn = (data['paid_withdrawn'] as num?)?.toInt() ?? 0;
      pendingWithdrawn = (data['pending_withdrawn'] as num?)?.toInt() ?? 0;
      processingWithdrawn = (data['processing_withdrawn'] as num?)?.toInt() ?? 0;
      rejectedWithdrawn = (data['rejected_withdrawn'] as num?)?.toInt() ?? 0;
      eligibleMidtransGross = (data['eligible_midtrans_gross'] as num?)?.toInt() ?? 0;
      codGross = (data['cod_gross'] as num?)?.toInt() ?? 0;
      minimumPayout = (data['minimum_payout'] as num?)?.toInt() ?? 50000;
      balanceReviewRequired = data['balance_review_required'] == true;
      balanceDeficit = (data['balance_deficit'] as num?)?.toInt() ?? 0;
      restaurantStatus = data['restaurant_status']?.toString();
      completedOrders = (data['completed_orders'] as num?)?.toInt() ?? 0;

      final week = data['week'];
      if (week is Map) {
        weekLabels = (week['labels'] as List? ?? const []).map((e) => e.toString()).toList();
        weekValues = (week['values'] as List? ?? const []).map((e) => (e as num).toInt()).toList();
      }

      final month = data['month'];
      if (month is Map) {
        monthLabels = (month['labels'] as List? ?? const []).map((e) => e.toString()).toList();
        monthValues = (month['values'] as List? ?? const []).map((e) => (e as num).toInt()).toList();
      }

      payouts = (data['payouts'] as List? ?? const [])
          .whereType<Map>()
          .map((row) {
            final map = Map<String, dynamic>.from(row);
            final amount = (map['amount'] as num?)?.toInt() ?? 0;
            return Payout(
              (map['id'] as num?)?.toInt() ?? 0,
              'Pencairan saldo',
              _relative(map['requested_at']),
              -amount,
              map['status']?.toString() ?? 'pending',
              rejectionReason: map['rejection_reason']?.toString(),
              transferReference: map['transfer_reference']?.toString(),
              paidAt: map['processed_at']?.toString(),
              history: (map['audit_logs'] as List? ?? const []).whereType<Map>().map((log) => '${log['created_at'] ?? ''}: ${log['status_before'] ?? 'dibuat'} → ${log['status_after'] ?? ''}${log['note'] == null ? '' : ' — ${log['note']}'}').toList(),
            );
          })
          .toList();
      earningsError = null;
    } on ApiException catch (e) {
      earningsError = e.message;
    } catch (_) {
      earningsError = 'Tidak dapat memuat pendapatan. Periksa koneksi lalu coba lagi.';
    } finally {
      earningsLoading = false;
      notifyListeners();
    }
  }

  Future<String?> _updateSettings(Map<String, dynamic> details) async {
    final id = _restaurantId;
    if (id == null) return 'Pilih warung terlebih dahulu.';
    if (savingSettings) return 'Tunggu proses sebelumnya selesai.';

    savingSettings = true;
    notifyListeners();

    try {
      final restaurant = await ApiClient.instance.sellerUpdateRestaurant(
        restaurantId: id,
        details: details,
      );
      controller.replaceRestaurant(restaurant);
      _applyRestaurant(restaurant);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Tidak dapat menyimpan pengaturan. Periksa koneksi lalu coba lagi.';
    } finally {
      savingSettings = false;
      notifyListeners();
    }
  }

  Future<String?> setOpen(bool value) async {
    final error = await _updateSettings({'is_open': value});
    if (error == null) {
      storeOpen = value;
      notifyListeners();
    }
    return error;
  }

  Future<String?> setAutoAccept(bool value) async {
    final error = await _updateSettings({'auto_accept_orders': value});
    if (error == null) {
      autoAccept = value;
      notifyListeners();
    }
    return error;
  }

  Future<String?> setAcceptPickup(bool value) async {
    final error = await _updateSettings({'accept_pickup': value});
    if (error == null) {
      acceptPickup = value;
      notifyListeners();
    }
    return error;
  }

  Future<String?> setPrep(int value) async {
    final minutes = value.clamp(5, 180).toInt();
    final error = await _updateSettings({'prep_time_minutes': minutes});
    if (error == null) {
      prepMinutes = minutes;
      notifyListeners();
    }
    return error;
  }

  Future<String?> applyHours(List<OpeningHour> value) async {
    final error = await _updateSettings({
      'opening_hours': [for (final hour in value) hour.toJson()],
    });
    if (error == null) {
      for (var i = 0; i < hours.length; i++) {
        hours[i] = value[i].copy();
      }
      notifyListeners();
    }
    return error;
  }

  Future<String?> updateProfile(
    Map<String, dynamic> details, {
    String? logoFilePath,
    String? coverFilePath,
  }) async {
    final id = _restaurantId;
    if (id == null) return 'Pilih warung terlebih dahulu.';
    if (savingSettings) return 'Tunggu proses sebelumnya selesai.';

    savingSettings = true;
    notifyListeners();

    try {
      final restaurant = await ApiClient.instance.sellerUpdateRestaurant(
        restaurantId: id,
        details: details,
        logoPath: logoFilePath,
        coverPath: coverFilePath,
      );
      controller.replaceRestaurant(restaurant);
      _applyRestaurant(restaurant);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Tidak dapat menyimpan profil toko. Periksa koneksi lalu coba lagi.';
    } finally {
      savingSettings = false;
      notifyListeners();
    }
  }

  Future<String?> saveMenu({
    SellerMenuItem? item,
    required String name,
    required int price,
    required int categoryId,
    required String description,
    required int? stock,
    required bool available,
    String? imageFilePath,
  }) async {
    final id = _restaurantId;
    if (id == null) return 'Pilih warung terlebih dahulu.';
    if (savingMenu) return 'Tunggu proses sebelumnya selesai.';

    savingMenu = true;
    notifyListeners();

    final details = {
      'menu_category_id': categoryId,
      'name': name,
      'price': price,
      'description': description,
      'stock': stock,
      'is_available': available,
    };

    try {
      if (item == null) {
        await ApiClient.instance.createSellerMenuItem(
          restaurantId: id,
          details: details,
          imagePath: imageFilePath,
        );
      } else {
        await ApiClient.instance.updateSellerMenuItem(
          restaurantId: id,
          menuItemId: item.id,
          details: details,
          imagePath: imageFilePath,
        );
      }

      await loadMenu();
      await (earningsReloader ?? loadEarnings)();
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Tidak dapat menyimpan menu. Periksa koneksi lalu coba lagi.';
    } finally {
      savingMenu = false;
      notifyListeners();
    }
  }

  Future<String?> toggleAvailable(SellerMenuItem item, bool value) async {
    final id = _restaurantId;
    if (id == null) return 'Pilih warung terlebih dahulu.';

    try {
      await ApiClient.instance.updateSellerMenuItem(
        restaurantId: id,
        menuItemId: item.id,
        details: {'is_available': value},
      );
      await loadMenu();
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Tidak dapat mengubah ketersediaan menu.';
    }
  }

  Future<String?> deleteMenu(SellerMenuItem item) async {
    final id = _restaurantId;
    if (id == null) return 'Pilih warung terlebih dahulu.';

    try {
      await ApiClient.instance.deleteSellerMenuItem(
        restaurantId: id,
        menuItemId: item.id,
      );
      await loadMenu();
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Tidak dapat menghapus menu.';
    }
  }

  Future<String?> reply(Review review, String text) async {
    final id = _restaurantId;
    if (id == null) return 'Pilih warung terlebih dahulu.';
    if (text.trim().isEmpty) return 'Tulis balasan terlebih dahulu.';

    try {
      await ApiClient.instance.replySellerReview(
        restaurantId: id,
        reviewId: review.id,
        reply: text.trim(),
      );
      await loadReviews();
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Tidak dapat mengirim balasan.';
    }
  }

  Future<String?> withdraw(int amount) async {
    final id = _restaurantId;
    if (id == null) return 'Pilih warung terlebih dahulu.';
    await _restoration;
    if (withdrawalStorageError != null) return withdrawalStorageError;
    if (withdrawalLoading) return 'Tunggu proses pencairan sebelumnya selesai.';
    final pending = pendingWithdrawal;
    if (pending != null) {
      if (pending.amount != amount) {
        return 'Pencairan Rp ${pending.amount} masih menunggu kepastian. Ulangi nominal yang sama terlebih dahulu.';
      }
      return retryPendingWithdrawal();
    }
    if (restaurantStatus != null && restaurantStatus != 'active') {
      return 'Pengajuan pencairan ditahan sampai admin meninjau status warung.';
    }
    if (amount <= 0 || amount > balance) return 'Jumlah pencairan tidak valid.';
    if (amount < minimumPayout) {
      return 'Minimum pencairan adalah ${formatRupiah(minimumPayout)}.';
    }

    final operation = PendingWithdrawal(restaurantId: id, amount: amount, key: _newWithdrawalKey());
    try {
      await _withdrawalStorage.write(id, jsonEncode(operation.toJson()));
    } catch (_) {
      return 'Pencairan belum dikirim karena operasi tidak dapat disimpan dengan aman.';
    }
    pendingWithdrawal = operation;
    notifyListeners();
    return _sendPendingWithdrawal(operation);
  }

  Future<String?> retryPendingWithdrawal() async {
    await _restoration;
    final operation = pendingWithdrawal;
    if (operation == null) return 'Tidak ada pencairan yang perlu diulang.';
    if (_restaurantId != operation.restaurantId) return 'Pilih warung yang memiliki pencairan tertunda.';
    if (withdrawalLoading) return 'Tunggu proses pencairan sebelumnya selesai.';
    return _sendPendingWithdrawal(operation);
  }

  Future<String?> _sendPendingWithdrawal(PendingWithdrawal operation) async {
    withdrawalLoading = true;
    notifyListeners();
    try {
      await _withdrawalApi.request(operation.restaurantId, operation.amount, operation.key);
      // Any successful response, including an idempotent replay, confirms this operation.
      await _withdrawalStorage.delete(operation.restaurantId);
      pendingWithdrawal = null;
      withdrawalStorageError = null;
      await loadEarnings();
      return null;
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        return 'Konflik pencairan (409). Operasi tertunda dipertahankan; hubungi dukungan sebelum tindakan berikutnya.';
      }
      if (e.statusCode == 422) {
        return 'Server menolak validasi pencairan (422). Operasi dipertahankan untuk pemeriksaan; jangan ubah nominal.';
      }
      return 'Hasil pencairan belum diketahui. Periksa koneksi lalu ulangi operasi yang sama.';
    } catch (_) {
      return 'Hasil pencairan belum diketahui. Periksa koneksi lalu ulangi operasi yang sama.';
    } finally {
      withdrawalLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    controller.removeListener(_onControllerChanged);
    super.dispose();
  }
}
