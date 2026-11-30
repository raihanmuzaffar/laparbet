import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../services/api_client.dart';
import 'chat_realtime_client.dart';
import '../orders/screens/order_detail_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.orderId,
    required this.orderLabel,
  });
  final int orderId;
  final String orderLabel;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final _scroll = ScrollController();
  final _composer = TextEditingController();
  final _focus = FocusNode();
  final List<Map<String, dynamic>> _messages = [];
  late final ChatRealtimeClient _realtime;
  Timer? _poll, _typingStop;
  bool _loading = true,
      _sending = false,
      _loadingOlder = false,
      _nearBottom = true;
  bool _hasOlder = true, _newMessages = false;
  String _roomStatus = 'active';
  String _connection = 'Menyambungkan';
  String? _error, _typingName;
  int? _currentUserId;
  int? _oldestId;
  Map<String, dynamic>? _orderContext;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    _realtime = ChatRealtimeClient(
      orderId: widget.orderId,
      onMessage: _incoming,
      onTyping: _typingReceived,
      onReceipt: _receiptReceived,
      onState: (state) {
        if (mounted) setState(() => _connection = state);
      },
    );
    _loadInitial();
    _realtime.connect();
    _poll = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _refreshLatest(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _typingStop?.cancel();
    _composer.dispose();
    _focus.dispose();
    _scroll.dispose();
    _realtime.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshLatest();
      _realtime.connect();
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    _nearBottom =
        _scroll.position.pixels >= _scroll.position.maxScrollExtent - 100;
    if (_scroll.position.pixels <= 80 && !_loadingOlder && _oldestId != null) {
      _loadOlder();
    }
  }

  Future<void> _loadInitial() async {
    try {
      final user = await ApiClient.instance.me();
      _currentUserId = int.tryParse('${user['id']}');
      final result = await ApiClient.instance.chatMessages(widget.orderId);
      final data = result['data'] as Map;
      final page = data['messages'] as Map;
      _roomStatus = (data['room'] as Map?)?['status']?.toString() ?? 'active';
      _orderContext = data['room'] is Map
          ? Map<String, dynamic>.from(data['room'] as Map)
          : null;
      final rows = (page['data'] as List)
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList()
          .reversed
          .toList();
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(rows);
        _oldestId = rows.isEmpty ? null : int.tryParse('${rows.first['id']}');
        _hasOlder =
            (int.tryParse('${page['current_page']}') ?? 1) <
            (int.tryParse('${page['last_page']}') ?? 1);
        _loading = false;
      });
      await ApiClient.instance.updateChatReceipt(widget.orderId, read: false);
      await ApiClient.instance.updateChatReceipt(widget.orderId, read: true);
      _scrollBottom(jump: true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _refreshLatest() async {
    if (!mounted || _loading) return;
    try {
      final result = await ApiClient.instance.chatMessages(widget.orderId);
      final data = result['data'] as Map;
      final page = data['messages'] as Map;
      final rows = (page['data'] as List)
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList()
          .reversed
          .toList();
      final wasAtBottom = _nearBottom;
      var changed = false;
      for (final row in rows) {
        changed = _merge(row) || changed;
      }
      if (changed && mounted) {
        setState(() {
          if (!wasAtBottom) _newMessages = true;
        });
        if (wasAtBottom) _scrollBottom();
      }
      if (mounted &&
          !_realtime.configured &&
          _connection.startsWith('Offline')) {
        setState(() => _connection = 'Polling');
      }
      if (wasAtBottom) {
        await ApiClient.instance.updateChatReceipt(widget.orderId, read: true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _connection = 'Offline · mencoba sinkronisasi');
      }
    }
  }

  Future<void> _loadOlder() async {
    final before = _oldestId;
    if (before == null || !_hasOlder) return;
    final previousExtent = _scroll.hasClients
        ? _scroll.position.maxScrollExtent
        : 0.0;
    setState(() => _loadingOlder = true);
    try {
      final result = await ApiClient.instance.chatMessages(
        widget.orderId,
        beforeId: before,
      );
      final data = result['data'] as Map;
      final page = data['messages'] as Map;
      final rows = (page['data'] as List)
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList()
          .reversed
          .toList();
      if (mounted && rows.isNotEmpty) {
        setState(() {
          for (final row in rows.reversed) {
            if (!_contains(row)) _messages.insert(0, row);
          }
          _oldestId = int.tryParse('${_messages.first['id']}');
          if (rows.length < 30) _hasOlder = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            final addedHeight =
                _scroll.position.maxScrollExtent - previousExtent;
            if (addedHeight > 0) {
              _scroll.jumpTo(_scroll.position.pixels + addedHeight);
            }
          }
        });
      } else {
        _hasOlder = false;
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  bool _contains(Map<String, dynamic> row) => _messages.any(
    (m) =>
        m['id']?.toString() == row['id']?.toString() ||
        (row['client_message_id'] != null &&
            m['client_message_id'] == row['client_message_id']),
  );
  bool _merge(Map<String, dynamic> row) {
    final index = _messages.indexWhere(
      (m) =>
          m['id']?.toString() == row['id']?.toString() ||
          (row['client_message_id'] != null &&
              m['client_message_id'] == row['client_message_id']),
    );
    if (index >= 0) {
      final previous = _messages[index];
      final changed =
          previous['delivery_state'] != 'sent' ||
          previous['read_at'] != row['read_at'] ||
          previous['delivered_at'] != row['delivered_at'];
      _messages[index] = {...previous, ...row, 'delivery_state': 'sent'};
      return changed;
    }
    _messages.add({...row, 'delivery_state': 'sent'});
    _messages.sort(
      (a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'),
    );
    return true;
  }

  void _incoming(Map<String, dynamic> row) {
    if (!mounted || _contains(row)) return;
    final follow = _nearBottom;
    setState(() {
      _merge(row);
      if (!follow) _newMessages = true;
    });
    if (follow) _scrollBottom();
    if (follow) {
      ApiClient.instance.updateChatReceipt(widget.orderId, read: true);
    }
  }

  void _typingReceived(Map<String, dynamic> event) {
    if (int.tryParse('${event['user_id']}') == _currentUserId) return;
    if (!mounted) return;
    setState(
      () => _typingName = event['typing'] == true
          ? event['name']?.toString()
          : null,
    );
    _typingStop?.cancel();
    if (event['typing'] == true) {
      _typingStop = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _typingName = null);
      });
    }
  }

  void _receiptReceived(Map<String, dynamic> event) {
    if (mounted) {
      setState(() {
        for (final item in _messages) {
          if (item['sender_id'] == _currentUserId &&
              int.tryParse('${item['id']}') != null &&
              int.parse('${item['id']}') <=
                  (int.tryParse('${event['message_id']}') ?? 0)) {
            item['${event['status']}_at'] = DateTime.now().toIso8601String();
          }
        }
      });
    }
  }

  void _composerChanged(String value) {
    _typingStop?.cancel();
    if (value.trim().isEmpty) {
      ApiClient.instance.updateChatTyping(widget.orderId, typing: false);
      return;
    }
    if (DateTime.now().difference(_lastTypingSent) >
        const Duration(seconds: 2)) {
      _lastTypingSent = DateTime.now();
      ApiClient.instance.updateChatTyping(widget.orderId, typing: true);
    }
    _typingStop = Timer(
      const Duration(seconds: 3),
      () => ApiClient.instance.updateChatTyping(widget.orderId, typing: false),
    );
  }

  String _uuid() {
    final random = Random.secure();
    final b = List<int>.generate(16, (_) => random.nextInt(256));
    b[6] = (b[6] & 15) | 64;
    b[8] = (b[8] & 63) | 128;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  Future<void> _send({String? body, String? clientId, int? localIndex}) async {
    final text = (body ?? _composer.text).trim();
    if (text.isEmpty || _sending) return;
    if (text.length > 5000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pesan maksimal 5.000 karakter.')),
      );
      return;
    }
    final id = clientId ?? _uuid();
    final local = {
      'client_message_id': id,
      'sender_id': _currentUserId,
      'sender': {'name': 'Anda'},
      'body': text,
      'type': 'text',
      'created_at': DateTime.now().toIso8601String(),
      'delivery_state': 'sending',
    };
    setState(() {
      _sending = true;
      if (localIndex == null) {
        _messages.add(local);
      } else {
        _messages[localIndex] = local;
      }
    });
    _scrollBottom();
    try {
      final response = await ApiClient.instance.sendChatMessage(
        widget.orderId,
        body: text,
        clientMessageId: id,
      );
      final data = response['data'] as Map;
      final sent = Map<String, dynamic>.from(data['message'] as Map);
      if (!mounted) return;
      setState(() {
        _merge(sent);
        _messages.removeWhere(
          (m) =>
              m['delivery_state'] == 'sending' && m['client_message_id'] == id,
        );
        _sending = false;
      });
      if (_composer.text.trim() == text) _composer.clear();
      ApiClient.instance.updateChatTyping(widget.orderId, typing: false);
      _scrollBottom();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        final i = _messages.indexWhere((m) => m['client_message_id'] == id);
        if (i >= 0) {
          _messages[i] = {..._messages[i], 'delivery_state': 'failed'};
        }
        _sending = false;
      });
    }
  }

  void _scrollBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (jump) {
        _scroll.jumpTo(end);
      } else {
        _scroll.animateTo(
          end,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: cream,
    appBar: AppBar(
      backgroundColor: cream,
      foregroundColor: ink,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.orderLabel,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          Text(
            _connection,
            style: TextStyle(
              fontSize: 10,
              color: _connection == 'Terhubung' ? Colors.green : muted,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(onPressed: _refreshLatest, icon: const Icon(Icons.refresh)),
      ],
    ),
    body: Column(
      children: [
        if (_orderContext != null && !_loading) _orderContextCard(),
        if (_roomStatus == 'active' && !_loading)
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                _quickAction('Apakah menu ini masih tersedia?'),
                _quickAction('Apakah topping yang saya pilih tersedia?'),
                _quickAction('Saya ingin bertanya tentang pesanan.'),
                _quickAction('Apakah level pedas bisa diubah?'),
              ],
            ),
          ),
        if (_error != null)
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  TextButton(
                    onPressed: _loadInitial,
                    child: const Text('Coba lagi'),
                  ),
                ],
              ),
            ),
          )
        else if (_loading)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else
          Expanded(
            child: Column(
              children: [
                if (_loadingOlder) const LinearProgressIndicator(minHeight: 2),
                Expanded(
                  child: ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 16,
                    ),
                    itemCount: _messages.length,
                    itemBuilder: (_, i) => _bubble(_messages[i], i),
                  ),
                ),
                if (_typingName != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Text(
                        '$_typingName sedang mengetik…',
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ),
                  ),
                if (_newMessages)
                  TextButton.icon(
                    onPressed: () {
                      setState(() => _newMessages = false);
                      _scrollBottom();
                      ApiClient.instance.updateChatReceipt(
                        widget.orderId,
                        read: true,
                      );
                    },
                    icon: const Icon(Icons.south),
                    label: const Text('Pesan baru · lihat'),
                  ),
              ],
            ),
          ),
        if (_error == null)
          SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_roomStatus != 'active')
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Ruang chat sudah ditutup. Riwayat tetap dapat dibaca.',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: Color(0xFFEFE4E0))),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _composer,
                          focusNode: _focus,
                          maxLength: 5000,
                          maxLines: 4,
                          minLines: 1,
                          enabled: _roomStatus == 'active',
                          textCapitalization: TextCapitalization.sentences,
                          onChanged: _composerChanged,
                          decoration: InputDecoration(
                            hintText: 'Tulis pesan…',
                            counterText: '',
                            filled: true,
                            fillColor: cream,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: _sending || _roomStatus != 'active'
                            ? null
                            : () => _send(),
                        icon: _sending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _quickAction(String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    child: ActionChip(
      label: Text(text, style: const TextStyle(fontSize: 11)),
      onPressed: _sending ? null : () => _send(body: text),
    ),
  );

  Widget _orderContextCard() {
    final context = _orderContext!;
    final items = (context['items'] as List? ?? const []).whereType<Map>();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${context['order_number'] ?? widget.orderLabel} · ${context['restaurant'] ?? ''} · ${context['order_status'] ?? ''}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
          ),
          for (final item in items.take(2)) _contextItem(item),
          for (final change
              in (context['modification_requests'] as List? ?? const [])
                  .whereType<Map>())
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: InkWell(
                onTap: () => Navigator.of(this.context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => OrderDetailScreen(orderId: widget.orderId),
                  ),
                ),
                child: Text(
                  'Perubahan #${change['id']} · ${change['status']} · ${change['reason']} · Rp${change['price_before']} → Rp${change['price_after']} · ${change['financial_status']} · Buka detail',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: burgundy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _contextItem(Map item) {
    final choices = (item['customization_snapshot'] as List? ?? const [])
        .whereType<Map>()
        .expand(
          (g) => (g['options'] as List? ?? const []).whereType<Map>().map(
            (o) => o['name']?.toString() ?? '',
          ),
        )
        .where((name) => name.isNotEmpty)
        .join(', ');
    final note = (item['notes'] as String?)?.trim() ?? '';
    return Text(
      '${item['quantity']}× ${item['menu_name']}${choices.isEmpty ? '' : ' · $choices'}${note.isEmpty ? '' : ' · $note'}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 10, color: muted),
    );
  }

  Widget _bubble(Map<String, dynamic> message, int index) {
    final mine =
        int.tryParse(
          '${message['sender_id'] ?? (message['sender'] is Map ? message['sender']['id'] : '')}',
        ) ==
        _currentUserId;
    final previous = index > 0
        ? DateTime.tryParse('${_messages[index - 1]['created_at']}')
        : null;
    final current = DateTime.tryParse('${message['created_at']}');
    final showDate =
        current != null &&
        (previous == null ||
            current.year != previous.year ||
            current.month != previous.month ||
            current.day != previous.day);
    final state = message['delivery_state']?.toString() ?? 'sent';
    final status = state == 'failed'
        ? 'Gagal · tekan untuk mencoba lagi'
        : state == 'sending'
        ? 'Mengirim…'
        : message['read_at'] != null
        ? 'Dibaca'
        : message['delivered_at'] != null
        ? 'Terkirim'
        : 'Terkirim';
    return Column(
      children: [
        if (showDate)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              '${current.day}/${current.month}/${current.year}',
              style: const TextStyle(color: muted, fontSize: 11),
            ),
          ),
        Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: GestureDetector(
            onTap: mine && state == 'failed'
                ? () => _send(
                    body: message['body']?.toString(),
                    clientId: message['client_message_id']?.toString(),
                    localIndex: index,
                  )
                : null,
            child: Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .78,
              ),
              decoration: BoxDecoration(
                color: mine ? burgundy : Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(mine ? 16 : 4),
                  bottomRight: Radius.circular(mine ? 4 : 16),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!mine)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        message['sender'] is Map
                            ? message['sender']['name']?.toString() ?? 'Peserta'
                            : 'Peserta',
                        style: const TextStyle(
                          color: muted,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      message['body']?.toString() ?? '',
                      style: TextStyle(
                        color: mine ? Colors.white : ink,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${current == null ? '' : '${current.hour.toString().padLeft(2, '0')}:${current.minute.toString().padLeft(2, '0')}'}${mine ? ' · $status' : ''}',
                    style: TextStyle(
                      color: mine ? Colors.white70 : muted,
                      fontSize: 9,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}
