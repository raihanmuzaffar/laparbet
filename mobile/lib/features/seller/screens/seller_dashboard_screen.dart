import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_notice.dart';
import '../seller_controller.dart';
import '../seller_store.dart';
import '../widgets/seller_widgets.dart';
import 'seller_earnings_tab.dart';
import 'seller_home_tab.dart';
import 'seller_menu_tab.dart';
import 'seller_order_sheet.dart';
import 'seller_orders_tab.dart';
import 'seller_store_tab.dart';
import '../../chat/chat_conversations_screen.dart';

/// Kerangka halaman penjual: lima tab dengan navigasi bawah. Nama kelas dan
/// parameter [onLogout] tidak berubah, jadi AuthGate tetap memakainya sama.
class SellerDashboardScreen extends StatefulWidget {
  const SellerDashboardScreen({super.key, required this.onLogout});

  final VoidCallback onLogout;

  @override
  State<SellerDashboardScreen> createState() => _SellerDashboardScreenState();
}

class _SellerDashboardScreenState extends State<SellerDashboardScreen> {
  late final SellerController _controller = SellerController();
  late final SellerStore _store = SellerStore(_controller);
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _controller.loadRestaurants();
  }

  @override
  void dispose() {
    _store.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _go(int index) {
    if (index == _index) return;
    setState(() => _index = index);
  }

  Future<bool> _runAction(Map<String, dynamic> order, String action) async {
    String? reason;
    if (action == 'reject') {
      reason = await showRejectOrderDialog(context, order);
      if (reason == null || !mounted) return false;
    }

    final result = await _controller.changeStatus(
      order,
      action,
      reason: reason,
    );
    if (!mounted) return result.ok;
    showAppNotice(context, result.message);

    if (result.ok) {
      if (action == 'reject') {
        _store.loadMenu();
      } else if (action == 'pickup-complete' || action == 'delivery-complete') {
        _store.loadEarnings();
        _store.loadMenu();
      }
    }
    return result.ok;
  }

  void _open(Map<String, dynamic> order) {
    showSellerOrderSheet(
      context,
      controller: _controller,
      order: order,
      onAction: _runAction,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: IndexedStack(
        index: _index,
        children: [
          SellerHomeTab(
            controller: _controller,
            store: _store,
            onOpenOrder: _open,
            onAction: _runAction,
            onSeeOrders: () => _go(1),
            onSeeEarnings: () => _go(3),
          ),
          SellerOrdersTab(
            controller: _controller,
            onOpenOrder: _open,
            onAction: _runAction,
          ),
          SellerMenuTab(store: _store),
          SellerEarningsTab(store: _store),
          SellerStoreTab(
            controller: _controller,
            store: _store,
            onLogout: widget.onLogout,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.small(
        heroTag: 'seller-chat-inbox',
        tooltip: 'Percakapan',
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ChatConversationsScreen())),
        child: const Icon(Icons.forum_outlined),
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => SellerNavBar(
          selectedIndex: _index,
          pendingOrders: _controller.pendingCount,
          onSelected: _go,
        ),
      ),
    );
  }
}
