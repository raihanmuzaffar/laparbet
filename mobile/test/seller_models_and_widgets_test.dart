import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:laparbet/features/seller/screens/seller_earnings_tab.dart';
import 'package:laparbet/features/seller/screens/seller_orders_tab.dart';
import 'package:laparbet/features/seller/seller_controller.dart';
import 'package:laparbet/features/seller/seller_store.dart';
import 'package:laparbet/features/seller/widgets/seller_widgets.dart';

void main() {
  group('SellerMenuItem.fromJson', () {
    test('parses unlimited, zero, and positive stock plus imageUrl', () {
      final unlimited = SellerMenuItem.fromJson({
        'id': 1,
        'menu_category_id': 2,
        'name': 'Nasi Goreng',
        'price': 25000,
        'stock': null,
        'is_available': true,
        'sold_count': 4,
        'image_path': 'restaurants/1/menus/nasgor.jpg',
        'category': {'id': 2, 'name': 'Makanan'},
      });

      expect(unlimited.stock, isNull);
      expect(unlimited.soldOut, isFalse);
      expect(unlimited.available, isTrue);
      expect(unlimited.sold, 4);
      expect(unlimited.categoryId, 2);
      expect(unlimited.category, 'Makanan');
      expect(
        unlimited.imageUrl,
        'http://10.0.2.2:8000/api/v1/public/media/restaurants/1/menus/nasgor.jpg',
      );

      final outOfStock = SellerMenuItem.fromJson({
        'id': 2,
        'menu_category_id': 2,
        'name': 'Ayam Bakar',
        'price': 30000,
        'stock': 0,
        'is_available': true,
      });
      expect(outOfStock.stock, 0);
      expect(outOfStock.soldOut, isTrue);

      final limited = SellerMenuItem.fromJson({
        'id': 3,
        'menu_category_id': 2,
        'name': 'Es Teh',
        'price': 5000,
        'stock': 12,
        'is_available': false,
      });
      expect(limited.stock, 12);
      expect(limited.soldOut, isFalse);
      expect(limited.available, isFalse);
    });
  });

  group('OpeningHour and Review parsing', () {
    test('parses opening hour and serializes back', () {
      final hour = OpeningHour.fromJson({
        'day': 'Senin',
        'open': true,
        'from': 510,
        'to': 1230,
      });
      expect(hour.label, '08.30 - 20.30');
      expect(hour.toJson(), {
        'day': 'Senin',
        'open': true,
        'from': 510,
        'to': 1230,
      });

      final closed = OpeningHour('Minggu', open: false);
      expect(closed.label, 'Tutup');
    });

    test('parses review with and without reply', () {
      final review = Review.fromJson({
        'id': 11,
        'rating': 5,
        'comment': 'Enak!',
        'reply': 'Terima kasih',
        'user': {'id': 8, 'name': 'Budi'},
      });

      expect(review.id, 11);
      expect(review.name, 'Budi');
      expect(review.stars, 5);
      expect(review.text, 'Enak!');
      expect(review.reply, 'Terima kasih');
    });
  });

  group('SellerController logic', () {
    test('maps order groups, actions, and restaurant replacement', () {
      expect(groupOf('pending'), OrderGroup.fresh);
      expect(groupOf('confirmed'), OrderGroup.processing);
      expect(groupOf('preparing'), OrderGroup.processing);
      expect(groupOf('ready_for_pickup'), OrderGroup.ready);
      expect(groupOf('on_the_way'), OrderGroup.ready);
      expect(groupOf('delivered'), OrderGroup.history);
      expect(groupOf('rejected'), OrderGroup.history);

      expect(
        SellerController.actionsFor({'status': 'pending'}).map((a) => a.action),
        ['reject', 'confirm'],
      );
      expect(
        SellerController.actionsFor({'status': 'confirmed'}).map((a) => a.action),
        ['preparing'],
      );
      expect(
        SellerController.actionsFor({'status': 'preparing'}).map((a) => a.action),
        ['ready'],
      );
      expect(
        SellerController.actionsFor({
          'status': 'ready_for_pickup',
          'delivery_method': 'pickup',
        }).map((a) => a.action),
        ['pickup-complete'],
      );
      expect(
        SellerController.actionsFor({
          'status': 'ready_for_pickup',
          'delivery_method': 'restaurant_delivery',
        }).map((a) => (a.label, a.action)),
        [('Mulai antar', 'start-delivery')],
      );
      expect(
        SellerController.actionsFor({
          'status': 'on_the_way',
          'delivery_method': 'restaurant_delivery',
        }).map((a) => (a.label, a.action)),
        [('Selesai diantar', 'delivery-complete')],
      );
      expect(
        SellerController.actionsFor({
          'status': 'delivered',
          'delivery_method': 'restaurant_delivery',
        }),
        isEmpty,
      );
      expect(
        SellerController.actionsFor({
          'status': 'ready_for_pickup',
          'delivery_method': 'platform_courier',
        }),
        isEmpty,
      );
      expect(
        SellerController.actionsFor({
          'status': 'on_the_way',
          'delivery_method': 'platform_courier',
        }),
        isEmpty,
      );
      expect(
        SellerController.actionsFor({
          'status': 'on_the_way',
          'delivery_method': 'pickup',
        }),
        isEmpty,
      );

      final controller = SellerController();
      controller.restaurants = [
        {'id': 10, 'name': 'Warung Lama', 'status': 'active'},
      ];
      controller.restaurantId = 10;
      controller.replaceRestaurant({
        'id': 10,
        'name': 'Warung Baru',
        'status': 'active',
      });
      expect(controller.restaurantName, 'Warung Baru');
    });
  });

  group('SellerStore withdrawal guards', () {
    test('rejects amounts below the minimum payout', () async {
      final controller = SellerController();
      final store = SellerStore(controller);
      store.setRestaurantIdForTest(1);
      store.balance = 100000;
      store.minimumPayout = 50000;

      expect(await store.withdraw(49999), contains('Minimum'));

      store.dispose();
      controller.dispose();
    });

    test('blocks withdrawal while restaurant is not active', () async {
      final controller = SellerController();
      final store = SellerStore(controller);
      store.setRestaurantIdForTest(1);
      store.balance = 100000;
      store.minimumPayout = 50000;
      store.restaurantStatus = 'suspended';

      expect(await store.withdraw(50000), contains('ditahan'));

      store.dispose();
      controller.dispose();
    });
  });

  group('Seller widgets', () {
    testWidgets('SalesBars renders safely when values are empty or all zero', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SalesBars(values: [], labels: []),
                SalesBars(
                  values: [0, 0, 0, 0],
                  labels: ['Mgg 1', 'Mgg 2', 'Mgg 3', 'Mgg 4'],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum ada data penjualan.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SellerOrdersTab shows loading, error, empty, and order items', (
      tester,
    ) async {
      final controller = SellerController();
      controller.restaurants = [
        {'id': 1, 'name': 'Warung Uji', 'status': 'active'},
      ];
      controller.restaurantId = 1;
      controller.loading = true;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SellerOrdersTab(
              controller: controller,
              onOpenOrder: (_) {},
              onAction: (_, _) async => true,
            ),
          ),
        ),
      );

      // Error state
      controller.loading = false;
      controller.error = 'Koneksi gagal';
      controller.notifyListeners();
      await tester.pump();
      expect(find.text('Pesanan belum bisa dimuat'), findsOneWidget);
      expect(find.text('Koneksi gagal'), findsOneWidget);

      // Empty state
      controller.error = null;
      controller.orders = [];
      controller.notifyListeners();
      await tester.pump();
      expect(find.text('Belum ada pesanan baru'), findsOneWidget);

      // Order item state
      controller.orders = [
        {
          'id': 7,
          'order_number': 'LB-TEST-7',
          'status': 'pending',
          'delivery_method': 'pickup',
          'total': 35000,
          'user': {'id': 2, 'name': 'Siti'},
          'items': [
            {'menu_name': 'Bakso', 'quantity': 2},
          ],
        },
      ];
      controller.notifyListeners();
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('LB-TEST-7'), findsOneWidget);
      expect(find.text('Terima pesanan'), findsOneWidget);
      expect(find.text('Tolak'), findsOneWidget);

      // Restaurant delivery actions in Siap tab
      controller.orders = [
        {
          'id': 8,
          'order_number': 'LB-DEL-8',
          'status': 'ready_for_pickup',
          'delivery_method': 'restaurant_delivery',
          'total': 45000,
          'user': {'id': 3, 'name': 'Ani'},
          'items': [
            {'menu_name': 'Soto', 'quantity': 1},
          ],
        },
        {
          'id': 9,
          'order_number': 'LB-DEL-9',
          'status': 'on_the_way',
          'delivery_method': 'restaurant_delivery',
          'total': 50000,
          'user': {'id': 4, 'name': 'Budi'},
          'items': [
            {'menu_name': 'Rawon', 'quantity': 1},
          ],
        },
      ];
      controller.notifyListeners();
      await tester.tap(find.text('Siap'));
      await tester.pump(const Duration(seconds: 2));

      expect(find.text('LB-DEL-8'), findsOneWidget);
      expect(find.text('Mulai antar'), findsOneWidget);
      expect(find.text('LB-DEL-9'), findsOneWidget);
      expect(find.text('Selesai diantar'), findsOneWidget);
    });

    testWidgets('SellerEarningsTab distinguishes midtrans, cod and payout states', (
      tester,
    ) async {
      final controller = SellerController();
      controller.restaurants = [
        {'id': 1, 'name': 'Warung Uji', 'status': 'active'},
      ];
      controller.restaurantId = 1;
      final store = SellerStore(controller);
      store.setRestaurantIdForTest(1);
      store.gross = 100000;
      store.eligibleMidtransGross = 75000;
      store.codGross = 25000;
      store.paidWithdrawn = 30000;
      store.pendingWithdrawn = 20000;
      store.withdrawn = 50000;
      store.balance = 50000;
      store.completedOrders = 2;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SellerEarningsTab(store: store)),
        ),
      );
      await tester.pump(const Duration(seconds: 2));

      expect(find.text('Omzet Midtrans siap cair'), findsOneWidget);
      expect(find.text('Rp 75.000'), findsOneWidget);
      expect(find.text('Omzet COD (tunai)'), findsOneWidget);
      expect(find.text('Rp 25.000'), findsOneWidget);
      expect(find.text('Sudah dicairkan'), findsOneWidget);
      expect(find.text('Rp 30.000'), findsOneWidget);
      expect(find.text('Menunggu'), findsOneWidget);

      store.dispose();
      controller.dispose();
    });
  });
}
