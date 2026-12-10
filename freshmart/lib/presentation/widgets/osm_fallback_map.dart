import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:latlong2/latlong.dart';

import '../../core/constants/app_assets.dart';
import '../../core/services/google_maps_service.dart';
import '../../core/theme/app_colors.dart';

const String _kOsmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const String _kOsmUserAgent = 'com.freshfarms.customer';

/// Controller wrapper for [OsmTrackingMap], allowing [TrackOrderScreen] to
/// pan, zoom, and fit camera bounds identically to Google Maps.
class OsmTrackingMapController {
  final MapController mapController = MapController();
  bool _ready = false;

  void markReady() => _ready = true;

  double get currentZoom => _ready ? mapController.camera.zoom : 15.0;

  void move(gmaps.LatLng target, double zoom) {
    if (!_ready) return;
    mapController.move(LatLng(target.latitude, target.longitude), zoom);
  }

  void zoomBy(double delta) {
    if (!_ready) return;
    final nextZoom = (mapController.camera.zoom + delta).clamp(3.0, 19.0);
    mapController.move(mapController.camera.center, nextZoom);
  }

  bool fitPoints(List<gmaps.LatLng> points, {double padding = 52}) {
    if (!_ready || points.isEmpty) return false;
    if (points.length == 1) {
      move(points.first, 15.8);
      return true;
    }

    double minLat = points.first.latitude;
    double maxLat = points.first.latitude;
    double minLng = points.first.longitude;
    double maxLng = points.first.longitude;
    for (final p in points.skip(1)) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }

    if ((maxLat - minLat).abs() < 0.0005 && (maxLng - minLng).abs() < 0.0005) {
      move(points.first, 15.8);
      return true;
    }

    mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds(
          LatLng(minLat, minLng),
          LatLng(maxLat, maxLng),
        ),
        padding: EdgeInsets.all(padding),
        maxZoom: 16.5,
      ),
    );
    return true;
  }

  void dispose() => mapController.dispose();
}

/// Real OpenStreetMap fallback map for live order tracking when Google Maps
/// tiles are refused by the API key's Google Cloud project.
class OsmTrackingMap extends StatelessWidget {
  const OsmTrackingMap({
    super.key,
    required this.controller,
    required this.initialTarget,
    this.initialZoom = 15.0,
    this.storeLatLng,
    this.riderLatLng,
    this.riderBearing = 0.0,
    this.customerLatLng,
    this.deviceLatLng,
    this.routePoints = const [],
    this.onMapReady,
    this.onMarkerTap,
  });

  final OsmTrackingMapController controller;
  final gmaps.LatLng initialTarget;
  final double initialZoom;
  final gmaps.LatLng? storeLatLng;
  final gmaps.LatLng? riderLatLng;
  final double riderBearing;
  final gmaps.LatLng? customerLatLng;
  final gmaps.LatLng? deviceLatLng;
  final List<gmaps.LatLng> routePoints;
  final VoidCallback? onMapReady;
  final ValueChanged<gmaps.LatLng>? onMarkerTap;

  LatLng _toOsm(gmaps.LatLng p) => LatLng(p.latitude, p.longitude);

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>[
      if (deviceLatLng != null)
        Marker(
          point: _toOsm(deviceLatLng!),
          width: 20,
          height: 20,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2563EB).withOpacity(0.35),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
        ),
      if (storeLatLng != null)
        Marker(
          point: _toOsm(storeLatLng!),
          width: 44,
          height: 44,
          child: GestureDetector(
            onTap: onMarkerTap == null ? null : () => onMarkerTap!(storeLatLng!),
            child: _BadgePin(
              color: AppColors.primary,
              icon: Icons.storefront_rounded,
              size: 40,
              iconSize: 20,
            ),
          ),
        ),
      if (customerLatLng != null)
        Marker(
          point: _toOsm(customerLatLng!),
          width: 44,
          height: 44,
          child: GestureDetector(
            onTap:
                onMarkerTap == null ? null : () => onMarkerTap!(customerLatLng!),
            child: const _BadgePin(
              color: Color(0xFFDC2626),
              icon: Icons.home_rounded,
              size: 40,
              iconSize: 20,
            ),
          ),
        ),
      if (riderLatLng != null)
        Marker(
          point: _toOsm(riderLatLng!),
          width: 48,
          height: 48,
          alignment: Alignment.center,
          child: GestureDetector(
            onTap: onMarkerTap == null ? null : () => onMarkerTap!(riderLatLng!),
            child: _DeliveryBikeMarker(bearing: riderBearing),
          ),
        ),
    ];

    return Stack(
      children: [
        FlutterMap(
          mapController: controller.mapController,
          options: MapOptions(
            initialCenter: _toOsm(initialTarget),
            initialZoom: initialZoom,
            minZoom: 3,
            maxZoom: 19,
            backgroundColor: const Color(0xFFEFF6EE),
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onMapReady: () {
              controller.markReady();
              onMapReady?.call();
            },
          ),
          children: [
            TileLayer(
              urlTemplate: _kOsmTileUrl,
              userAgentPackageName: _kOsmUserAgent,
              maxNativeZoom: 19,
            ),
            if (routePoints.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: [for (final p in routePoints) _toOsm(p)],
                    strokeWidth: 5.0,
                    color: AppColors.primary,
                    borderStrokeWidth: 3.5,
                    borderColor: AppColors.primaryDark.withOpacity(0.28),
                  ),
                ],
              ),
            MarkerLayer(markers: markers),
          ],
        ),
        Positioned(
          left: 8,
          bottom: 8,
          child: _ZoomControls(
            onZoomIn: () => controller.zoomBy(1),
            onZoomOut: () => controller.zoomBy(-1),
          ),
        ),
        const OsmAttribution(),
      ],
    );
  }
}

