import 'dart:async';
import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/customer_ui.dart';
import '../../../services/api_client.dart';
import '../../orders/screens/order_detail_screen.dart';
import '../../chat/chat_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, this.onOrderNotification, this.onPayoutNotification});

  final VoidCallback? onOrderNotification;
  final VoidCallback? onPayoutNotification;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class NotificationIconButton extends StatefulWidget {
  const NotificationIconButton({super.key, required this.onPressed});
  final VoidCallback onPressed;
  @override
  State<NotificationIconButton> createState() => _NotificationIconButtonState();
}

class _NotificationIconButtonState extends State<NotificationIconButton> {
  late Future<Map<String, dynamic>> _count;
  @override
  void initState() { super.initState(); _count = ApiClient.instance.notifications(); }
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(future: _count, builder: (context, snapshot) {
    final count = (snapshot.data?['unread_count'] as num?)?.toInt() ?? 0;
    return IconButton(onPressed: widget.onPressed, tooltip: 'Notifikasi', icon: Stack(clipBehavior: Clip.none, children: [const Icon(Icons.notifications_none_rounded, color: burgundy), if (count > 0) Positioned(right: -7, top: -5, child: CircleAvatar(radius: 8, backgroundColor: coral, child: Text(count > 9 ? '9+' : '$count', style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w800))))]));
  });
}

