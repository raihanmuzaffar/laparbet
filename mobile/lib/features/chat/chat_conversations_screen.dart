import 'dart:async';
import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../services/api_client.dart';
import 'chat_screen.dart';

class ChatConversationsScreen extends StatefulWidget {
  const ChatConversationsScreen({super.key});
  @override
  State<ChatConversationsScreen> createState() => _ChatConversationsScreenState();
}

class _ChatConversationsScreenState extends State<ChatConversationsScreen> {
  final _scroll = ScrollController();
  final List<Map<String, dynamic>> _rows = [];
  bool _loading = true, _loadingMore = false;
  String? _error;
  int _page = 1, _lastPage = 1;
  Timer? _refreshTimer;

  @override
  void initState() { super.initState(); _load(); _scroll.addListener(_onScroll); _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) => _refreshQuietly()); }
  @override
  void dispose() { _refreshTimer?.cancel(); _scroll.dispose(); super.dispose(); }
  void _onScroll() { if (_scroll.position.extentAfter < 240) _loadMore(); }

  Future<void> _load({bool refresh = false}) async {
    if (_loadingMore) return;
    setState(() { _loading = !refresh; _error = null; if (refresh) { _page = 1; _lastPage = 1; } });
    try {
      final response = await ApiClient.instance.chatConversations(page: 1);
      final payload = response['data'];
      final rows = payload is Map && payload['data'] is List ? (payload['data'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() { _rows..clear()..addAll(rows); _lastPage = (payload is Map ? int.tryParse('${payload['last_page']}') : null) ?? 1; _page = 1; _loading = false; });
    } catch (e) { if (mounted) setState(() { _error = e.toString(); _loading = false; }); }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _page >= _lastPage) return;
    setState(() => _loadingMore = true);
    try {
      final next = _page + 1;
      final response = await ApiClient.instance.chatConversations(page: next);
      final payload = response['data'];
      final rows = payload is Map && payload['data'] is List ? (payload['data'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() { for (final row in rows) { if (!_rows.any((e) => e['room_id'] == row['room_id'])) _rows.add(row); } _page = next; _loadingMore = false; });
    } catch (_) { if (mounted) setState(() => _loadingMore = false); }
  }

  Future<void> _refreshQuietly() async {
    if (!mounted || _loading || _loadingMore) return;
    try {
      final response = await ApiClient.instance.chatConversations(page: 1);
      final payload = response['data'];
      final rows = payload is Map && payload['data'] is List ? (payload['data'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
      if (mounted) {
        setState(() {
          final current = List<Map<String, dynamic>>.from(_rows);
          _rows
            ..clear()
            ..addAll(rows)
            ..addAll(current.where((old) => !rows.any((fresh) => fresh['room_id'] == old['room_id'])));
        });
      }
    } catch (_) { /* Keep current previews visible while offline. */ }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: cream,
    appBar: AppBar(title: const Text('Percakapan'), backgroundColor: cream, foregroundColor: ink),
    body: _loading ? const Center(child: CircularProgressIndicator()) : _error != null
      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.wifi_off, size: 42, color: muted), const SizedBox(height: 12), Text(_error!, textAlign: TextAlign.center), TextButton(onPressed: () => _load(refresh: true), child: const Text('Coba lagi'))])))
      : RefreshIndicator(onRefresh: () => _load(refresh: true), child: _rows.isEmpty ? ListView(children: const [SizedBox(height: 150), Icon(Icons.forum_outlined, size: 52, color: muted), SizedBox(height: 12), Center(child: Text('Belum ada percakapan'))]) : ListView.separated(controller: _scroll, itemCount: _rows.length + (_loadingMore ? 1 : 0), separatorBuilder: (_, _) => const Divider(height: 1, indent: 76), itemBuilder: (context, index) {
          if (index == _rows.length) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
          final row = _rows[index]; final order = row['order'] is Map ? Map<String, dynamic>.from(row['order'] as Map) : <String, dynamic>{};
          final person = row['counterpart'] is Map ? Map<String, dynamic>.from(row['counterpart'] as Map) : <String, dynamic>{};
          final last = row['last_message'] is Map ? Map<String, dynamic>.from(row['last_message'] as Map) : <String, dynamic>{};
          final unread = int.tryParse('${row['unread_count']}') ?? 0;
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            leading: CircleAvatar(backgroundColor: burgundy.withValues(alpha: .1), child: Text((person['name']?.toString().isNotEmpty == true ? person['name'].toString()[0] : 'L').toUpperCase(), style: const TextStyle(color: burgundy, fontWeight: FontWeight.w800))),
            title: Text(person['name']?.toString() ?? 'Percakapan pesanan', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, color: ink)),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${order['number'] ?? 'Pesanan'} · ${order['status'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: muted)), Text(last['body']?.toString() ?? 'Belum ada pesan', maxLines: 1, overflow: TextOverflow.ellipsis)]),
            trailing: unread > 0 ? CircleAvatar(radius: 13, backgroundColor: burgundy, child: Text('$unread', style: const TextStyle(color: Colors.white, fontSize: 11))) : const Icon(Icons.chevron_right, color: muted),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(orderId: int.parse('${row['order_id']}'), orderLabel: order['number']?.toString() ?? 'Pesanan'))).then((_) => _load(refresh: true)),
          );
        })),
  );
}
