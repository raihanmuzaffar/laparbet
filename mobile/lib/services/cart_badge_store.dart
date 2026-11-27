import 'package:flutter/foundation.dart';

import 'api_client.dart';

class CartBadgeStore extends ChangeNotifier {
  CartBadgeStore._();

  static final CartBadgeStore instance = CartBadgeStore._();

  int _count = 0;
  int get count => _count;

  Future<void> refresh() async {
    try {
      final next = await ApiClient.instance.cartItemCount();
      if (next != _count) {
        _count = next;
        notifyListeners();
      }
    } catch (_) {
      // Badge bersifat tambahan; kegagalan jaringan tidak mengubah layar.
    }
  }

  void reset() {
    if (_count == 0) return;
    _count = 0;
    notifyListeners();
  }
}