/// Interactive OpenStreetMap fallback for picking a delivery address pin.
class OsmAddressPickerMap extends StatefulWidget {
  const OsmAddressPickerMap({
    super.key,
    required this.target,
    this.zoom = 16.5,
    required this.onTap,
  });

  final gmaps.LatLng target;
  final double zoom;
  final ValueChanged<gmaps.LatLng> onTap;

  @override
  State<OsmAddressPickerMap> createState() => _OsmAddressPickerMapState();
}

class _OsmAddressPickerMapState extends State<OsmAddressPickerMap> {
  final MapController _ctrl = MapController();
  bool _ready = false;

  @override
  void didUpdateWidget(covariant OsmAddressPickerMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ready &&
        (oldWidget.target.latitude != widget.target.latitude ||
            oldWidget.target.longitude != widget.target.longitude)) {
      _ctrl.move(
        LatLng(widget.target.latitude, widget.target.longitude),
        _ctrl.camera.zoom,
      );
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _zoomBy(double delta) {
    if (!_ready) return;
    _ctrl.move(
      _ctrl.camera.center,
      (_ctrl.camera.zoom + delta).clamp(3.0, 19.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final center = LatLng(widget.target.latitude, widget.target.longitude);
    return Stack(
      children: [
        FlutterMap(
          mapController: _ctrl,
          options: MapOptions(
            initialCenter: center,
            initialZoom: widget.zoom,
            minZoom: 3,
            maxZoom: 19,
            backgroundColor: const Color(0xFFEFF6EE),
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onMapReady: () => _ready = true,
            onTap: (_, pt) =>
                widget.onTap(gmaps.LatLng(pt.latitude, pt.longitude)),
          ),
          children: [
            TileLayer(
              urlTemplate: _kOsmTileUrl,
              userAgentPackageName: _kOsmUserAgent,
              maxNativeZoom: 19,
            ),
            MarkerLayer(
              markers: [
                Marker(
                  point: center,
                  width: 44,
                  height: 44,
                  alignment: Alignment.topCenter,
                  child: const Icon(
                    Icons.location_on_rounded,
                    color: Color(0xFFDC2626),
                    size: 40,
                  ),
                ),
              ],
            ),
          ],
        ),
        Positioned(
          left: 8,
          bottom: 8,
          child: _ZoomControls(
            onZoomIn: () => _zoomBy(1),
            onZoomOut: () => _zoomBy(-1),
          ),
        ),
        const OsmAttribution(),
      ],
    );
  }
}

/// Compact OpenStreetMap preview for the location bottom sheet.
class OsmLocationPreviewMap extends StatelessWidget {
  const OsmLocationPreviewMap({
    super.key,
    required this.target,
    this.zoom = 15.5,
  });

  final gmaps.LatLng target;
  final double zoom;

  @override
  Widget build(BuildContext context) {
    final center = LatLng(target.latitude, target.longitude);
    return Stack(
      children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: center,
            initialZoom: zoom,
            minZoom: 3,
            maxZoom: 19,
            backgroundColor: const Color(0xFFEFF6EE),
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
            ),
          ),
          children: [
            TileLayer(
              urlTemplate: _kOsmTileUrl,
              userAgentPackageName: _kOsmUserAgent,
              maxNativeZoom: 19,
            ),
            MarkerLayer(
              markers: [
                Marker(
                  point: center,
                  width: 40,
                  height: 40,
                  alignment: Alignment.topCenter,
                  child: const Icon(
                    Icons.location_on_rounded,
                    color: Color(0xFFDC2626),
                    size: 36,
                  ),
                ),
              ],
            ),
          ],
        ),
        const OsmAttribution(),
      ],
    );
  }
}

class _DeliveryBikeMarker extends StatelessWidget {
  const _DeliveryBikeMarker({required this.bearing});

  final double bearing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: Transform.rotate(
          angle: bearing * (math.pi / 180),
          child: Image.asset(
            AppAssets.rapidoBike,
            width: 44,
            height: 44,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}

class _BadgePin extends StatelessWidget {
  const _BadgePin({
    required this.color,
    required this.icon,
    required this.size,
    required this.iconSize,
  });

  final Color color;
  final IconData icon;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.28),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: iconSize),
    );
  }
}

class _ZoomControls extends StatelessWidget {
  const _ZoomControls({
    required this.onZoomIn,
    required this.onZoomOut,
  });

  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.92),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.10),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ZoomButton(icon: Icons.add_rounded, onTap: onZoomIn),
          const SizedBox(
            width: 24,
            child: Divider(height: 1, color: Color(0xFFE2E8F0)),
          ),
          _ZoomButton(icon: Icons.remove_rounded, onTap: onZoomOut),
        ],
      ),
    );
  }
}

class _ZoomButton extends StatelessWidget {
  const _ZoomButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 30,
        height: 30,
        child: Icon(icon, size: 17, color: AppColors.textPrimary),
      ),
    );
  }
}
