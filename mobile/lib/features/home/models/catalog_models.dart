import '../../../core/utils/format.dart';
import '../../../services/api_client.dart';

class Stall {
  const Stall({
    required this.id,
    required this.name,
    required this.isOpen,
    required this.menuCount,
    this.slug,
    this.description,
    this.address,
    this.logoUrl,
    this.coverUrl,
    this.city,
    this.phone,
  });

  final int id;
  final String name;
  final bool isOpen;
  final int menuCount;
  final String? slug;
  final String? description;
  final String? address;
  final String? logoUrl;
  final String? coverUrl;
  final String? city;
  final String? phone;

  factory Stall.fromJson(Map<String, dynamic> json) {
    return Stall(
      id: toInt(json['id']),
      name: json['name']?.toString() ?? 'Warung',
      isOpen: json['is_open'] == true || json['is_open'] == 1,
      menuCount: toInt(json['available_menu_items_count']),
      slug: json['slug']?.toString(),
      description: json['description']?.toString(),
      address: json['address']?.toString(),
      logoUrl: ApiClient.storageUrl(json['logo_path']?.toString()),
      coverUrl: ApiClient.storageUrl(json['cover_image_path']?.toString()),
      city: json['city']?.toString(),
      phone: json['phone']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'is_open': isOpen,
    'available_menu_items_count': menuCount,
    'slug': slug,
    'description': description,
    'address': address,
    'logo_path': logoUrl,
    'cover_image_path': coverUrl,
    'city': city,
    'phone': phone,
  };
}

class Dish {
  const Dish({
    required this.id,
    required this.name,
    required this.price,
    required this.stallName,
    required this.stallOpen,
    required this.stallId,
    this.imageUrl,
    this.description,
    this.prepMinutes,
    this.category,
    this.categoryId,
  });

  final int id;
  final String name;
  final int price;
  final String stallName;
  final bool stallOpen;
  final int stallId;
  final String? imageUrl;
  final String? description;
  final int? prepMinutes;
  final String? category;
  final int? categoryId;

  factory Dish.fromJson(Map<String, dynamic> json, Stall stall) {
    final category = json['category'];
    final prep = toInt(json['preparation_time_minutes']);

    return Dish(
      id: toInt(json['id']),
      name: json['name']?.toString() ?? 'Menu',
      price: toInt(json['price']),
      stallName: stall.name,
      stallOpen: stall.isOpen,
      stallId: stall.id,
      imageUrl: ApiClient.storageUrl(json['image_path']?.toString()),
      description: json['description']?.toString(),
      prepMinutes: prep > 0 ? prep : null,
      category: category is Map ? category['name']?.toString() : null,
      categoryId: category is Map ? toInt(category['id']) : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'price': price,
    'stall_name': stallName,
    'stall_open': stallOpen,
    'stall_id': stallId,
    'image_path': imageUrl,
    'description': description,
    'preparation_time_minutes': prepMinutes,
    'category': category,
    'category_id': categoryId,
  };

  factory Dish.fromSnapshot(Map<String, dynamic> json) {
    return Dish(
      id: toInt(json['id']),
      name: json['name']?.toString() ?? 'Menu',
      price: toInt(json['price']),
      stallName: json['stall_name']?.toString() ?? 'Warung',
      stallOpen: json['stall_open'] == true,
      stallId: toInt(json['stall_id']),
      imageUrl: json['image_path']?.toString(),
      description: json['description']?.toString(),
      prepMinutes: json['preparation_time_minutes'] == null
          ? null
          : toInt(json['preparation_time_minutes']),
      category: json['category']?.toString(),
      categoryId: json['category_id'] == null
          ? null
          : toInt(json['category_id']),
    );
  }
}

class MenuCategory {
  const MenuCategory({required this.id, required this.name, this.slug});

  final int id;
  final String name;
  final String? slug;

  factory MenuCategory.fromJson(Map<String, dynamic> json) {
    return MenuCategory(
      id: toInt(json['id']),
      name: json['name']?.toString() ?? 'Kategori',
      slug: json['slug']?.toString(),
    );
  }
}
