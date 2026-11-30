import '../../../core/utils/format.dart';
import '../../../services/api_client.dart';

class CartLine {
  const CartLine({
    required this.id,
    required this.menuItemId,
    required this.name,
    required this.unitPrice,
    required this.quantity,
    required this.subtotal,
    this.imageUrl,
    this.notes,
    this.category,
    this.customizationSnapshot = const [],
  });

  final int id;
  final int menuItemId;
  final String name;
  final int unitPrice;
  final int quantity;
  final int subtotal;
  final String? imageUrl;
  final String? notes;
  final String? category;
  final List<Map<String, dynamic>> customizationSnapshot;

  factory CartLine.fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    return CartLine(
      id: toInt(json['id']),
      menuItemId: toInt(json['menu_item_id']),
      name: json['name']?.toString() ?? 'Menu',
      unitPrice: toInt(json['unit_price']),
      quantity: toInt(json['quantity']),
      subtotal: toInt(json['subtotal']),
      imageUrl: ApiClient.storageUrl(json['image_path']?.toString()),
      notes: json['notes']?.toString(),
      category: category is Map ? category['name']?.toString() : null,
      customizationSnapshot:
          (json['customization_snapshot'] as List? ?? const [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(),
    );
  }
}

class CartGroup {
  const CartGroup({
    required this.id,
    required this.restaurantId,
    required this.restaurantName,
    required this.restaurantOpen,
    required this.items,
    required this.totalItems,
    required this.subtotal,
    this.restaurantLatitude,
    this.restaurantLongitude,
  });

  final int id;
  final int restaurantId;
  final String restaurantName;
  final bool restaurantOpen;
  final List<CartLine> items;
  final int totalItems;
  final int subtotal;
  final double? restaurantLatitude;
  final double? restaurantLongitude;

  factory CartGroup.fromJson(Map<String, dynamic> json) {
    final restaurant = json['restaurant'];
    final rows = json['items'];
    final items = rows is List
        ? rows
              .whereType<Map>()
              .map((row) => CartLine.fromJson(Map<String, dynamic>.from(row)))
              .toList()
        : <CartLine>[];

    return CartGroup(
      id: toInt(json['id']),
      restaurantId: restaurant is Map ? toInt(restaurant['id']) : 0,
      restaurantName: restaurant is Map
          ? restaurant['name']?.toString() ?? 'Warung'
          : 'Warung',
      restaurantOpen: restaurant is Map && restaurant['is_open'] == true,
      items: items,
      totalItems: toInt(json['total_items']),
      subtotal: toInt(json['subtotal']),
      restaurantLatitude: restaurant is Map
          ? _double(restaurant['latitude'])
          : null,
      restaurantLongitude: restaurant is Map
          ? _double(restaurant['longitude'])
          : null,
    );
  }

  static double? _double(Object? value) => value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '');
}
