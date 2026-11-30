import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../services/api_client.dart';

class CourierTrackingScreen extends StatefulWidget {
  const CourierTrackingScreen({super.key, required this.orderId});
  final int orderId;
  @override
  State<CourierTrackingScreen> createState() => _CourierTrackingScreenState();
}

class _CourierTrackingScreenState extends State<CourierTrackingScreen> with WidgetsBindingObserver {
  Timer? _timer;
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  @override
  void initState() { super.initState(); WidgetsBinding.instance.addObserver(this); _load(); _timer = Timer.periodic(const Duration(seconds: 15), (_) => _load()); }
  @override
  void dispose() { _timer?.cancel(); WidgetsBinding.instance.removeObserver(this); super.dispose(); }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) { if (state == AppLifecycleState.resumed) { _load(); _timer ??= Timer.periodic(const Duration(seconds: 15), (_) => _load()); } else { _timer?.cancel(); _timer = null; } }
  Future<void> _load() async {
    try { final data = await ApiClient.instance.courierTracking(widget.orderId); if (mounted) setState(() { _data = data; _loading = false; _error = null; }); }
    catch (e) { if (mounted) setState(() { _error = e.toString(); _loading = false; }); }
  }
  @override
  Widget build(BuildContext context) {
    final location = _data?['location'] is Map ? Map<String, dynamic>.from(_data!['location'] as Map) : null;
    final lat = (location?['latitude'] as num?)?.toDouble(); final lon = (location?['longitude'] as num?)?.toDouble();
    final destination = _data?['destination'] is Map ? Map<String, dynamic>.from(_data!['destination'] as Map) : <String, dynamic>{};
    final destinationLat = (destination['latitude'] as num?)?.toDouble(); final destinationLon = (destination['longitude'] as num?)?.toDouble();
    final restaurant = _data?['restaurant'] is Map ? Map<String, dynamic>.from(_data!['restaurant'] as Map) : <String, dynamic>{};
    final restaurantLat = (restaurant['latitude'] as num?)?.toDouble(); final restaurantLon = (restaurant['longitude'] as num?)?.toDouble();
    return Scaffold(backgroundColor: cream, appBar: AppBar(title: const Text('Lacak kurir'), backgroundColor: cream, foregroundColor: ink, actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))]), body: _loading && _data == null ? const Center(child: CircularProgressIndicator()) : _error != null && _data == null ? Center(child: Text(_error!)) : RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.all(16), children: [
      if (lat != null && lon != null) _OsmCourierMap(latitude: lat, longitude: lon, destinationLatitude: destinationLat, destinationLongitude: destinationLon, restaurantLatitude: restaurantLat, restaurantLongitude: restaurantLon) else Container(height: 220, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: const Text('Lokasi kurir belum tersedia.')),
      const SizedBox(height: 14),
      Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Status pesanan: ${_data?['order_status'] ?? '-'}', style: const TextStyle(fontWeight: FontWeight.w800)), Text('Status pengantaran: ${_data?['assignment_status'] ?? 'Kurir belum ditugaskan'}'), if (lat != null && lon != null) Text('Lokasi diperbarui ${_label(location?['reported_at'])}'), Text('Tujuan: ${_data?['delivery_address'] ?? 'Alamat pesanan'}'), if (_error != null) Text('Pembaruan terakhir gagal: $_error', style: const TextStyle(color: Colors.red))]))),
      const Padding(padding: EdgeInsets.only(top: 8), child: Text('Peta menggunakan OpenStreetMap. Data lokasi diperbarui berkala saat halaman terbuka.', style: TextStyle(fontSize: 12, color: muted))),
    ])));
  }
  String _label(dynamic value) { final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal(); return date == null ? '—' : '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}'; }
}

