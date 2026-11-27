import '../../../core/utils/format.dart';
import '../../../services/api_client.dart';

class Stall {
  const Stall({
    required this.id,
    required this.name,
    required this.isOpen,
    required this.menuCount,
    this.logoUrl,
    this.city,
  });

  final int id;
  final String name;
  final bool isOpen;
  final int menuCount;
  final String? logoUrl;
  final String? city;

  factory Stall.fromJson(Map<String, dynamic> json) {
    return Stall(
      id: toInt(json['id']),
      name: json['name']?.toString() ?? 'Warung',
      isOpen: json['is_open'] == true || json['is_open'] == 1,
      menuCount: toInt(json['available_menu_items_count']),
      logoUrl: ApiClient.storageUrl(json['logo_path']?.toString()),
      city: json['city']?.toString(),
    );
  }
}

class Dish {
  const Dish({
    required this.id,
    required this.name,
    required this.price,
    required this.stallName,
    required this.stallOpen,
    this.imageUrl,
    this.prepMinutes,
    this.category,
  });

  final int id;
  final String name;
  final int price;
  final String stallName;
  final bool stallOpen;
  final String? imageUrl;
  final int? prepMinutes;
  final String? category;

  factory Dish.fromJson(Map<String, dynamic> json, Stall stall) {
    final category = json['category'];
    final prep = toInt(json['preparation_time_minutes']);

    return Dish(
      id: toInt(json['id']),
      name: json['name']?.toString() ?? 'Menu',
      price: toInt(json['price']),
      stallName: stall.name,
      stallOpen: stall.isOpen,
      imageUrl: ApiClient.storageUrl(json['image_path']?.toString()),
      prepMinutes: prep > 0 ? prep : null,
      category: category is Map ? category['name']?.toString() : null,
    );
  }
}
