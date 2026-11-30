import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../services/api_client.dart';
import '../../address/widgets/osm_route_map.dart';
import '../../chat/chat_conversations_screen.dart';
import '../../chat/chat_screen.dart';
import '../../profile/screens/notifications_screen.dart';
import 'courier_earnings_screen.dart';

/// Courier workspace. Assignment/profile data from Laravel is authoritative;
/// Flutter state only handles loading, navigation, and GPS lifecycle.
class CourierDashboardScreen extends StatefulWidget {
  const CourierDashboardScreen({
    super.key,
    required this.onLogout,
    this.onSwitchToCustomer,
  });
  final VoidCallback onLogout;
  final VoidCallback? onSwitchToCustomer;

  @override
  State<CourierDashboardScreen> createState() => _CourierDashboardScreenState();
}

class _CourierDashboardScreenState extends State<CourierDashboardScreen>
    with WidgetsBindingObserver {
  int _tab = 0;
  bool _loading = true;
  bool _availabilityBusy = false;
  final Set<int> _busyAssignments = <int>{};
  String? _error;
  String? _gpsError;
  Map<String, dynamic> _summary = const {};
  List<Map<String, dynamic>> _assignments = const [];
  List<Map<String, dynamic>> _history = const [];
  StreamSubscription<Position>? _locationSubscription;
  DateTime? _lastSentAt;

  Map<String, dynamic> get _profile => _summary['courier_profile'] is Map
      ? Map<String, dynamic>.from(_summary['courier_profile'] as Map)
      : <String, dynamic>{};
  List<Map<String, dynamic>> get _active => _assignments
      .where((item) => item['status'] != 'offered')
      .toList(growable: false);
  List<Map<String, dynamic>> get _offered => _assignments
      .where((item) => item['status'] == 'offered')
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopTracking();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        ApiClient.instance.courierSummary(),
        ApiClient.instance.courierAssignments(scope: 'active', perPage: 50),
        ApiClient.instance.courierAssignments(scope: 'history', perPage: 50),
      ]);
      if (!mounted) return;
      setState(() {
        _summary = results[0] as Map<String, dynamic>;
        _assignments = results[1] as List<Map<String, dynamic>>;
        _history = results[2] as List<Map<String, dynamic>>;
        _loading = false;
      });
      await _syncTracking();
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Dashboard kurir tidak dapat dimuat. Periksa koneksi lalu coba lagi.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _toggleAvailability() async {
    if (_availabilityBusy || _profile.isEmpty) return;
    final current = _profile['availability_status']?.toString() ?? 'offline';
    final next = current == 'available' ? 'offline' : 'available';
    if (next == 'offline' && _active.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selesaikan pengantaran aktif sebelum offline.'),
        ),
      );
      return;
    }
    if (next == 'available' && _profile['is_verified'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Akun kurir masih menunggu verifikasi admin.'),
        ),
      );
      return;
    }
    setState(() => _availabilityBusy = true);
    try {
      final updated = await ApiClient.instance.updateCourierAvailability(next);
      if (mounted) {
        setState(
          () => _summary = {
            ..._summary,
            'courier_profile': updated['courier_profile'] ?? updated,
          },
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _availabilityBusy = false);
    }
  }

  Future<bool> _action(Map<String, dynamic> assignment, String action) async {
    final id = toInt(assignment['id']);
    if (id <= 0 || _busyAssignments.contains(id)) return false;
    final confirmed = await _confirmAction(action);
    if (!confirmed || !mounted) return false;
    setState(() => _busyAssignments.add(id));
    try {
      await ApiClient.instance.courierAssignmentAction(
        assignmentId: id,
        action: action,
      );
      await _load();
      return true;
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
      return false;
    } finally {
      if (mounted) setState(() => _busyAssignments.remove(id));
    }
  }

  Future<bool> _confirmAction(String action) async {
    final copy = switch (action) {
      'accept' => (
        'Terima pengantaran?',
        'Tugas ini akan ditetapkan kepada Anda.',
      ),
      'pickup' => (
        'Konfirmasi pesanan diambil?',
        'Pastikan makanan sudah Anda terima dari restoran.',
      ),
      'start-delivery' => (
        'Mulai pengantaran?',
        'Lokasi Anda akan dibagikan selama pengantaran aktif.',
      ),
      'complete' => (
        'Selesaikan pengantaran?',
        'Pastikan pesanan sudah diserahkan kepada customer.',
      ),
      _ => ('Konfirmasi tindakan?', 'Tindakan ini akan dikirim ke server.'),
    };
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(copy.$1),
            content: Text(copy.$2),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Lanjutkan'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _syncTracking() async {
    final active = _assignments
        .where((item) => item['status'] == 'on_the_way')
        .toList();
    if (active.isEmpty) {
      await _stopTracking();
      return;
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const FormatException('GPS belum aktif.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const FormatException('Izin lokasi belum diberikan.');
      }
      if (_locationSubscription != null) return;
      _locationSubscription =
          Geolocator.getPositionStream(
            locationSettings: AndroidSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 30,
              intervalDuration: const Duration(seconds: 25),
              timeLimit: const Duration(seconds: 30),
              foregroundNotificationConfig: const ForegroundNotificationConfig(
                notificationTitle: 'Pengantaran LAPARBET aktif',
                notificationText: 'Lokasi dibagikan selama pengantaran aktif.',
                notificationChannelName: 'Pelacakan pengantaran',
                setOngoing: true,
              ),
            ),
          ).listen(
            _sendPosition,
            onError: (Object error) {
              if (mounted) {
                setState(() => _gpsError = 'Pembaruan lokasi berhenti: $error');
              }
            },
          );
      if (mounted) setState(() => _gpsError = null);
    } on FormatException catch (error) {
      if (mounted) setState(() => _gpsError = error.message);
    } catch (error) {
      if (mounted) setState(() => _gpsError = 'GPS belum siap: $error');
    }
  }

  Future<void> _sendPosition(Position position) async {
    if (_lastSentAt != null &&
        DateTime.now().difference(_lastSentAt!) < const Duration(seconds: 20)) {
      return;
    }
    final active = _assignments
        .where((item) => item['status'] == 'on_the_way')
        .toList();
    try {
      for (final assignment in active) {
        await ApiClient.instance.updateCourierLocation(
          assignmentId: toInt(assignment['id']),
          latitude: position.latitude,
          longitude: position.longitude,
          reportedAt: position.timestamp,
        );
      }
      _lastSentAt = DateTime.now();
      if (mounted) setState(() => _gpsError = null);
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _gpsError = 'Lokasi belum terkirim: ${error.message}');
      }
      if (error.statusCode == 409) await _load();
    }
  }

  Future<void> _stopTracking() async {
    final subscription = _locationSubscription;
    _locationSubscription = null;
    await subscription?.cancel();
  }

  void _openAssignment(Map<String, dynamic> assignment) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CourierAssignmentDetailScreen(
          assignment: assignment,
          onAction: (action) => _action(assignment, action),
          onChat: () => _openChat(assignment),
        ),
      ),
    );
  }

  void _openChat(Map<String, dynamic> assignment) {
    final order = _orderOf(assignment);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          orderId: toInt(order['id'] ?? assignment['order_id']),
          orderLabel: 'Pesanan ${order['order_number'] ?? order['id'] ?? ''}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: cream,
    appBar: AppBar(
      backgroundColor: cream,
      foregroundColor: ink,
      title: const Text(
        'LAPARBET Kurir',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      actions: [
        if (widget.onSwitchToCustomer != null)
          IconButton(
            tooltip: 'Mode pelanggan',
            onPressed: widget.onSwitchToCustomer,
            icon: const Icon(Icons.storefront_outlined),
          ),
        IconButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const ChatConversationsScreen(),
            ),
          ),
          icon: const Icon(Icons.forum_outlined),
        ),
        NotificationIconButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => NotificationsScreen(onOrderNotification: _load),
            ),
          ),
        ),
        IconButton(
          onPressed: () async {
            await _stopTracking();
            widget.onLogout();
          },
          icon: const Icon(Icons.logout_rounded),
        ),
      ],
    ),
    body: _loading && _summary.isEmpty
        ? const Center(child: CircularProgressIndicator(color: burgundy))
        : _error != null && _summary.isEmpty
        ? _ErrorState(message: _error!, onRetry: _load)
        : IndexedStack(
            index: _tab,
            children: [
              _home(),
              _orders(),
              _activeDeliveryPage(),
              _historyPage(),
              _profilePage(),
            ],
          ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (index) => setState(() => _tab = index),
      backgroundColor: Colors.white,
      indicatorColor: dustyPink,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.dashboard_outlined),
          selectedIcon: Icon(Icons.dashboard),
          label: 'Beranda',
        ),
        NavigationDestination(
          icon: Icon(Icons.assignment_outlined),
          selectedIcon: Icon(Icons.assignment),
          label: 'Pesanan',
        ),
        NavigationDestination(
          icon: Icon(Icons.delivery_dining_outlined),
          selectedIcon: Icon(Icons.delivery_dining),
          label: 'Pengantaran',
        ),
        NavigationDestination(
          icon: Icon(Icons.history_rounded),
          label: 'Riwayat',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'Profil',
        ),
      ],
    ),
  );

  Widget _home() {
    final user = _summary['user'] is Map
        ? Map<String, dynamic>.from(_summary['user'] as Map)
        : <String, dynamic>{};
    final name = user['name']?.toString() ?? 'Kurir';
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          Text(
            'Halo, $name',
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: ink,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Siap mengantar pesanan hari ini?',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 16),
          _availabilityCard(),
          const SizedBox(height: 14),
          Row(
            children: [
              _metric(
                'Selesai hari ini',
                '${toInt(_summary['completed_today'])}',
                Icons.check_circle_outline,
              ),
              const SizedBox(width: 10),
              _metric(
                'Tugas aktif',
                '${toInt(_summary['active_count'])}',
                Icons.delivery_dining,
              ),
              const SizedBox(width: 10),
              _metric(
                'Tawaran baru',
                '${toInt(_summary['offered_count'])}',
                Icons.notifications_none,
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (_active.isNotEmpty) ...[
            const _SectionTitle('Pengantaran aktif'),
            ..._active.map((item) => _assignmentCard(item, emphasized: true)),
            const SizedBox(height: 10),
          ],
          const _SectionTitle('Pesanan baru tersedia'),
          if (_offered.isEmpty)
            const _EmptyPanel(
              icon: Icons.inbox_outlined,
              title: 'Belum ada tugas pengantaran.',
              body: 'Tawaran pengantaran baru akan muncul di sini.',
            ),
          ..._offered.map(_assignmentCard),
          const SizedBox(height: 8),
          const _SectionTitle('Aktivitas terbaru'),
          ..._recentActivity(),
        ],
      ),
    );
  }

  Widget _orders() => RefreshIndicator(
    onRefresh: _load,
    child: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const _SectionTitle('Tawaran dan tugas saya'),
        if (_assignments.isEmpty)
          const _EmptyPanel(
            icon: Icons.assignment_outlined,
            title: 'Belum ada pesanan',
            body: 'Tarik layar untuk memuat ulang.',
          ),
        ..._assignments.map(_assignmentCard),
      ],
    ),
  );

  Widget _historyPage() => RefreshIndicator(
    onRefresh: _load,
    child: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const _SectionTitle('Riwayat pengantaran'),
        if (_history.isEmpty)
          const _EmptyPanel(
            icon: Icons.history_rounded,
            title: 'Belum ada riwayat',
            body: 'Pengantaran selesai akan muncul di sini.',
          ),
        ..._history.map((item) => _assignmentCard(item, history: true)),
      ],
    ),
  );

  Widget _activeDeliveryPage() => RefreshIndicator(
    onRefresh: _load,
    child: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const _SectionTitle('Pengantaran aktif'),
        if (_active.isEmpty)
          const _EmptyPanel(
            icon: Icons.delivery_dining_outlined,
            title: 'Belum ada pengantaran aktif',
            body: 'Terima tugas baru untuk melihat alur pengantaran di sini.',
          ),
        if (_gpsError != null &&
            _active.any((item) => item['status'] == 'on_the_way'))
          Card(
            color: Colors.orange.shade50,
            child: ListTile(
              leading: const Icon(Icons.location_off_outlined),
              title: const Text('Pelacakan lokasi perlu perhatian'),
              subtitle: Text(_gpsError!),
              trailing: IconButton(
                onPressed: _syncTracking,
                icon: const Icon(Icons.refresh),
              ),
            ),
          ),
        ..._active.map((item) => _assignmentCard(item, emphasized: true)),
      ],
    ),
  );

  Future<void> _editVehicle() async {
    final typeController = TextEditingController(
      text: _profile['vehicle_type']?.toString() ?? 'motorcycle',
    );
    final plateController = TextEditingController(
      text: _profile['vehicle_plate']?.toString() ?? '',
    );
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit kendaraan'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: typeController.text,
              decoration: const InputDecoration(labelText: 'Jenis kendaraan'),
              items: const [
                DropdownMenuItem(value: 'motorcycle', child: Text('Motor')),
                DropdownMenuItem(value: 'car', child: Text('Mobil')),
                DropdownMenuItem(value: 'bicycle', child: Text('Sepeda')),
              ],
              onChanged: (value) => typeController.text = value ?? 'motorcycle',
            ),
            TextField(
              controller: plateController,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Nomor kendaraan'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, {
              'vehicle_type': typeController.text,
              'vehicle_plate': plateController.text,
            }),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    typeController.dispose();
    plateController.dispose();
    if (result == null || !mounted) return;
    try {
      final profile = await ApiClient.instance.updateCourierProfile(
        details: result,
      );
      if (mounted) {
        setState(() => _summary = {..._summary, 'courier_profile': profile});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profil kendaraan diperbarui.')),
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  void _showCourierGuide() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Panduan kurir'),
        content: const Text(
          'Aktifkan status online untuk menerima tugas. Terima tugas, ambil pesanan, mulai pengantaran, lalu selesaikan setelah pesanan diterima customer. GPS hanya aktif ketika pengantaran sedang berjalan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Widget _profilePage() {
    final user = _summary['user'] is Map
        ? Map<String, dynamic>.from(_summary['user'] as Map)
        : <String, dynamic>{};
    final name = user['name']?.toString() ?? 'Kurir';
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          CircleAvatar(
            radius: 42,
            backgroundColor: dustyPink,
            child: Text(
              name.isEmpty ? 'K' : name.substring(0, 1).toUpperCase(),
              style: const TextStyle(
                color: burgundy,
                fontSize: 30,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ),
          Center(
            child: Text(
              user['email']?.toString() ?? '-',
              style: const TextStyle(color: muted),
            ),
          ),
          const SizedBox(height: 20),
          _infoCard(
            'Status akun',
            _profile['is_verified'] == true
                ? 'Terverifikasi'
                : 'Menunggu verifikasi',
            Icons.verified_user_outlined,
          ),
          _infoCard(
            'Kendaraan',
            '${_profile['vehicle_type'] ?? '-'} · ${_profile['vehicle_plate'] ?? 'Plat belum diisi'}',
            Icons.two_wheeler_outlined,
          ),
          OutlinedButton.icon(
            onPressed: _editVehicle,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit kendaraan'),
          ),
          _infoCard(
            'Lokasi',
            _gpsError == null
                ? 'Siap digunakan saat pengantaran aktif'
                : _gpsError!,
            Icons.location_on_outlined,
          ),
          ListTile(
            leading: const Icon(Icons.help_outline, color: burgundy),
            title: const Text('Panduan kurir'),
            subtitle: const Text('Alur menerima dan mengantar pesanan'),
            onTap: _showCourierGuide,
          ),
          ListTile(
            leading: const Icon(
              Icons.account_balance_wallet_outlined,
              color: burgundy,
            ),
            title: const Text('Pendapatan kurir'),
            subtitle: const Text(
              'Earning, saldo tersedia, dan riwayat pembayaran',
            ),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CourierEarningsScreen(),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Versi aplikasi 1.0.0',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _availabilityCard() {
    final online = _profile['availability_status']?.toString() == 'available';
    return Card(
      color: online ? Colors.green.shade50 : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              online ? Icons.wifi : Icons.wifi_off,
              color: online ? Colors.green.shade700 : muted,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    online ? 'Anda sedang online' : 'Anda sedang offline',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                  Text(
                    online
                        ? 'Siap menerima tawaran pengantaran.'
                        : 'Aktifkan status untuk menerima tugas.',
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Switch(
              value: online,
              onChanged: _availabilityBusy
                  ? null
                  : (_) => _toggleAvailability(),
              activeThumbColor: Colors.green,
            ),
          ],
        ),
      ),
    );
  }

  Widget _metric(String label, String value, IconData icon) => Expanded(
    child: Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Icon(icon, color: burgundy, size: 22),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: ink,
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 10, color: muted),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _assignmentCard(
    Map<String, dynamic> assignment, {
    bool emphasized = false,
    bool history = false,
  }) {
    final order = _orderOf(assignment);
    final status = assignment['status']?.toString() ?? '-';
    final action = _nextAction(status, order);
    final restaurant = order['restaurant'] is Map
        ? order['restaurant']['name']?.toString()
        : 'Restoran';
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openAssignment(assignment),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Pesanan ${order['order_number'] ?? order['id'] ?? '-'}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                  ),
                  _StatusBadge(status),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                restaurant ?? 'Restoran',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                order['delivery_address']?.toString() ??
                    'Alamat pengantaran belum tersedia',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              if (order['user'] is Map)
                Text(
                  'Customer: ${order['user']['name'] ?? '-'}',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (!history && action != null)
                    Expanded(
                      child: FilledButton(
                        onPressed:
                            _busyAssignments.contains(toInt(assignment['id']))
                            ? null
                            : () => _action(assignment, action.action),
                        child: Text(action.label),
                      ),
                    ),
                  if (!history && action != null) const SizedBox(width: 8),
                  if (status != 'offered' &&
                      status != 'delivered' &&
                      status != 'rejected' &&
                      status != 'cancelled')
                    IconButton(
                      onPressed: () => _openChat(assignment),
                      icon: const Icon(Icons.forum_outlined, color: burgundy),
                      tooltip: 'Chat',
                    ),
                  const Icon(Icons.chevron_right, color: muted),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _recentActivity() {
    final rows = _summary['recent_activity'];
    if (rows is! List || rows.isEmpty) {
      return [
        const _EmptyPanel(
          icon: Icons.event_note_outlined,
          title: 'Belum ada aktivitas',
          body: 'Aktivitas tugas akan tercatat di sini.',
        ),
      ];
    }
    return rows
        .whereType<Map>()
        .map(
          (row) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const CircleAvatar(
              backgroundColor: dustyPink,
              child: Icon(Icons.local_shipping_outlined, color: burgundy),
            ),
            title: Text(
              'Pesanan ${row['order_id'] ?? '-'}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              statusLabel(row['status']?.toString() ?? '-'),
              style: const TextStyle(color: muted),
            ),
          ),
        )
        .toList();
  }

  Widget _infoCard(String title, String value, IconData icon) => Card(
    color: Colors.white,
    child: ListTile(
      leading: Icon(icon, color: burgundy),
      title: Text(title, style: const TextStyle(color: muted, fontSize: 12)),
      subtitle: Text(
        value,
        style: const TextStyle(color: ink, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

class CourierAssignmentDetailScreen extends StatefulWidget {
  const CourierAssignmentDetailScreen({
    super.key,
    required this.assignment,
    required this.onAction,
    required this.onChat,
  });
  final Map<String, dynamic> assignment;
  final Future<bool> Function(String action) onAction;
  final VoidCallback onChat;

  @override
  State<CourierAssignmentDetailScreen> createState() =>
      _CourierAssignmentDetailScreenState();
}

class _CourierAssignmentDetailScreenState
    extends State<CourierAssignmentDetailScreen> {
  final ImagePicker _picker = ImagePicker();
  XFile? _proofFile;
  Map<String, dynamic>? _proof;
  bool _uploading = false;
  String? _proofError;

  Map<String, dynamic>? get _storedProof =>
      _proof ??
      (widget.assignment['proof'] is Map
          ? Map<String, dynamic>.from(widget.assignment['proof'] as Map)
          : null);

  Future<void> _chooseProof() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Ambil foto'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih dari galeri'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 82,
        maxWidth: 1600,
      );
      if (file == null || !mounted) return;
      if (await File(file.path).length() > 10 * 1024 * 1024) {
        setState(() => _proofError = 'Ukuran foto maksimal 10 MB.');
        return;
      }
      setState(() {
        _proofFile = file;
        _proofError = null;
      });
    } catch (_) {
      if (mounted) setState(() => _proofError = 'Foto tidak dapat dipilih.');
    }
  }

  Future<void> _uploadProof() async {
    final file = _proofFile;
    final id = toInt(widget.assignment['id']);
    if (file == null || id <= 0 || _uploading) return;
    setState(() {
      _uploading = true;
      _proofError = null;
    });
    try {
      final proof = await ApiClient.instance.uploadCourierProof(
        assignmentId: id,
        filePath: file.path,
      );
      widget.assignment['proof'] = proof;
      if (mounted) {
        setState(() {
          _proof = proof;
          _uploading = false;
        });
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _proofError = error.message;
          _uploading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final assignment = widget.assignment;
    final order = _orderOf(assignment);
    final restaurant = order['restaurant'] is Map
        ? Map<String, dynamic>.from(order['restaurant'] as Map)
        : <String, dynamic>{};
    final destination = _point(
      order['delivery_latitude'],
      order['delivery_longitude'],
    );
    final restaurantPoint = _point(
      restaurant['latitude'],
      restaurant['longitude'],
    );
    final action = _nextAction(assignment['status']?.toString() ?? '-', order);
    final canComplete = action?.action != 'complete' || _storedProof != null;
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(
        backgroundColor: cream,
        foregroundColor: ink,
        title: const Text('Detail pengantaran'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pesanan ${order['order_number'] ?? order['id'] ?? '-'}',
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    color: ink,
                  ),
                ),
              ),
              _StatusBadge(assignment['status']?.toString() ?? '-'),
            ],
          ),
          const SizedBox(height: 14),
          if (destination != null)
            OsmRouteMap(
              center: destination,
              restaurant: restaurantPoint,
              height: 260,
            )
          else
            const _EmptyPanel(
              icon: Icons.map_outlined,
              title: 'Lokasi belum tersedia',
              body: 'Alamat pengantaran belum memiliki koordinat.',
            ),
          const SizedBox(height: 14),
          _detailCard(
            'Restoran',
            restaurant['name']?.toString() ?? '-',
            restaurant['address']?.toString() ?? '-',
          ),
          _detailCard(
            'Customer',
            order['user'] is Map
                ? (order['user']['name']?.toString() ?? '-')
                : '-',
            order['delivery_address']?.toString() ?? '-',
          ),
          _itemsCard(order),
          if (order['notes'] != null && order['notes'].toString().isNotEmpty)
            _detailCard('Catatan customer', '-', order['notes'].toString()),
          if (assignment['status'] == 'on_the_way') _proofPanel(),
          const SizedBox(height: 10),
          if (action != null)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: canComplete
                    ? () async {
                        final succeeded = await widget.onAction(action.action);
                        if (succeeded && context.mounted) {
                          Navigator.of(context).pop();
                        }
                      }
                    : null,
                icon: const Icon(Icons.check_circle_outline),
                label: Text(action.label),
              ),
            ),
          if (assignment['status'] != 'offered' &&
              assignment['status'] != 'delivered')
            OutlinedButton.icon(
              onPressed: widget.onChat,
              icon: const Icon(Icons.forum_outlined),
              label: const Text('Chat terkait pengantaran'),
            ),
          if (destination != null)
            OutlinedButton.icon(
              onPressed: () => _openNavigation(context, destination),
              icon: const Icon(Icons.navigation_outlined),
              label: const Text('Buka navigasi'),
            ),
        ],
      ),
    );
  }

  Widget _proofPanel() {
    final stored = _storedProof;
    final uploaded = stored != null;
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Bukti pengantaran',
              style: TextStyle(fontWeight: FontWeight.w800, color: ink),
            ),
            const SizedBox(height: 6),
            Text(
              uploaded
                  ? 'Bukti sudah tersimpan. Anda dapat menyelesaikan pengantaran.'
                  : 'Foto wajib diunggah sebelum menyelesaikan pengantaran.',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
            if (_proofFile != null && !uploaded) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  File(_proofFile!.path),
                  height: 180,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
            ],
            if (_proofError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _proofError!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ),
            const SizedBox(height: 8),
            if (!uploaded)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _uploading ? null : _chooseProof,
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: Text(
                        _proofFile == null ? 'Pilih foto' : 'Ganti foto',
                      ),
                    ),
                  ),
                  if (_proofFile != null) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _uploading ? null : _uploadProof,
                        icon: _uploading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.cloud_upload_outlined),
                        label: const Text('Unggah'),
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _detailCard(String title, String subtitle, String body) => Card(
    color: Colors.white,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: muted, fontSize: 12)),
          if (subtitle != '-')
            Text(
              subtitle,
              style: const TextStyle(fontWeight: FontWeight.w800, color: ink),
            ),
          const SizedBox(height: 4),
          Text(body, style: const TextStyle(color: ink)),
        ],
      ),
    ),
  );

  Widget _itemsCard(Map<String, dynamic> order) {
    final items = order['items'];
    if (items is! List || items.isEmpty) return const SizedBox.shrink();
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ringkasan pesanan',
              style: TextStyle(fontWeight: FontWeight.w800, color: ink),
            ),
            ...items.whereType<Map>().map(
              (item) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${item['quantity'] ?? 0}× ${item['menu_name'] ?? 'Menu'}',
                  style: const TextStyle(color: muted),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Map<String, dynamic> _orderOf(Map<String, dynamic> assignment) =>
    assignment['order'] is Map
    ? Map<String, dynamic>.from(assignment['order'] as Map)
    : assignment;

LatLng? _point(dynamic latitude, dynamic longitude) {
  final lat = latitude is num
      ? latitude.toDouble()
      : double.tryParse('$latitude');
  final lon = longitude is num
      ? longitude.toDouble()
      : double.tryParse('$longitude');
  return lat != null && lon != null ? LatLng(lat, lon) : null;
}

({String action, String label})? _nextAction(
  String status,
  Map<String, dynamic> order,
) => switch (status) {
  'offered' => (action: 'accept', label: 'Terima pengantaran'),
  'accepted' =>
    order['status'] == 'ready_for_pickup'
        ? (action: 'pickup', label: 'Pesanan sudah diambil')
        : null,
  'picked_up' => (action: 'start-delivery', label: 'Mulai menuju customer'),
  'on_the_way' => (action: 'complete', label: 'Selesaikan pengantaran'),
  _ => null,
};

String statusLabel(String status) => switch (status) {
  'offered' => 'Tawaran baru',
  'accepted' => 'Menuju restoran',
  'picked_up' => 'Pesanan diambil',
  'on_the_way' => 'Sedang diantar',
  'delivered' => 'Selesai',
  'rejected' => 'Ditolak',
  'cancelled' => 'Dibatalkan',
  _ => status,
};

class _StatusBadge extends StatelessWidget {
  const _StatusBadge(this.status);
  final String status;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: status == 'delivered' ? Colors.green.shade50 : dustyPink,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      child: Text(
        statusLabel(status),
        style: TextStyle(
          color: status == 'delivered' ? Colors.green.shade800 : burgundy,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w900,
        color: ink,
      ),
    ),
  );
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({
    required this.icon,
    required this.title,
    required this.body,
  });
  final IconData icon;
  final String title;
  final String body;
  @override
  Widget build(BuildContext context) => Card(
    color: Colors.white,
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Icon(icon, color: burgundy, size: 38),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, color: ink),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            textAlign: TextAlign.center,
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off, color: burgundy, size: 44),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: muted),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Coba lagi'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _openNavigation(BuildContext context, LatLng destination) async {
  final uri = Uri.parse(
    'https://www.google.com/maps/dir/?api=1&destination=${destination.latitude},${destination.longitude}',
  );
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
      context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Aplikasi navigasi tidak tersedia.')),
    );
  }
}
