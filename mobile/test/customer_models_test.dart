import 'package:flutter_test/flutter_test.dart';
import 'package:laparbet/core/utils/format.dart';
import 'package:laparbet/features/cart/models/cart_models.dart';
import 'package:laparbet/features/home/models/catalog_models.dart';
import 'package:laparbet/features/orders/models/order_models.dart';

void main() {
  test('formatRupiah adds thousand separators', () {
    expect(formatRupiah(0), 'Rp 0');
    expect(formatRupiah(25000), 'Rp 25.000');
    expect(formatRupiah(1250000), 'Rp 1.250.000');
  });

  test('order status mapping and active flag', () {
    final order = OrderRecord.fromJson({
      'id': 9,
      'order_number': 'LB-9',
      'status': 'on_the_way',
      'delivery_method': 'restaurant_delivery',
      'restaurant': {'id': 2, 'name': 'Warung Nasi'},
      'subtotal': 30000,
      'delivery_fee': 0,
      'service_fee': 0,
      'discount': 0,
      'total': 30000,
      'items': [
        {
          'id': 1,
          'menu_item_id': 4,
          'menu_name': 'Nasi Goreng',
          'unit_price': 15000,
          'quantity': 2,
          'subtotal': 30000,
        },
      ],
    });

    expect(order.isActive, isTrue);
    expect(order.statusLabel, 'Sedang diantar');
    expect(order.items.single.name, 'Nasi Goreng');
    expect(order.total, 30000);
  });

  test('cart group parses restaurant and items', () {
    final cart = CartGroup.fromJson({
      'id': 3,
      'restaurant': {'id': 2, 'name': 'Warung Nasi', 'is_open': true},
      'total_items': 2,
      'subtotal': 30000,
      'items': [
        {
          'id': 8,
          'menu_item_id': 4,
          'name': 'Nasi Goreng',
          'unit_price': 15000,
          'quantity': 2,
          'subtotal': 30000,
        },
      ],
    });

    expect(cart.restaurantName, 'Warung Nasi');
    expect(cart.restaurantOpen, isTrue);
    expect(cart.items.single.quantity, 2);
  });

  test('dish parses category and stall information', () {
    final stall = Stall.fromJson({
      'id': 2,
      'name': 'Warung Nasi',
      'is_open': true,
      'available_menu_items_count': 4,
    });
    final dish = Dish.fromJson({
      'id': 4,
      'name': 'Nasi Goreng',
      'price': 15000,
      'preparation_time_minutes': 12,
      'category': {'id': 1, 'name': 'Makanan'},
    }, stall);

    expect(dish.stallId, 2);
    expect(dish.category, 'Makanan');
    expect(dish.prepMinutes, 12);
  });
}