class _NotificationsScreenState extends State<NotificationsScreen> with WidgetsBindingObserver {
  bool _loading = true;
  bool _markingAll = false;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  int _unreadCount = 0;
  int _page = 1;
  int _lastPage = 1;
  bool _loadingMore = false;
  Timer? _poller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _startPolling();
  }

  @override
  void dispose() { _poller?.cancel(); WidgetsBinding.instance.removeObserver(this); super.dispose(); }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) { _poll(); _startPolling(); } else { _poller?.cancel(); _poller = null; }
  }

  void _startPolling() { _poller?.cancel(); _poller = Timer.periodic(const Duration(seconds: 45), (_) => _poll()); }

  Future<void> _poll() async {
    try {
      final result = await ApiClient.instance.notifications(page: 1);
      if (!mounted) return;
      setState(() {
        _items = List<Map<String, dynamic>>.from(result['notifications'] as List);
        _unreadCount = (result['unread_count'] as num?)?.toInt() ?? 0;
        _page = 1;
        _lastPage = (result['last_page'] as num?)?.toInt() ?? 1;
      });
    } catch (_) {}
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await ApiClient.instance.notifications(page: 1);
      if (!mounted) return;
      setState(() {
        _items = List<Map<String, dynamic>>.from(
          result['notifications'] as List,
        );
        _unreadCount = result['unread_count'] as int;
        _page = 1;
        _lastPage = (result['last_page'] as num?)?.toInt() ?? 1;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _page >= _lastPage) return;
    setState(() => _loadingMore = true);
    try {
      final result = await ApiClient.instance.notifications(page: _page + 1);
      if (!mounted) return;
      setState(() {
        _items.addAll(List<Map<String, dynamic>>.from(result['notifications'] as List));
        _page = (result['current_page'] as num?)?.toInt() ?? _page + 1;
        _lastPage = (result['last_page'] as num?)?.toInt() ?? _lastPage;
        _loadingMore = false;
      });
    } catch (_) { if (mounted) setState(() => _loadingMore = false); }
  }

  Future<void> _openNotification(Map<String, dynamic> item) async {
    await _markRead(item);
    if (!mounted) return;
    final data = item['data'] is Map ? Map<String, dynamic>.from(item['data'] as Map) : <String, dynamic>{};
    final type = data['resource_type']?.toString();
    final id = int.tryParse(data['resource_id']?.toString() ?? '');
    final notificationType = data['type']?.toString() ?? '';
    if (notificationType.startsWith('payout_') && widget.onPayoutNotification != null) {
      Navigator.of(context).pop();
      widget.onPayoutNotification!();
      return;
    }
    if (type == 'chat' && id != null) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(orderId: id, orderLabel: 'Chat pesanan #$id')));
      return;
    }
    if (type == 'order' && id != null) {
      final onOrder = widget.onOrderNotification;
      if (onOrder != null) {
        Navigator.of(context).pop();
        onOrder();
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      try {
        final user = await ApiClient.instance.me();
        if (!mounted) return;
        final roles = user['roles_list'];
        if (roles is List && roles.contains('restaurant')) {
          messenger.showSnackBar(const SnackBar(content: Text('Pesanan tersedia pada tab Pesanan Seller.')));
        } else if (roles is List && roles.contains('courier')) {
          messenger.showSnackBar(const SnackBar(content: Text('Tugas tersedia pada halaman kurir.')));
        } else {
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OrderDetailScreen(orderId: id)));
        }
      } catch (_) {
        if (mounted) messenger.showSnackBar(const SnackBar(content: Text('Notifikasi ditandai dibaca.')));
      }
    }
  }

  Future<void> _markRead(Map<String, dynamic> item) async {
    if (item['read_at'] != null) return;
    final id = item['id']?.toString();
    if (id == null || id.isEmpty) return;

    try {
      await ApiClient.instance.markNotificationRead(id);
      if (!mounted) return;
      setState(() {
        item['read_at'] = DateTime.now().toIso8601String();
        if (_unreadCount > 0) _unreadCount--;
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _markAllRead() async {
    if (_unreadCount == 0 || _markingAll) return;
    setState(() => _markingAll = true);

    try {
      await ApiClient.instance.markAllNotificationsRead();
      if (!mounted) return;
      setState(() {
        for (final item in _items) {
          item['read_at'] ??= DateTime.now().toIso8601String();
        }
        _unreadCount = 0;
        _markingAll = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _markingAll = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  String _dateLabel(dynamic value) {
    if (value == null) return '';
    final date = DateTime.tryParse(value.toString())?.toLocal();
    if (date == null) return '';
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month/${date.year} • $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: Column(
        children: [
          RootHeader(
            title: 'Notifikasi',
            subtitle: _unreadCount == 0
                ? 'Semua sudah terbaca'
                : '$_unreadCount notifikasi belum dibaca',
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: burgundy),
                  )
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _load,
                            child: const Text('Coba lagi'),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    color: burgundy,
                    child: _items.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 110),
                              Icon(
                                Icons.notifications_none_rounded,
                                size: 48,
                                color: muted,
                              ),
                              SizedBox(height: 12),
                              Center(
                                child: Text(
                                  'Belum ada notifikasi',
                                  style: TextStyle(color: muted),
                                ),
                              ),
                            ],
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                            children: [
                              if (_unreadCount > 0)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: _markingAll
                                        ? null
                                        : _markAllRead,
                                    child: Text(
                                      _markingAll
                                          ? 'Memproses...'
                                          : 'Tandai semua dibaca',
                                      style: const TextStyle(
                                        color: burgundy,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ..._items.map(_notificationTile),
                              if (_page < _lastPage)
                                Center(child: TextButton(onPressed: _loadingMore ? null : _loadMore, child: Text(_loadingMore ? 'Memuat...' : 'Muat notifikasi lainnya'))),
                            ],
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _notificationTile(Map<String, dynamic> item) {
    final data = item['data'] is Map
        ? Map<String, dynamic>.from(item['data'] as Map)
        : <String, dynamic>{};
    final unread = item['read_at'] == null;
    final title = data['title']?.toString() ?? 'Notifikasi LAPARBET';
    final message = data['message']?.toString() ?? '';
    final date = _dateLabel(item['created_at']);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: unread ? const Color(0xFFFFF8F5) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openNotification(item),
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: unread
                    ? const Color(0xFFE8C8BF)
                    : const Color(0xFFF2E6E2),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: dustyPink,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.notifications_active_outlined,
                    color: burgundy,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (message.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          message,
                          style: const TextStyle(
                            color: muted,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ],
                      if (data['rejection_reason'] != null &&
                          data['rejection_reason'].toString().isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Text(
                          'Alasan: ${data['rejection_reason']}',
                          style: const TextStyle(
                            color: coral,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ],
                      if (date.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          date,
                          style: const TextStyle(color: muted, fontSize: 10.5),
                        ),
                      ],
                    ],
                  ),
                ),
                if (unread)
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(top: 5, left: 8),
                    decoration: const BoxDecoration(
                      color: coral,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