class _OsmCourierMap extends StatelessWidget {
  const _OsmCourierMap({required this.latitude, required this.longitude, this.destinationLatitude, this.destinationLongitude, this.restaurantLatitude, this.restaurantLongitude});
  final double latitude; final double longitude; final double? destinationLatitude; final double? destinationLongitude; final double? restaurantLatitude; final double? restaurantLongitude;
  @override
  Widget build(BuildContext context) {
    const zoom = 15; const tileCount = 1 << zoom;
    final lat = latitude.clamp(-85.0511, 85.0511);
    final x = (longitude + 180) / 360 * tileCount;
    final rad = lat * math.pi / 180;
    final y = (1 - math.log(math.tan(rad) + 1 / math.cos(rad)) / math.pi) / 2 * tileCount;
    final centerX = x.floor(); final centerY = y.floor();
    double? destinationX;
    double? destinationY;
    final destinationLatValue = destinationLatitude;
    final destinationLonValue = destinationLongitude;
    if (destinationLatValue != null && destinationLonValue != null) {
      final destinationLat = destinationLatValue.clamp(-85.0511, 85.0511) * math.pi / 180;
      final targetX = (destinationLonValue + 180) / 360 * tileCount;
      final targetY = (1 - math.log(math.tan(destinationLat) + 1 / math.cos(destinationLat)) / math.pi) / 2 * tileCount;
      destinationX = targetX - (centerX - 1);
      destinationY = targetY - (centerY - 1);
    }
    final targetMapX = destinationX;
    final targetMapY = destinationY;
    double? restaurantMapX;
    double? restaurantMapY;
    final restaurantLatValue = restaurantLatitude;
    final restaurantLonValue = restaurantLongitude;
    if (restaurantLatValue != null && restaurantLonValue != null) {
      final restaurantLat = restaurantLatValue.clamp(-85.0511, 85.0511) * math.pi / 180;
      restaurantMapX = (restaurantLonValue + 180) / 360 * tileCount - (centerX - 1);
      restaurantMapY = (1 - math.log(math.tan(restaurantLat) + 1 / math.cos(restaurantLat)) / math.pi) / 2 * tileCount - (centerY - 1);
    }
    return ClipRRect(borderRadius: BorderRadius.circular(20), child: SizedBox(height: 260, child: Stack(children: [
      GridView.count(physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.zero, crossAxisCount: 3, children: [for (var dy = -1; dy <= 1; dy++) for (var dx = -1; dx <= 1; dx++) Image.network('https://tile.openstreetmap.org/$zoom/${(centerX + dx) % tileCount}/${(centerY + dy).clamp(0, tileCount - 1)}.png', headers: const {'User-Agent': 'LAPARBET/1.0'}, fit: BoxFit.cover, errorBuilder: (context, error, stackTrace) => Container(color: const Color(0xFFE8E5DC), alignment: Alignment.center, child: const Text('Peta tidak tersedia')))],),
      Align(alignment: Alignment((x - (centerX - 1)) / 3 * 2 - 1, (y - (centerY - 1)) / 3 * 2 - 1), child: const CircleAvatar(radius: 20, backgroundColor: burgundy, child: Icon(Icons.delivery_dining, color: Colors.white))),
      if (targetMapX != null && targetMapY != null && targetMapX >= 0 && targetMapX <= 3 && targetMapY >= 0 && targetMapY <= 3)
        Align(alignment: Alignment(targetMapX / 3 * 2 - 1, targetMapY / 3 * 2 - 1), child: const CircleAvatar(radius: 15, backgroundColor: Colors.white, child: Icon(Icons.flag, size: 19, color: authCustomerGreen))),
      if (restaurantMapX != null && restaurantMapY != null && restaurantMapX >= 0 && restaurantMapX <= 3 && restaurantMapY >= 0 && restaurantMapY <= 3)
        Align(alignment: Alignment(restaurantMapX / 3 * 2 - 1, restaurantMapY / 3 * 2 - 1), child: const CircleAvatar(radius: 15, backgroundColor: Colors.white, child: Icon(Icons.storefront, size: 18, color: ink))),
      const Positioned(left: 8, bottom: 6, child: DecoratedBox(decoration: BoxDecoration(color: Colors.white70), child: Padding(padding: EdgeInsets.all(4), child: Text('© OpenStreetMap contributors', style: TextStyle(fontSize: 9))))),
    ])));
  }
}
