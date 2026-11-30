import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../../core/constants/app_colors.dart';
import '../../../services/api_client.dart';
import '../../profile/screens/notifications_screen.dart';
import '../../chat/chat_screen.dart';
import '../../chat/chat_conversations_screen.dart';

class CourierDashboardScreen extends StatefulWidget {
  const CourierDashboardScreen({super.key, required this.onLogout});
  final VoidCallback onLogout;
  @override
  State<CourierDashboardScreen> createState() => _CourierDashboardScreenState();
}

class _CourierDashboardScreenState extends State<CourierDashboardScreen> with WidgetsBindingObserver {
  List<Map<String, dynamic>> _assignments = [];
  bool _loading = true;
  String? _error;
  String? _gpsError;
  StreamSubscription<Position>? _locationSubscription;
  DateTime? _lastSentAt;
  bool _tracking = false;
  @override
  void initState() { super.initState(); WidgetsBinding.instance.addObserver(this); _load(); }
  @override
  void dispose() { _stopTracking(); WidgetsBinding.instance.removeObserver(this); super.dispose(); }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) { if (state == AppLifecycleState.resumed) { _load(); } }
  Future<void> _load() async {
    try { final rows = await ApiClient.instance.courierAssignments(); if (!mounted) return; setState(() { _assignments = rows; _loading = false; _error = null; }); await _syncTracking(); }
    catch (e) { if (mounted) setState(() { _error = e.toString(); _loading = false; }); }
  }
  Future<void> _syncTracking() async {
    final active = _assignments.where((a) => a['status'] == 'on_the_way').toList();
    if (active.isEmpty) { await _stopTracking(); if (mounted) setState(() => _tracking = false); return; }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception('Aktifkan GPS untuk membagikan lokasi pengantaran.');
      var permission = await Geolocator.checkPermission(); if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) throw Exception('Izin lokasi belum diberikan.');
      if (permission == LocationPermission.whileInUse) {
        throw Exception('Agar lokasi tetap dibagikan saat aplikasi di latar belakang, izinkan lokasi “Selalu” dari Pengaturan aplikasi.');
      }
      if (_locationSubscription != null) return;
      final settings = AndroidSettings(accuracy: LocationAccuracy.high, distanceFilter: 30,
        intervalDuration: const Duration(seconds: 25), timeLimit: const Duration(seconds: 30),
        foregroundNotificationConfig: const ForegroundNotificationConfig(notificationTitle: 'Pengantaran LAPARBET aktif', notificationText: 'Lokasi dibagikan kepada pelanggan selama pengantaran.', notificationChannelName: 'Pelacakan pengantaran', setOngoing: true));
      _locationSubscription = Geolocator.getPositionStream(locationSettings: settings).listen(
        (position) => _sendPosition(position),
        onError: (Object error) { if (mounted) setState(() => _gpsError = 'Pembaruan lokasi berhenti: $error'); },
      );
      if (mounted) setState(() { _tracking = true; _gpsError = null; });
    } catch (error) {
      if (mounted) setState(() => _gpsError = error.toString());
    }
  }
  Future<void> _sendPosition(Position position) async {
    if (_lastSentAt != null && DateTime.now().difference(_lastSentAt!) < const Duration(seconds: 20)) return;
    final active = _assignments.where((a) => a['status'] == 'on_the_way').toList();
    try {
      for (final assignment in active) {
        await ApiClient.instance.updateCourierLocation(assignmentId: (assignment['id'] as num).toInt(), latitude: position.latitude, longitude: position.longitude, reportedAt: position.timestamp);
      }
      _lastSentAt = DateTime.now();
      if (mounted) setState(() => _gpsError = null);
    } catch (error) {
      if (mounted) setState(() => _gpsError = 'Koneksi bermasalah. Lokasi terbaru akan dicoba kembali: $error');
      if (error is ApiException && error.statusCode == 409) await _load();
    }
  }
  Future<void> _stopTracking() async { final current = _locationSubscription; _locationSubscription = null; await current?.cancel(); }
  Future<void> _action(Map<String, dynamic> assignment, String action) async { try { await ApiClient.instance.courierAssignmentAction(assignmentId: (assignment['id'] as num).toInt(), action: action); await _load(); } catch (error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString()))); } }
  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: cream, appBar: AppBar(title: const Text('Tugas kurir'), backgroundColor: cream, foregroundColor: ink, actions: [IconButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ChatConversationsScreen())), icon: const Icon(Icons.forum_outlined)), NotificationIconButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NotificationsScreen(onOrderNotification: _load)))), IconButton(onPressed: () async { await _stopTracking(); widget.onLogout(); }, icon: const Icon(Icons.logout))]), body: RefreshIndicator(onRefresh: _load, child: _loading ? const Center(child: CircularProgressIndicator()) : _error != null ? ListView(children: [const SizedBox(height: 100), Center(child: Text(_error!)), TextButton(onPressed: _load, child: const Text('Coba lagi'))]) : ListView(padding: const EdgeInsets.all(16), children: [if (_assignments.any((a) => a['status'] == 'on_the_way')) Card(color: _tracking ? Colors.green.shade50 : Colors.amber.shade50, child: Padding(padding: const EdgeInsets.all(12), child: Text(_tracking ? 'Pelacakan aktif · lokasi terakhir terkirim ${_lastSentAt?.toLocal().toString() ?? 'menunggu lokasi pertama'}.' : 'Pelacakan berhenti. Izinkan lokasi “Selalu” agar pelanggan tetap melihat posisi saat aplikasi di latar belakang.'))), if (_gpsError != null) Card(color: Colors.amber.shade50, child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(_gpsError!), TextButton(onPressed: () async { if (_gpsError!.contains('GPS')) { await Geolocator.openLocationSettings(); } else { await Geolocator.openAppSettings(); } }, child: const Text('Buka pengaturan'))]))), if (_assignments.isEmpty) const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: Text('Belum ada tugas pengantaran.'))), for (final a in _assignments) _AssignmentCard(assignment: a, onAction: (action) => _action(a, action), onChat: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(orderId: int.parse('${a['order_id'] ?? a['order']?['id']}'), orderLabel: 'Pesanan ${a['order']?['order_number'] ?? a['order_id']}'))))])));
}

