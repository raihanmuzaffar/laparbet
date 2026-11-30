import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// OpenStreetMap view shared by the address picker and checkout route preview.
class OsmRouteMap extends StatelessWidget {
  const OsmRouteMap({
    super.key,
    required this.center,
    this.restaurant,
    this.route = const [],
    this.fallbackRoute = false,
    this.onTap,
    this.height = 220,
  });

  final LatLng center;
  final LatLng? restaurant;
  final List<LatLng> route;
  final bool fallbackRoute;
  final ValueChanged<LatLng>? onTap;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: FlutterMap(
        options: MapOptions(
          initialCenter: center,
          initialZoom: 15,
          onTap: onTap == null ? null : (_, point) => onTap!(point),
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.laparbet.mobile',
          ),
          if (route.length > 1)
            PolylineLayer(
              polylines: [
                Polyline(
                  points: route,
                  strokeWidth: 4,
                  color: fallbackRoute ? Colors.blueGrey : Colors.deepOrange,
                ),
              ],
            ),
          MarkerLayer(
            markers: [
              if (restaurant case final place?)
                Marker(
                  point: place,
                  width: 38,
                  height: 38,
                  child: const Icon(
                    Icons.store,
                    color: Colors.deepOrange,
                    size: 32,
                  ),
                ),
              Marker(
                point: center,
                width: 38,
                height: 38,
                child: Icon(
                  onTap == null ? Icons.location_on : Icons.place,
                  color: Colors.blue.shade700,
                  size: 36,
                ),
              ),
            ],
          ),
          const RichAttributionWidget(
            attributions: [TextSourceAttribution('OpenStreetMap contributors')],
          ),
        ],
      ),
    ),
  );
}
