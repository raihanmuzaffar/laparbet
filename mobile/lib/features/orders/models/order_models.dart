import '../../../core/utils/format.dart';
import '../../../services/api_client.dart';

class OrderItemLine {
  const OrderItemLine({
    required this.id,
    required this.menuItemId,
    required this.name,
    required this.unitPrice,
    required this.quantity,
    required this.subtotal,
    this.imageUrl,
    this.notes,
  });

  final int id;
  final int menuItemId;
  final String name;
  final int unitPrice;
  final int quantity;
  final int subtotal;
  final String? imageUrl;
  final String? notes;

  factory OrderItemLine.fromJson(Map<String, dynamic> json) {
    return OrderItemLine(
      id: toInt(json['id']),
      menuItemId: toInt(json['menu_item_id']),
      name: json['menu_name']?.toString() ?? 'Menu',
      unitPrice: toInt(json['unit_price']),
      quantity: toInt(json['quantity']),
      subtotal: toInt(json['subtotal']),
      imageUrl: ApiClient.storageUrl(json['menu_image_path']?.toString()),
      notes: json['notes']?.toString(),
    );
  }
}

class OrderRecord {
  const OrderRecord({
    required this.id,
    required this.number,
    required this.status,
    required this.deliveryMethod,
    required this.restaurantId,
    required this.restaurantName,
    required this.subtotal,
    required this.deliveryFee,
    required this.serviceFee,
    required this.discount,
    required this.total,
    required this.items,
    this.restaurantLogoUrl,
    this.recipientName,
    this.recipientPhone,
    this.address,
    this.notes,
    this.createdAt,
    this.proofAssignmentId,
    this.proofUploadedAt,
  });

  final int id;
  final String number;
  final String status;
  final String deliveryMethod;
  final int restaurantId;
  final String restaurantName;
  final String? restaurantLogoUrl;
  final String? recipientName;
  final String? recipientPhone;
  final String? address;
  final String? notes;
  final int subtotal;
  final int deliveryFee;
  final int serviceFee;
  final int discount;
  final int total;
  final DateTime? createdAt;
  final int? proofAssignmentId;
  final DateTime? proofUploadedAt;
  final List<OrderItemLine> items;

  bool get isActive => const {
    'pending',
    'confirmed',
    'preparing',
    'ready_for_pickup',
    'picked_up',
    'on_the_way',
  }.contains(status);

  bool get isPickup => deliveryMethod == 'pickup';

  String get deliveryLabel => switch (deliveryMethod) {
    'pickup' => 'Ambil sendiri',
    'restaurant_delivery' => 'Diantar warung',
    'platform_courier' => 'Kurir LAPARBET',
    _ => deliveryMethod,
  };

  String get statusLabel => switch (status) {
    'pending' => 'Menunggu konfirmasi',
    'confirmed' => 'Dikonfirmasi warung',
    'preparing' => 'Sedang disiapkan',
    'ready_for_pickup' =>
      deliveryMethod == 'restaurant_delivery' ? 'Siap diantar' : 'Siap diambil',
    'picked_up' => 'Sudah diambil',
    'on_the_way' => 'Sedang diantar',
    'delivered' => 'Selesai',
    'cancelled' => 'Dibatalkan',
    'rejected' => 'Ditolak warung',
    _ => status,
  };

  factory OrderRecord.fromJson(Map<String, dynamic> json) {
    final restaurant = json['restaurant'];
    final rows = json['items'];
    final items = rows is List
        ? rows
              .whereType<Map>()
              .map(
                (row) => OrderItemLine.fromJson(Map<String, dynamic>.from(row)),
              )
              .toList()
        : <OrderItemLine>[];
    final proofs = json['delivery_proofs'];
    final proof = proofs is List && proofs.whereType<Map>().isNotEmpty
        ? Map<String, dynamic>.from(proofs.whereType<Map>().first)
        : null;

    return OrderRecord(
      id: toInt(json['id']),
      number: json['order_number']?.toString() ?? '-',
      status: json['status']?.toString() ?? 'pending',
      deliveryMethod: json['delivery_method']?.toString() ?? 'pickup',
      restaurantId: restaurant is Map ? toInt(restaurant['id']) : 0,
      restaurantName: restaurant is Map
          ? restaurant['name']?.toString() ?? 'Warung'
          : 'Warung',
      restaurantLogoUrl: restaurant is Map
          ? ApiClient.storageUrl(restaurant['logo_path']?.toString())
          : null,
      recipientName: json['recipient_name']?.toString(),
      recipientPhone: json['recipient_phone']?.toString(),
      address: json['delivery_address']?.toString(),
      notes: json['notes']?.toString(),
      subtotal: toInt(json['subtotal']),
      deliveryFee: toInt(json['delivery_fee']),
      serviceFee: toInt(json['service_fee']),
      discount: toInt(json['discount']),
      total: toInt(json['total']),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      proofAssignmentId: proof == null
          ? null
          : toInt(proof['delivery_assignment_id']),
      proofUploadedAt: proof == null
          ? null
          : DateTime.tryParse(proof['uploaded_at']?.toString() ?? ''),
      items: items,
    );
  }
}