class _AssignmentCard extends StatelessWidget {
  const _AssignmentCard({required this.assignment, required this.onAction, required this.onChat});
  final Map<String, dynamic> assignment; final ValueChanged<String> onAction; final VoidCallback onChat;
  @override
  Widget build(BuildContext context) {
    final order = assignment['order'] is Map ? Map<String, dynamic>.from(assignment['order'] as Map) : <String, dynamic>{};
    final status = assignment['status']?.toString() ?? 'offered';
    final next = switch (status) { 'offered' => ('Terima tugas', 'accept'), 'accepted' => ('Pesanan diambil', 'pickup'), 'picked_up' => ('Mulai antar', 'start-delivery'), 'on_the_way' => ('Selesaikan antar', 'complete'), _ => ('', '') };
    return Card(color: Colors.white, margin: const EdgeInsets.only(bottom: 12), child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Pesanan ${order['order_number'] ?? order['id'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, color: ink)), const SizedBox(height: 6), Text(order['delivery_address']?.toString() ?? (order['restaurant'] is Map ? order['restaurant']['address']?.toString() : null) ?? 'Alamat pengantaran'), Text('Status: $status'), const SizedBox(height: 10), if (['accepted', 'picked_up', 'on_the_way'].contains(status)) OutlinedButton.icon(onPressed: onChat, icon: const Icon(Icons.forum_outlined), label: const Text('Chat terkait pengantaran')), if (next.$1.isNotEmpty) FilledButton(onPressed: () => onAction(next.$2), child: Text(next.$1)), if (status == 'offered') TextButton(onPressed: () => onAction('reject'), child: const Text('Tolak tugas'))])));
  }
}
