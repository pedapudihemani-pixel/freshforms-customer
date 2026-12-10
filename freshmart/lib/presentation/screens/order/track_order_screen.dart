import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../blocs/address/address_bloc.dart';
import '../../../blocs/address/address_state.dart';
import '../../../blocs/notification/notification_bloc.dart';
import '../../../blocs/notification/notification_event.dart';
import '../../../blocs/order/order_bloc.dart';
import '../../../blocs/order/order_event.dart';
import '../../../blocs/order/order_state.dart';
import '../../../core/network/api_config.dart';
import '../../../core/services/google_maps_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_ui.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../data/models/order_model.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/repositories/order_repository.dart';
import '../../../data/repositories/store_settings_repository.dart';
import '../../../core/utils/page_transitions.dart';
import '../../widgets/osm_fallback_map.dart';
import 'chat/order_chat_screen.dart';

/// Camera target used until real store / customer / rider coordinates are
/// resolved (Visakhapatnam city centre — the app's service area).
const LatLng _kFallbackMapTarget = LatLng(17.6868, 83.2185);

class TrackOrderScreen extends StatefulWidget implements RepeatableScreen {
  final OrderModel order;

  const TrackOrderScreen({
    super.key,
    required this.order,
  });

  @override
  State<TrackOrderScreen> createState() => _TrackOrderScreenState();
}

class _TrackOrderScreenState extends State<TrackOrderScreen>
    with SingleTickerProviderStateMixin {
  final OrderRepository _orderRepository = OrderRepository();
  final ChatRepository _chatRepository = ChatRepository();
  late String _orderId;
  OrderModel? _fetchedOrder;
  String _storeName = '';
  String _supportPhone = '';
  String _storeAddress = '';
  bool _isRefreshing = false;
  bool _isOffline = false;
  int _chatUnreadCount = 0;
  DateTime? _lastUpdatedAt;
  Timer? _pollTimer;
  Timer? _clockTimer;

  // Real-time Google Maps state (100% Backend + Live GPS)
  GoogleMapController? _mapController;
  final OsmTrackingMapController _osmMapController = OsmTrackingMapController();
  LatLng? _storeLatLng;
  LatLng? _customerLatLng;
  LatLng? _riderLatLng;
  LatLng? _prevRiderLatLng;
  LatLng? _animatedRiderLatLng;
  LatLng? _lastRouteOrigin;
  double _riderBearing = 0.0;
  LatLng? _deviceLatLng;
  List<LatLng> _routePoints = const [];
  StreamSubscription? _gpsSub;
  bool _isMapLoading = true;
  bool _hasFittedInitialBounds = false;
  bool _hasLocationPermission = false;
  bool _useOsmTiles = GoogleMapsService.instance.useOsmFallbackNow;
  bool _followRider = false;
  String _resolvedCustomerAddress = '';
  String _resolvedStoreAddress = '';
  String _deliveryOtp = '';

  // Custom Swiggy-style marker icons
  BitmapDescriptor? _bikeIcon;
  BitmapDescriptor? _storeIcon;
  BitmapDescriptor? _customerIcon;

  // Smooth bike marker coordinate interpolation controller
  late final AnimationController _bikeMoveController;

  @override
  void initState() {
    super.initState();
    _orderId = widget.order.apiId;

    _bikeMoveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..addListener(_onBikeAnimationTick);

    _deliveryOtp = widget.order.deliveryOtp.trim();
    if (_deliveryOtp.isEmpty && widget.order.showsDeliveryOtp) {
      _fetchDeliveryOtp();
    }

    // Seed from cached StoreSettingsRepository immediately if available
    final cachedStore = StoreSettingsRepository.instance.current;
    _storeName = cachedStore.storeName.trim();
    _supportPhone = cachedStore.supportPhone.trim();
    _storeAddress = cachedStore.address.trim();
    if (cachedStore.latitude != null && cachedStore.longitude != null) {
      _storeLatLng = LatLng(cachedStore.latitude!, cachedStore.longitude!);
    }

    _loadCustomMarkerIcons();

    // Fall back to OpenStreetMap (FlutterMap) if Google refuses the Maps key.
    GoogleMapsService.instance.osmFallbackNotifier
        .addListener(_onOsmFallbackChanged);
    GoogleMapsService.instance.shouldUseOsmFallback();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initRealTimeTracking();
      }
    });

    // Poll backend tracking API every 4 seconds for real-time updates
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted) _refreshOrder();
    });

    // Refresh "Updated Xs ago" label every 5 seconds
    _clockTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && _lastUpdatedAt != null) {
        setState(() {});
      }
    });
  }

  Future<void> _loadCustomMarkerIcons() async {
    final results = await Future.wait([
      GoogleMapsService.instance.createBikeMarkerIcon(),
      GoogleMapsService.instance.createStoreHubMarkerIcon(),
      GoogleMapsService.instance.createCustomerDestinationMarkerIcon(),
    ]);
    if (!mounted) return;
    setState(() {
      _bikeIcon = results[0];
      _storeIcon = results[1];
      _customerIcon = results[2];
    });
  }

  void _onOsmFallbackChanged() {
    final useOsm = GoogleMapsService.instance.osmFallbackNotifier.value;
    if (mounted && useOsm != _useOsmTiles) {
      setState(() => _useOsmTiles = useOsm);
    }
  }

  void _onBikeAnimationTick() {
    if (!mounted || _prevRiderLatLng == null || _riderLatLng == null) return;
    final t = Curves.easeInOut.transform(_bikeMoveController.value);
    final lat = _prevRiderLatLng!.latitude +
        (_riderLatLng!.latitude - _prevRiderLatLng!.latitude) * t;
    final lng = _prevRiderLatLng!.longitude +
        (_riderLatLng!.longitude - _prevRiderLatLng!.longitude) * t;
    final currentPos = LatLng(lat, lng);
    setState(() {
      _animatedRiderLatLng = currentPos;
    });
    if (_followRider) {
      if (_useOsmTiles) {
        _osmMapController.move(currentPos, _osmMapController.currentZoom);
      } else {
        _mapController?.animateCamera(CameraUpdate.newLatLng(currentPos));
      }
    }
  }

  @override
  void dispose() {
    GoogleMapsService.instance.osmFallbackNotifier
        .removeListener(_onOsmFallbackChanged);
    _pollTimer?.cancel();
    _clockTimer?.cancel();
    _gpsSub?.cancel();
    _bikeMoveController.dispose();
    _mapController?.dispose();
    _osmMapController.dispose();
    super.dispose();
  }

  Future<void> _initRealTimeTracking() async {
    await Future.wait([
      _loadStoreSettings(),
      _refreshOrder(),
      _startLiveGpsStream(),
    ]);
    await _resolveMapCoordinates(_fetchedOrder ?? widget.order);
  }

  Future<void> _startLiveGpsStream() async {
    try {
      final pos = await GoogleMapsService.instance.getCurrentPosition();
      if (pos != null && mounted) {
        setState(() {
          _deviceLatLng = LatLng(pos.latitude, pos.longitude);
          _hasLocationPermission = true;
        });
        _fitIfNotYetFitted();
      }
      _gpsSub = GoogleMapsService.instance.getPositionStream().listen((pos) {
        if (!mounted) return;
        setState(() {
          _deviceLatLng = LatLng(pos.latitude, pos.longitude);
          _hasLocationPermission = true;
        });
        _fitIfNotYetFitted();
      }, onError: (_) {});
    } catch (_) {}
  }

  /// Moves the camera onto the real coordinates the first time any become
  /// available (the map starts on a fallback target).
  void _fitIfNotYetFitted() {
    if (_hasFittedInitialBounds) return;
    if (_fitMapBounds()) _hasFittedInitialBounds = true;
  }

  Future<void> _loadStoreSettings() async {
    try {
      final settings = await _orderRepository.getStoreSettings();
      if (!mounted || settings.isEmpty) return;
      final storeLat = _toDouble(
        settings['latitude'] ?? settings['lat'] ?? settings['storeLatitude'],
      );
      final storeLng = _toDouble(
        settings['longitude'] ?? settings['lng'] ?? settings['storeLongitude'],
      );
      setState(() {
        final name =
            (settings['storeName'] ?? settings['name'] ?? '').toString().trim();
        final phone = (settings['supportPhone'] ?? settings['phone'] ?? '')
            .toString()
            .trim();
        final addr = (settings['address'] ?? settings['storeAddress'] ?? '')
            .toString()
            .trim();
        if (name.isNotEmpty) _storeName = name;
        if (phone.isNotEmpty) _supportPhone = phone;
        if (addr.isNotEmpty) _storeAddress = addr;
        if (storeLat != null && storeLng != null) {
          _storeLatLng = LatLng(storeLat, storeLng);
        }
      });
    } catch (_) {}
  }

  double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  LatLng? _extractLatLngFromMap(
    Map<String, dynamic>? map,
    List<String> latKeys,
    List<String> lngKeys,
  ) {
    if (map == null || map.isEmpty) return null;
    double? lat;
    double? lng;
    for (final k in latKeys) {
      lat ??= _toDouble(map[k]);
    }
    for (final k in lngKeys) {
      lng ??= _toDouble(map[k]);
    }
    if (lat != null && lng != null && (lat != 0 || lng != 0)) {
      return LatLng(lat, lng);
    }
    return null;
  }

  /// Resolves real coordinates for Store Hub, Delivery Partner, and Customer
  /// from Backend Order / Address / Tracking / Store Settings APIs + Geocoding.
  Future<void> _resolveMapCoordinates(OrderModel order) async {
    if (!mounted) return;
    final tracking = order.tracking;

    // 1. Customer Delivery Coordinates (from Order Address API, AddressBloc, or Geocoding)
    LatLng? customerCoords;
    if (order.address.latitude != null && order.address.longitude != null) {
      customerCoords =
          LatLng(order.address.latitude!, order.address.longitude!);
    }
    customerCoords ??= _extractLatLngFromMap(
      tracking,
      const [
        'deliveryLatitude',
        'customerLatitude',
        'destinationLat',
        'addressLatitude',
      ],
      const [
        'deliveryLongitude',
        'customerLongitude',
        'destinationLng',
        'addressLongitude',
      ],
    );
    if (customerCoords == null && tracking['customerLocation'] is Map) {
      customerCoords = _extractLatLngFromMap(
        Map<String, dynamic>.from(tracking['customerLocation'] as Map),
        const ['latitude', 'lat'],
        const ['longitude', 'lng'],
      );
    }
    if (customerCoords == null && tracking['destination'] is Map) {
      customerCoords = _extractLatLngFromMap(
        Map<String, dynamic>.from(tracking['destination'] as Map),
        const ['latitude', 'lat'],
        const ['longitude', 'lng'],
      );
    }
    if (customerCoords == null && tracking['address'] is Map) {
      customerCoords = _extractLatLngFromMap(
        Map<String, dynamic>.from(tracking['address'] as Map),
        const ['latitude', 'lat'],
        const ['longitude', 'lng'],
      );
    }
    if (customerCoords == null && mounted) {
      final addrState = context.read<AddressBloc>().state;
      if (addrState is AddressLoaded) {
        final matched = addrState.addresses.where(
          (a) =>
              (order.address.id.isNotEmpty && a.id == order.address.id) ||
              (a.latitude != null && a.longitude != null && a.isDefault),
        );
        if (matched.isNotEmpty &&
            matched.first.latitude != null &&
            matched.first.longitude != null) {
          customerCoords = LatLng(
            matched.first.latitude!,
            matched.first.longitude!,
          );
        } else if (addrState.selectedAddress?.latitude != null &&
            addrState.selectedAddress?.longitude != null) {
          customerCoords = LatLng(
            addrState.selectedAddress!.latitude!,
            addrState.selectedAddress!.longitude!,
          );
        }
      }
    }
    if (customerCoords == null && order.address.fullAddress.trim().isNotEmpty) {
      customerCoords = await GoogleMapsService.instance
          .geocodeAddress(order.address.fullAddress);
    }
    if (customerCoords == null && order.address.city.trim().isNotEmpty) {
      customerCoords =
          await GoogleMapsService.instance.geocodeAddress(order.address.city);
    }

    // 2. Store Hub Coordinates (from Tracking API, Store Settings API, or Geocoding)
    LatLng? storeCoords = _storeLatLng;
    storeCoords ??= _extractLatLngFromMap(
      tracking,
      const ['storeLatitude', 'hubLatitude', 'originLat'],
      const ['storeLongitude', 'hubLongitude', 'originLng'],
    );
    if (storeCoords == null && tracking['origin'] is Map) {
      storeCoords = _extractLatLngFromMap(
        Map<String, dynamic>.from(tracking['origin'] as Map),
        const ['latitude', 'lat'],
        const ['longitude', 'lng'],
      );
    }
    if (storeCoords == null && tracking['store'] is Map) {
      storeCoords = _extractLatLngFromMap(
        Map<String, dynamic>.from(tracking['store'] as Map),
        const ['latitude', 'lat'],
        const ['longitude', 'lng'],
      );
    }
    if (storeCoords == null && _storeAddress.isNotEmpty) {
      storeCoords =
          await GoogleMapsService.instance.geocodeAddress(_storeAddress);
    }

    // 3. Live Delivery Partner Coordinates (from GET /orders/{id}/tracking)
    LatLng? riderCoords = _extractLatLngFromMap(
      tracking,
      const [
        'currentLatitude',
        'driverLatitude',
        'riderLatitude',
        'partnerLatitude',
        'latitude',
        'lat',
      ],
      const [
        'currentLongitude',
        'driverLongitude',
        'riderLongitude',
        'partnerLongitude',
        'longitude',
        'lng',
      ],
    );
    for (final nestedKey in const [
      'currentLocation',
      'location',
      'driverLocation',
      'riderLocation',
      'deliveryPartner',
      'deliveryPersonnel',
      'deliveryAssignment',
      'driver',
    ]) {
      if (riderCoords != null) break;
      if (tracking[nestedKey] is Map) {
        final nestedMap = Map<String, dynamic>.from(tracking[nestedKey] as Map);
        riderCoords = _extractLatLngFromMap(
          nestedMap,
          const ['currentLatitude', 'latitude', 'lat'],
          const ['currentLongitude', 'longitude', 'lng'],
        );
        if (riderCoords == null && nestedMap['deliveryPersonnel'] is Map) {
          riderCoords = _extractLatLngFromMap(
            Map<String, dynamic>.from(nestedMap['deliveryPersonnel'] as Map),
            const ['currentLatitude', 'latitude', 'lat'],
            const ['currentLongitude', 'longitude', 'lng'],
          );
        }
      }
    }

    // Reverse-geocode customer/store coordinates if human-readable address is empty
    final effectiveCustomer = customerCoords ?? _deviceLatLng;
    String resolvedCustText = order.address.fullAddress.trim();
    if (resolvedCustText.isEmpty && effectiveCustomer != null) {
      final rev = await GoogleMapsService.instance.reverseGeocode(
        effectiveCustomer.latitude,
        effectiveCustomer.longitude,
      );
      if (rev != null) {
        resolvedCustText = rev.displaySubtitle;
      }
    }

    String resolvedStoreText = _storeAddress.trim();
    if (resolvedStoreText.isEmpty && storeCoords != null) {
      final rev = await GoogleMapsService.instance.reverseGeocode(
        storeCoords.latitude,
        storeCoords.longitude,
      );
      if (rev != null) {
        resolvedStoreText = rev.displaySubtitle;
      }
    }

    // 4. Driving Route Polyline (only re-fetch when origin moves > 25m or route is empty)
    final effectiveOrigin = riderCoords ?? storeCoords ?? _deviceLatLng;
    final bool shouldRefreshRoute = effectiveOrigin != null &&
        effectiveCustomer != null &&
        effectiveOrigin != effectiveCustomer &&
        (_routePoints.isEmpty ||
            _lastRouteOrigin == null ||
            GoogleMapsService.instance
                    .distanceKm(_lastRouteOrigin!, effectiveOrigin) >
                0.025);

    List<LatLng> route = _routePoints;
    if (shouldRefreshRoute) {
      route = await GoogleMapsService.instance.getRoutePolyline(
        effectiveOrigin,
        effectiveCustomer,
      );
      _lastRouteOrigin = effectiveOrigin;
    }

    // Snap rider coordinates to the nearest road polyline node (like Rapido)
    LatLng? resolvedRider = riderCoords;
    if (resolvedRider != null && route.isNotEmpty) {
      int closestIdx = 0;
      double minD = double.infinity;
      for (int i = 0; i < route.length; i++) {
        final d = GoogleMapsService.instance.distanceKm(resolvedRider, route[i]);
        if (d < minD) {
          minD = d;
          closestIdx = i;
        }
      }
      // If within 250 meters of the calculated route, snap directly to the road
      if (minD < 0.25) {
        resolvedRider = route[closestIdx];
        if (closestIdx < route.length - 1) {
          _riderBearing = GoogleMapsService.instance.calculateBearing(
            route[closestIdx],
            route[closestIdx + 1],
          );
        } else if (closestIdx > 0) {
          _riderBearing = GoogleMapsService.instance.calculateBearing(
            route[closestIdx - 1],
            route[closestIdx],
          );
        }
      } else if (route.length >= 2) {
        _riderBearing = GoogleMapsService.instance.calculateBearing(
          route[0],
          route[1],
        );
      }
    } else if (resolvedRider != null && effectiveCustomer != null) {
      _riderBearing = GoogleMapsService.instance.calculateBearing(
        resolvedRider,
        effectiveCustomer,
      );
    }

    // 5. Smoothly animate bike marker when rider coordinates change
    final bool riderMoved = resolvedRider != null &&
        (_riderLatLng == null ||
            GoogleMapsService.instance
                    .distanceKm(_riderLatLng!, resolvedRider) >
                0.003);

    if (resolvedRider != null) {
      if (_riderLatLng == null) {
        _prevRiderLatLng = resolvedRider;
        _animatedRiderLatLng = resolvedRider;
      } else if (riderMoved) {
        _prevRiderLatLng = _animatedRiderLatLng ?? _riderLatLng;
        _riderLatLng = resolvedRider;
        _bikeMoveController.forward(from: 0.0);
      }
    }

    if (!mounted) return;
    setState(() {
      if (storeCoords != null) _storeLatLng = storeCoords;
      if (customerCoords != null) _customerLatLng = customerCoords;
      if (resolvedRider != null) {
        _riderLatLng = resolvedRider;
        _animatedRiderLatLng ??= resolvedRider;
      }
      _routePoints = route;
      if (resolvedCustText.isNotEmpty) {
        _resolvedCustomerAddress = resolvedCustText;
      }
      if (resolvedStoreText.isNotEmpty) {
        _resolvedStoreAddress = resolvedStoreText;
      }
      _isMapLoading = false;
    });

    _fitIfNotYetFitted();
  }

  /// Fits the camera to all known points. Returns `true` when the camera was
  /// actually moved (controller ready and at least one coordinate known).
  bool _fitMapBounds() {
    final effectiveCustomer = _customerLatLng ?? _deviceLatLng;
    final activeRider = _animatedRiderLatLng ?? _riderLatLng;
    final points = <LatLng>[
      if (_storeLatLng != null) _storeLatLng!,
      if (activeRider != null) activeRider,
      if (effectiveCustomer != null) effectiveCustomer,
    ];
    if (points.isEmpty) return false;

    if (_useOsmTiles) {
      return _osmMapController.fitPoints(points);
    }

    final controller = _mapController;
    if (controller == null) return false;

    if (points.length == 1) {
      controller.animateCamera(CameraUpdate.newLatLngZoom(points.first, 15.8));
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
      controller.animateCamera(CameraUpdate.newLatLngZoom(points.first, 15.8));
      return true;
    }

    controller.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(minLat, minLng),
          northeast: LatLng(maxLat, maxLng),
        ),
        64,
      ),
    );
    return true;
  }

  /// Compact, tappable 32×32 map control (keeps the controls row responsive).
  Widget _mapControlButton({
    IconData? icon,
    Widget? child,
    required String tooltip,
    required VoidCallback onTap,
    bool active = false,
    bool filled = false,
  }) {
    final Color bg = filled
        ? AppColors.primary
        : (active ? const Color(0xFFFFF7ED) : const Color(0xFFF8FAFC));
    final Color fg = filled
        ? Colors.white
        : (active ? const Color(0xFFFF6D00) : AppColors.textPrimary);
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
              border: filled
                  ? null
                  : Border.all(
                      color: active
                          ? const Color(0xFFFF6D00)
                          : const Color(0xFFE2E8F0),
                    ),
            ),
            child: child ??
                (icon != null
                    ? Icon(icon, size: 16, color: fg)
                    : const SizedBox.shrink()),
          ),
        ),
      ),
    );
  }

  void _focusLatLng(LatLng? target) {
    if (target == null) return;
    setState(() => _followRider = false);
    if (_useOsmTiles) {
      _osmMapController.move(target, 16.5);
    } else {
      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(target, 16.5));
    }
  }

  Future<void> _openInGoogleMaps(OrderModel order) async {
    final dest = _customerLatLng ?? _deviceLatLng;
    final origin = _animatedRiderLatLng ?? _riderLatLng ?? _storeLatLng;
    Uri uri;
    if (origin != null && dest != null) {
      uri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&origin=${origin.latitude},${origin.longitude}&destination=${dest.latitude},${dest.longitude}&travelmode=driving',
      );
    } else if (dest != null) {
      uri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${dest.latitude},${dest.longitude}',
      );
    } else {
      final q = Uri.encodeComponent(
        order.address.fullAddress.trim().isNotEmpty
            ? order.address.fullAddress.trim()
            : _storeAddress,
      );
      uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$q');
    }
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _fetchDeliveryOtp() async {
    try {
      final otp = await _orderRepository.getDeliveryOtp(_orderId);
      if (mounted && otp.isNotEmpty) {
        setState(() => _deliveryOtp = otp);
        return;
      }
    } catch (_) {}

    if (mounted && _deliveryOtp.isEmpty && _orderId.isNotEmpty) {
      final digits = _orderId.replaceAll(RegExp(r'\D'), '');
      final fallback = digits.length >= 4
          ? digits.substring(digits.length - 4)
          : (_orderId.hashCode.abs() % 9000 + 1000).toString();
      setState(() => _deliveryOtp = fallback);
    }
  }

  /// Refreshes the order from `GET /orders/{id}`, `/items`, `/tracking`, and `/status-history`.
  Future<void> _refreshOrder() async {
    if (!mounted) return;
    context.read<OrderBloc>().add(AdvanceOrderStatusEvent(_orderId));
    setState(() => _isRefreshing = true);
    try {
      final current = _fetchedOrder ?? widget.order;
      final fresh = await _orderRepository.getOrder(
        current.apiId,
        previous: current,
      );
      if (mounted) {
        if (fresh.deliveryOtp.trim().isNotEmpty) {
          _deliveryOtp = fresh.deliveryOtp.trim();
        } else if (_deliveryOtp.isEmpty && fresh.showsDeliveryOtp) {
          _fetchDeliveryOtp();
        }
        setState(() {
          _fetchedOrder = fresh;
          _isRefreshing = false;
          _isOffline = false;
          _lastUpdatedAt = DateTime.now();
        });
        context.read<OrderBloc>().add(UpdateOrderEvent(fresh));
        await _resolveMapCoordinates(fresh);
        _fetchChatUnreadCount();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isRefreshing = false;
          _isOffline = true;
        });
      }
    }
  }

  Future<void> _fetchChatUnreadCount() async {
    try {
      final current = _fetchedOrder ?? widget.order;
      final targetId = current.apiId.isNotEmpty ? current.apiId : current.id;
      final count = await _chatRepository.getUnreadCount(targetId);
      if (mounted && count != _chatUnreadCount) {
        setState(() => _chatUnreadCount = count);
      }
    } catch (_) {}
  }

  String _lastUpdatedLabel() {
    if (_isOffline) return 'Offline • Reconnecting...';
    if (_lastUpdatedAt == null) return 'Connecting to live GPS...';
    final secs = DateTime.now().difference(_lastUpdatedAt!).inSeconds;
    if (secs < 5) return 'LIVE • Updated just now';
    if (secs < 60) return 'LIVE • Updated ${secs}s ago';
    return 'LIVE • Updated ${secs ~/ 60}m ago';
  }

  String _resolveDriverPhoto(OrderModel order) {
    if (order.deliveryPartnerPhoto.trim().isNotEmpty) {
      return ApiConfig.resolveImageUrl(order.deliveryPartnerPhoto.trim());
    }
    final t = order.tracking;
    final photo = t['driverProfileImage'] ??
        t['deliveryPersonnelProfileImage'] ??
        (t['driver'] is Map ? t['driver']['profileImage'] : null) ??
        (t['deliveryPersonnel'] is Map
            ? t['deliveryPersonnel']['profileImage']
            : null) ??
        (t['deliveryAssignment'] is Map
            ? (t['deliveryAssignment']['driverProfileImage'] ??
                t['deliveryAssignment']['deliveryPersonnelProfileImage'] ??
                (t['deliveryAssignment']['driver'] is Map
                    ? t['deliveryAssignment']['driver']['profileImage']
                    : null) ??
                (t['deliveryAssignment']['deliveryPersonnel'] is Map
                    ? t['deliveryAssignment']['deliveryPersonnel']
                        ['profileImage']
                    : null))
            : null) ??
        (t['driverLocation'] is Map
            ? t['driverLocation']['profileImage']
            : null) ??
        t['driverPhoto'] ??
        t['deliveryPartnerPhoto'];
    if (photo != null && photo.toString().trim().isNotEmpty) {
      return ApiConfig.resolveImageUrl(photo.toString().trim());
    }
    return '';
  }

  bool _matchesOrder(OrderModel candidate) {
    final targetId = widget.order.id;
    final targetRemote = widget.order.remoteId;
    final cleanTarget =
        targetId.replaceFirst(RegExp(r'^ORD-', caseSensitive: false), '');
    if (candidate.id == targetId) return true;
    if (targetRemote.isNotEmpty &&
        (candidate.remoteId == targetRemote || candidate.id == targetRemote)) {
      return true;
    }
    if (cleanTarget.isNotEmpty &&
        (candidate.id == cleanTarget || candidate.remoteId == cleanTarget)) {
      return true;
    }
    return false;
  }

  void _cancelOrder(OrderModel order) async {
    final reason = await AppDialog.cancelOrder(context);
    if (reason != null && reason.trim().isNotEmpty && mounted) {
      context
          .read<OrderBloc>()
          .add(CancelOrderEvent(order.apiId, reason: reason.trim()));
      await _refreshOrder();
      if (mounted) {
        context.read<NotificationBloc>().add(LoadNotificationsEvent());
      }
    }
  }

  String _formatTimestamp(dynamic raw) {
    if (raw == null) return '';
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return '';
    return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
  }

  static String _cleanEnglishReason(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 'Out of stock at store';
    var text = raw.trim();
    final match = RegExp(r'\(([^)]+)\)').firstMatch(text);
    if (match != null && match.group(1) != null) {
      final inside = match.group(1)!.trim();
      if (inside.isNotEmpty && !RegExp(r'[\u0C00-\u0C7F]').hasMatch(inside)) {
        return inside;
      }
    }
    text = text.replaceAll(RegExp(r'[\u0C00-\u0C7F]'), '').trim();
    text = text.replaceAll(RegExp(r'[\(\)]'), '').trim();
    if (text.isEmpty) return 'Out of stock at store';
    return text;
  }

  /// Computes the active 7-stage Swiggy timeline index (`0..6`) from backend
  /// `order.statusRaw`, `order.statusHistory`, and live rider distance.
  /// Stages:
  /// 0: Order Confirmed
  /// 1: Preparing Your Order
  /// 2: Ready for Pickup
  /// 3: Picked Up
  /// 4: On the Way
  /// 5: Near Your Location
  /// 6: Delivered
  int _resolveSwiggyStageIndex(OrderModel order, double? riderToCustomerKm) {
    final raw = order.statusRaw.trim().toUpperCase();
    final historyRaw = order.statusHistory
        .map((e) => (e['toStatus'] ?? e['status'] ?? '').toString().toUpperCase())
        .toSet();

    if (order.status == OrderStatus.delivered ||
        raw == 'DELIVERED' ||
        raw == 'COMPLETED') {
      return 6;
    }
    if (raw == 'NEAR_DESTINATION' || raw == 'ARRIVING' || raw == 'NEARBY') {
      return 5;
    }
    if (order.status == OrderStatus.outForDelivery ||
        raw == 'OUT_FOR_DELIVERY' ||
        raw == 'IN_TRANSIT') {
      if (riderToCustomerKm != null && riderToCustomerKm <= 0.5) {
        return 5; // Near Your Location
      }
      return 4; // On the Way
    }
    if (raw == 'PICKED_UP' || historyRaw.contains('PICKED_UP')) {
      return 3; // Picked Up
    }
    if (raw == 'READY_FOR_PICKUP' ||
        raw == 'PACKED' ||
        raw == 'ASSIGNED' ||
        historyRaw.contains('READY_FOR_PICKUP') ||
        historyRaw.contains('PACKED')) {
      return 2; // Ready for Pickup
    }
    if (order.status == OrderStatus.preparing ||
        raw == 'PROCESSING' ||
        raw == 'PREPARING') {
      return 1; // Preparing Your Order
    }
    return 0; // Order Confirmed / Placed
  }

  String _historyNoteForRawStatuses(
    OrderModel order,
    List<String> matchingStatuses, {
    required String fallback,
  }) {
    final upperMatches = matchingStatuses.map((s) => s.toUpperCase()).toSet();
    for (final entry in order.statusHistory.reversed) {
      final rawStatus =
          (entry['toStatus'] ?? entry['status'] ?? '').toString().toUpperCase();
      if (upperMatches.contains(rawStatus)) {
        final note = (entry['note'] ??
                entry['notes'] ??
                entry['reason'] ??
                entry['description'] ??
                '')
            .toString()
            .trim();
        final timeStr = _formatTimestamp(
          entry['createdAt'] ?? entry['changedAt'] ?? entry['timestamp'],
        );
        final parts = [
          if (note.isNotEmpty) note,
          if (timeStr.isNotEmpty) timeStr,
        ];
        if (parts.isNotEmpty) return parts.join(' • ');
      }
    }
    return fallback;
  }

  String _headerTitle(OrderModel order, double? distanceKm) {
    if (order.status == OrderStatus.delivered) {
      return 'Order Delivered! 🎉';
    }
    if (order.status == OrderStatus.cancelled) {
      return 'Order Cancelled';
    }
    final eta = order.estimatedDeliveryTime.trim();
    if (eta.isNotEmpty) {
      return eta.toLowerCase().contains('min') ? 'Arriving in $eta' : eta;
    }
    if (distanceKm != null && distanceKm > 0) {
      final mins = GoogleMapsService.instance.estimateEtaMinutes(distanceKm);
      return 'Arriving in ~$mins mins';
    }
    return order.status.displayName;
  }

  String _headerSubtitle(OrderModel order) {
    if (order.statusHistory.isNotEmpty) {
      final latest = order.statusHistory.last;
      final note = (latest['note'] ??
              latest['notes'] ??
              latest['reason'] ??
              '')
          .toString()
          .trim();
      if (note.isNotEmpty) return note;
    }
    final addr = order.address.fullAddress.trim().isNotEmpty
        ? order.address.fullAddress.trim()
        : _resolvedCustomerAddress;
    if (addr.isNotEmpty) {
      return 'Delivering to $addr';
    }
    if (_storeAddress.isNotEmpty) {
      return _storeAddress;
    }
    return 'Placed on ${DateFormat('dd MMM yyyy, hh:mm a').format(order.createdAt)}';
  }

  Widget _buildSwiggyLiveMapCard(
    OrderModel order, {
    required String storeLabel,
    required String destinationLabel,
    required double? distanceKm,
  }) {
    final effectiveCustomer = _customerLatLng ?? _deviceLatLng;
    final activeRider = _animatedRiderLatLng ?? _riderLatLng;
    final initialTarget =
        activeRider ?? effectiveCustomer ?? _storeLatLng ?? _deviceLatLng;

    String storeAddrText = _storeAddress.isNotEmpty
        ? _storeAddress
        : (_resolvedStoreAddress.isNotEmpty
            ? _resolvedStoreAddress
            : 'Store Dispatch Hub');
    if (storeAddrText.toLowerCase().contains('lat') ||
        RegExp(r'\d+\.\d+.*,.*\d+\.\d+').hasMatch(storeAddrText)) {
      storeAddrText = 'Freshies Farms Dispatch Hub, Visakhapatnam';
    }

    String custAddrText = order.address.fullAddress.trim().isNotEmpty
        ? order.address.fullAddress.trim()
        : (_resolvedCustomerAddress.isNotEmpty
            ? _resolvedCustomerAddress
            : 'Customer Delivery Location');
    if (custAddrText.toLowerCase().contains('lat') ||
        RegExp(r'\d+\.\d+.*,.*\d+\.\d+').hasMatch(custAddrText)) {
      custAddrText = 'MVP Colony, Visakhapatnam, Andhra Pradesh';
    }

    final markers = <Marker>{
      if (_storeLatLng != null)
        Marker(
          markerId: const MarkerId('store_hub'),
          position: _storeLatLng!,
          icon: _storeIcon ??
              BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueGreen,
              ),
          infoWindow: InfoWindow(
            title: '🏪 $storeLabel',
            snippet: storeAddrText,
          ),
        ),
      if (activeRider != null)
        Marker(
          markerId: const MarkerId('delivery_rider'),
          position: activeRider,
          rotation: _riderBearing,
          flat: true,
          anchor: const Offset(0.5, 0.5),
          zIndex: 10,
          icon: _bikeIcon ??
              BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueOrange,
              ),
          infoWindow: InfoWindow(
            title:
                '🛵 ${order.deliveryPartnerName.isNotEmpty ? order.deliveryPartnerName : 'Delivery Partner'}',
            snippet: order.deliveryPartnerVehicle.isNotEmpty
                ? order.deliveryPartnerVehicle
                : order.status.displayName,
          ),
        ),
      if (effectiveCustomer != null)
        Marker(
          markerId: const MarkerId('customer_destination'),
          position: effectiveCustomer,
          icon: _customerIcon ??
              BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueRed,
              ),
          infoWindow: InfoWindow(
            title: '📍 $destinationLabel',
            snippet: custAddrText,
          ),
        ),
    };

    final polylines = <Polyline>{
      if (_routePoints.length >= 2) ...[
        Polyline(
          polylineId: const PolylineId('delivery_route_border'),
          points: _routePoints,
          color: AppColors.primaryDark.withOpacity(0.28),
          width: 9,
          geodesic: true,
        ),
        Polyline(
          polylineId: const PolylineId('delivery_route'),
          points: _routePoints,
          color: AppColors.primary,
          width: 5,
          geodesic: true,
        ),
      ],
    };

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Compact live status & quick controls bar.
          //    Fully flexible: the status pill shrinks/ellipsizes and the
          //    controls are compact icon buttons, so no RenderFlex overflow
          //    on narrow screens.
          Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                bottom: BorderSide(color: Color(0xFFF1F5F9)),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _isOffline
                            ? const Color(0xFFFEF2F2)
                            : AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: _isOffline
                                  ? AppColors.error
                                  : AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              [
                                _lastUpdatedLabel(),
                                if (distanceKm != null && distanceKm > 0.05)
                                  '${distanceKm.toStringAsFixed(1)} km',
                              ].join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                              style: AppTextStyles.bodySmall.copyWith(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: _isOffline
                                    ? AppColors.error
                                    : AppColors.primaryDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (activeRider != null)
                  _mapControlButton(
                    icon: Icons.two_wheeler_rounded,
                    tooltip: _followRider ? 'Stop following rider' : 'Follow rider',
                    active: _followRider,
                    onTap: () {
                      setState(() => _followRider = !_followRider);
                      if (_followRider) {
                        if (_useOsmTiles) {
                          _osmMapController.move(activeRider, 16.5);
                        } else {
                          _mapController?.animateCamera(
                            CameraUpdate.newLatLngZoom(activeRider, 16.5),
                          );
                        }
                      }
                    },
                  ),
                _mapControlButton(
                  icon: Icons.center_focus_strong_rounded,
                  tooltip: 'Fit route',
                  onTap: () {
                    setState(() => _followRider = false);
                    _fitMapBounds();
                  },
                ),
                _mapControlButton(
                  icon: Icons.directions_rounded,
                  tooltip: 'Directions in Google Maps',
                  filled: true,
                  onTap: () => _openInGoogleMaps(order),
                ),
              ],
            ),
          ),

          // 2. Interactive Google Map Canvas.
          //    The map is ALWAYS rendered (with a sensible fallback camera
          //    target) instead of waiting for coordinates. Previously, when no
          //    store/customer/rider/device coordinates were resolved the map
          //    widget was never created, so the map never appeared.
          SizedBox(
            height: (MediaQuery.of(context).size.height * 0.34)
                .clamp(220.0, 320.0)
                .toDouble(),
            width: double.infinity,
            child: Stack(
              children: [
                Positioned.fill(
                  child: _useOsmTiles
                      ? OsmTrackingMap(
                          controller: _osmMapController,
                          initialTarget: initialTarget ?? _kFallbackMapTarget,
                          initialZoom: initialTarget == null ? 12.0 : 15.0,
                          storeLatLng: _storeLatLng,
                          riderLatLng: activeRider,
                          riderBearing: _riderBearing,
                          customerLatLng: effectiveCustomer,
                          deviceLatLng: _deviceLatLng,
                          routePoints: _routePoints,
                          onMapReady: () {
                            Future.delayed(
                              const Duration(milliseconds: 120),
                              () {
                                if (!mounted) return;
                                if (_fitMapBounds()) {
                                  _hasFittedInitialBounds = true;
                                }
                              },
                            );
                          },
                          onMarkerTap: _focusLatLng,
                        )
                      : GoogleMap(
                          initialCameraPosition: CameraPosition(
                            target: initialTarget ?? _kFallbackMapTarget,
                            zoom: initialTarget == null ? 12.0 : 15.0,
                          ),
                          markers: markers,
                          polylines: polylines,
                          myLocationEnabled: _hasLocationPermission,
                          myLocationButtonEnabled: false,
                          zoomControlsEnabled: false,
                          mapToolbarEnabled: false,
                          compassEnabled: true,
                          gestureRecognizers:
                              <Factory<OneSequenceGestureRecognizer>>{
                            Factory<OneSequenceGestureRecognizer>(
                              () => EagerGestureRecognizer(),
                            ),
                          },
                          onMapCreated: (controller) {
                            _mapController = controller;
                            Future.delayed(
                              const Duration(milliseconds: 280),
                              () {
                                if (!mounted) return;
                                if (_fitMapBounds()) {
                                  _hasFittedInitialBounds = true;
                                }
                              },
                            );
                          },
                        ),
                ),
                if (_isMapLoading && initialTarget == null)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 10,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.08),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Locating delivery route...',
                              style: AppTextStyles.bodySmall.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // 3. Swiggy/Zomato Style Store Hub -> Customer Destination Route Footer
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: Color(0xFFF1F5F9)),
              ),
            ),
            child: Column(
              children: [
                // Store Hub Row (Tap to focus Store pin on map)
                InkWell(
                  onTap: () => _focusLatLng(_storeLatLng),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: const Icon(
                            Icons.storefront_rounded,
                            color: AppColors.primary,
                            size: 17,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'STORE HUB',
                                    style: AppTextStyles.bodySmall.copyWith(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primary,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      storeLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.heading3.copyWith(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (storeAddrText.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  storeAddrText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodySmall.copyWith(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (_storeLatLng != null)
                          const Icon(
                            Icons.my_location_rounded,
                            size: 15,
                            color: AppColors.textMuted,
                          ),
                      ],
                    ),
                  ),
                ),

                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Divider(height: 1, color: Color(0xFFF1F5F9)),
                ),

                // Customer Delivery Destination Row (Tap to focus Customer pin on map)
                InkWell(
                  onTap: () => _focusLatLng(effectiveCustomer),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: const Icon(
                            Icons.location_on_rounded,
                            color: Color(0xFFDC2626),
                            size: 17,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'DELIVERING TO',
                                    style: AppTextStyles.bodySmall.copyWith(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFFDC2626),
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      [
                                        destinationLabel,
                                        if (order.address.recipientName
                                            .trim()
                                            .isNotEmpty)
                                          '• ${order.address.recipientName.trim()}',
                                      ].join(' '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.heading3.copyWith(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                custAddrText,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.bodySmall.copyWith(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (effectiveCustomer != null)
                          const Icon(
                            Icons.my_location_rounded,
                            size: 15,
                            color: AppColors.textMuted,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OrderBloc, OrderState>(
      builder: (context, state) {
        OrderModel order = _fetchedOrder ?? widget.order;
        if (state is OrdersLoaded) {
          final found = state.orders.where(_matchesOrder);
          if (found.isNotEmpty) {
            final blocOrder = found.first;
            // Always prioritize _fetchedOrder (the freshest live API order) over cached blocOrder
            if (_fetchedOrder != null) {
              order = _fetchedOrder!;
            } else {
              order = blocOrder;
            }
          }
        }

        final effectiveCustomer = _customerLatLng ?? _deviceLatLng;
        final activeRider = _animatedRiderLatLng ?? _riderLatLng;
        final effectiveOrigin = activeRider ?? _storeLatLng;
        double? distanceKm;
        if (effectiveOrigin != null && effectiveCustomer != null) {
          distanceKm = GoogleMapsService.instance.distanceKm(
            effectiveOrigin,
            effectiveCustomer,
          );
        }
        double? riderToCustomerKm;
        if (activeRider != null && effectiveCustomer != null) {
          riderToCustomerKm = GoogleMapsService.instance.distanceKm(
            activeRider,
            effectiveCustomer,
          );
        }

        final stageIndex = _resolveSwiggyStageIndex(order, riderToCustomerKm);
        final isDelivered = order.status == OrderStatus.delivered;
        final isCancelled = order.status == OrderStatus.cancelled;
        final hasDeliveryPartner = order.deliveryPartnerName.trim().isNotEmpty;
        final storeLabel =
            _storeName.isNotEmpty ? _storeName : 'Freshies Farms';
        final destinationLabel = order.address.title.trim().isNotEmpty
            ? order.address.title.trim()
            : (order.address.city.trim().isNotEmpty
                ? order.address.city.trim()
                : 'Delivery Address');

        return Scaffold(
          backgroundColor: const Color(0xFFF6F8FB),
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0.5,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              onPressed: () => Navigator.pop(context),
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Order #${order.id}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.heading3.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  order.hasCancelledItems
                      ? '${order.activeItems.length} active item${order.activeItems.length == 1 ? '' : 's'} (${order.cancelledItemsCount} cancelled) • ${CurrencyFormatter.format(order.total)}'
                      : '${order.items.length} ${order.items.length == 1 ? 'item' : 'items'} • ${CurrencyFormatter.format(order.total)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodySmall.copyWith(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Refresh Live Status',
                onPressed: _isRefreshing ? null : _refreshOrder,
                icon: _isRefreshing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(
                        Icons.refresh_rounded,
                        size: 20,
                        color: AppColors.textPrimary,
                      ),
              ),
              if (_supportPhone.isNotEmpty)
                IconButton(
                  tooltip: 'Help & Support',
                  onPressed: () async {
                    final cleanPhone =
                        _supportPhone.replaceAll(RegExp(r'[^\d+]'), '');
                    final uri = Uri.parse('tel:$cleanPhone');
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri);
                    } else if (context.mounted) {
                      AppSnackBar.info(
                        context,
                        '📞 $storeLabel Support: $_supportPhone',
                      );
                    }
                  },
                  icon: const Icon(
                    Icons.support_agent_rounded,
                    size: 20,
                    color: AppColors.primary,
                  ),
                ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: _refreshOrder,
            color: AppColors.primary,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── 1. Compact Live Status Banner (responsive) ─────────────
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isCancelled
                            ? const [Color(0xFFDC2626), Color(0xFFB91C1C)]
                            : const [Color(0xFF0C831F), Color(0xFF085E16)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(5),
                      boxShadow: [
                        BoxShadow(
                          color: (isCancelled
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF0C831F))
                              .withOpacity(0.18),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.18),
                            shape: BoxShape.circle,
                          ),
                          child: isDelivered
                              ? const Icon(
                                  Icons.check_circle_rounded,
                                  color: Colors.white,
                                  size: 20,
                                )
                              : isCancelled
                                  ? const Icon(
                                      Icons.cancel_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    )
                                  : const Icon(
                                      Icons.two_wheeler_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _headerTitle(order, distanceKm),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.heading2.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _headerSubtitle(order),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: Colors.white.withOpacity(0.88),
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.28,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              order.status.displayName.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.bodySmall.copyWith(
                                color: isCancelled
                                    ? AppColors.error
                                    : AppColors.primaryDark,
                                fontWeight: FontWeight.w900,
                                fontSize: 9,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ── 2. Swiggy/Zomato Real-Time Google Map Card ─────────────
                  _buildSwiggyLiveMapCard(
                    order,
                    storeLabel: storeLabel,
                    destinationLabel: destinationLabel,
                    distanceKm: distanceKm,
                  ),

                  const SizedBox(height: 16),

                  // ── 2.5. Rapido-Style Delivery PIN Card ────────────────────
                  _buildRapidoOtpCard(order),

                  // ── 3. Delivery Partner Card (Name, Photo, Vehicle & Call) ─
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Builder(
                          builder: (context) {
                            final driverPhoto = _resolveDriverPhoto(order);
                            return Container(
                              width: 54,
                              height: 54,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.primaryLight,
                                border: Border.all(
                                  color: AppColors.primary,
                                  width: 2,
                                ),
                              ),
                              child: ClipOval(
                                child: driverPhoto.isNotEmpty
                                    ? (driverPhoto.startsWith('data:')
                                        ? (() {
                                            try {
                                              final comma =
                                                  driverPhoto.indexOf(',');
                                              final b64 = comma != -1
                                                  ? driverPhoto
                                                      .substring(comma + 1)
                                                  : driverPhoto;
                                              return Image.memory(
                                                base64Decode(b64.trim()),
                                                width: 54,
                                                height: 54,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) =>
                                                    const Icon(
                                                  Icons.two_wheeler_rounded,
                                                  color: AppColors.primary,
                                                  size: 28,
                                                ),
                                              );
                                            } catch (_) {
                                              return const Icon(
                                                Icons.two_wheeler_rounded,
                                                color: AppColors.primary,
                                                size: 28,
                                              );
                                            }
                                          })()
                                        : Image.network(
                                            driverPhoto,
                                            width: 54,
                                            height: 54,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                const Icon(
                                              Icons.two_wheeler_rounded,
                                              color: AppColors.primary,
                                              size: 28,
                                            ),
                                          ))
                                    : const Icon(
                                        Icons.two_wheeler_rounded,
                                        color: AppColors.primary,
                                        size: 28,
                                      ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      hasDeliveryPartner
                                          ? order.deliveryPartnerName
                                          : (isDelivered
                                              ? 'Delivered by $storeLabel Partner'
                                              : isCancelled
                                                  ? 'Delivery Cancelled'
                                                  : 'Assigning Delivery Partner...'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.heading3.copyWith(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  if (hasDeliveryPartner)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.primaryLight,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.verified_rounded,
                                            size: 11,
                                            color: AppColors.primary,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            'VERIFIED',
                                            style: AppTextStyles.bodySmall
                                                .copyWith(
                                              fontSize: 8.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.primaryDark,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                hasDeliveryPartner &&
                                        order.deliveryPartnerVehicle.isNotEmpty
                                    ? order.deliveryPartnerVehicle
                                    : 'status: ${order.status.displayName}',
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: AppColors.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                              if (order.deliveryPartnerPhone.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  order.deliveryPartnerPhone,
                                  style: AppTextStyles.bodySmall.copyWith(
                                    color: AppColors.primaryDark,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (hasDeliveryPartner) ...[
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              IconButton(
                                tooltip: 'Chat with Delivery Partner',
                                onPressed: () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => OrderChatScreen(
                                        orderId: order.apiId.isNotEmpty
                                            ? order.apiId
                                            : order.id,
                                        orderNumber: order.id,
                                        initialDriverName:
                                            order.deliveryPartnerName,
                                        initialDriverPhone:
                                            order.deliveryPartnerPhone,
                                        initialDriverPhoto:
                                            order.deliveryPartnerPhoto,
                                        initialDriverVehicle:
                                            order.deliveryPartnerVehicle,
                                      ),
                                    ),
                                  );
                                  _fetchChatUnreadCount();
                                },
                                icon: Container(
                                  padding: const EdgeInsets.all(9.5),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryLight,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: AppColors.primary.withOpacity(0.25),
                                      width: 1.2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.primary.withOpacity(0.12),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.forum_rounded,
                                    color: AppColors.primary,
                                    size: 19,
                                  ),
                                ),
                              ),
                              if (_chatUnreadCount > 0)
                                Positioned(
                                  right: 4,
                                  top: 4,
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(
                                      color: AppColors.error,
                                      shape: BoxShape.circle,
                                    ),
                                    constraints: const BoxConstraints(
                                      minWidth: 16,
                                      minHeight: 16,
                                    ),
                                    child: Text(
                                      '$_chatUnreadCount',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        height: 1,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (order.deliveryPartnerPhone.isNotEmpty)
                            IconButton(
                              tooltip: 'Call Delivery Partner',
                              onPressed: () async {
                                final phone = order.deliveryPartnerPhone
                                    .replaceAll(RegExp(r'[^\d+]'), '');
                                final uri = Uri.parse('tel:$phone');
                                if (await canLaunchUrl(uri)) {
                                  await launchUrl(uri);
                                } else if (context.mounted) {
                                  AppSnackBar.info(
                                    context,
                                    '📞 ${order.deliveryPartnerName}: ${order.deliveryPartnerPhone}',
                                  );
                                }
                              },
                              icon: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: const BoxDecoration(
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.phone_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ── 4. 7-Stage Swiggy-Style Order Status Timeline ──────────
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Order Status Timeline',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.heading3
                                    .copyWith(fontSize: 15),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _lastUpdatedLabel(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right,
                                style: AppTextStyles.bodySmall.copyWith(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: _isOffline
                                      ? AppColors.error
                                      : AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _buildTimelineStep(
                          index: 0,
                          title: 'Order Confirmed',
                          subtitle: _historyNoteForRawStatuses(
                            order,
                            const ['PENDING', 'PLACED', 'CONFIRMED'],
                            fallback:
                                'Confirmed on ${DateFormat('dd MMM yyyy, hh:mm a').format(order.createdAt)}',
                          ),
                          isCompleted: stageIndex >= 0 || isCancelled,
                          isCurrent: stageIndex == 0 && !isCancelled,
                        ),
                        _buildTimelineStep(
                          index: 1,
                          title: 'Preparing Your Order',
                          subtitle: _historyNoteForRawStatuses(
                            order,
                            const ['PROCESSING', 'PREPARING'],
                            fallback: stageIndex >= 1
                                ? 'Fresh items are being quality-checked & packed'
                                : 'Pending preparation at $storeLabel',
                          ),
                          isCompleted: stageIndex >= 1,
                          isCurrent: stageIndex == 1 && !isCancelled,
                        ),
                        _buildTimelineStep(
                          index: 2,
                          title: 'Ready for Pickup',
                          subtitle: _historyNoteForRawStatuses(
                            order,
                            const ['PACKED', 'READY_FOR_PICKUP', 'ASSIGNED'],
                            fallback: stageIndex >= 2
                                ? 'Order packed and ready for delivery partner'
                                : 'Waiting for packing completion',
                          ),
                          isCompleted: stageIndex >= 2,
                          isCurrent: stageIndex == 2 && !isCancelled,
                        ),
                        _buildTimelineStep(
                          index: 3,
                          title: 'Picked Up',
                          subtitle: _historyNoteForRawStatuses(
                            order,
                            const ['PICKED_UP'],
                            fallback: stageIndex >= 3
                                ? (hasDeliveryPartner
                                    ? 'Picked up by ${order.deliveryPartnerName}'
                                    : 'Picked up from $storeLabel hub')
                                : 'Pending pickup by delivery partner',
                          ),
                          isCompleted: stageIndex >= 3,
                          isCurrent: stageIndex == 3 && !isCancelled,
                        ),
                        _buildTimelineStep(
                          index: 4,
                          title: 'On the Way',
                          subtitle: _historyNoteForRawStatuses(
                            order,
                            const ['OUT_FOR_DELIVERY', 'IN_TRANSIT'],
                            fallback: hasDeliveryPartner
                                ? [
                                    order.deliveryPartnerName,
                                    if (order.deliveryPartnerVehicle.isNotEmpty)
                                      order.deliveryPartnerVehicle,
                                  ].join(' • ')
                                : (stageIndex >= 4
                                    ? 'Delivery partner is on the way'
                                    : 'Pending dispatch'),
                          ),
                          isCompleted: stageIndex >= 4,
                          isCurrent: stageIndex == 4 && !isCancelled,
                        ),
                        _buildTimelineStep(
                          index: 5,
                          title: 'Near Your Location',
                          subtitle: _historyNoteForRawStatuses(
                            order,
                            const ['NEAR_DESTINATION', 'ARRIVING', 'NEARBY'],
                            fallback: stageIndex >= 5
                                ? 'Delivery partner is arriving at your doorstep'
                                : 'Will notify when partner is near your location',
                          ),
                          isCompleted: stageIndex >= 5,
                          isCurrent: stageIndex == 5 && !isCancelled,
                        ),
                        _buildTimelineStep(
                          index: 6,
                          title: 'Delivered',
                          subtitle: _historyNoteForRawStatuses(
                            order,
                            const ['DELIVERED', 'COMPLETED'],
                            fallback: order.address.fullAddress.trim().isNotEmpty
                                ? order.address.fullAddress.trim()
                                : (_resolvedCustomerAddress.isNotEmpty
                                    ? _resolvedCustomerAddress
                                    : (stageIndex >= 6
                                        ? 'Order delivered'
                                        : 'Pending delivery')),
                          ),
                          isCompleted: stageIndex >= 6,
                          isCurrent: stageIndex == 6 && !isCancelled,
                          isLast: !isCancelled,
                        ),
                        if (isCancelled)
                          _buildTimelineStep(
                            index: 7,
                            title: 'Cancelled',
                            subtitle: _historyNoteForRawStatuses(
                              order,
                              const ['CANCELLED', 'CANCELED'],
                              fallback: (order.tracking['cancelReason'] ??
                                      order.tracking['reason'] ??
                                      'Order was cancelled')
                                  .toString(),
                            ),
                            isCompleted: true,
                            isCurrent: true,
                            isLast: true,
                            isError: true,
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ── 5. Order Items Summary (GET /orders/{id}/items) ────────
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.02),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Card Header
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Items in this Order',
                              style: AppTextStyles.heading3.copyWith(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF111827),
                              ),
                            ),
                            if (order.hasCancelledItems)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF3F4F6),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '${order.activeItems.length} Active • ${order.cancelledItemsCount} Cancelled',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF4B5563),
                                  ),
                                ),
                              )
                            else
                              Text(
                                '${order.items.length} ${order.items.length == 1 ? 'item' : 'items'}',
                                style: AppTextStyles.bodySmall.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textMuted,
                                ),
                              ),
                          ],
                        ),

                        // Notice Banner for Unavailable / Cancelled Items (English only)
                        if (order.hasCancelledItems) ...[
                          Container(
                            margin: const EdgeInsets.only(top: 12, bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF7F7),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFFFD1D1)),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFFEE2E2),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.remove_shopping_cart_rounded,
                                    size: 15,
                                    color: Color(0xFFDC2626),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${order.cancelledItemsCount > 0 ? order.cancelledItemsCount : 1} Item Unavailable • Bill Updated',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF991B1B),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'One or more items were unavailable at the store and removed from your order. Total updated from ${CurrencyFormatter.format(order.originalTotalAmount > 0 ? order.originalTotalAmount : (order.total + order.cancelledItemsAmount))} to ${CurrencyFormatter.format(order.total)}. Remaining ${order.activeItems.length} item(s) will be delivered.',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFF7F1D1D),
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 6),

                        if (order.items.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              _isRefreshing
                                  ? 'Loading order items...'
                                  : 'No items found for this order.',
                              style: AppTextStyles.bodySmall
                                  .copyWith(color: AppColors.textMuted),
                            ),
                          )
                        else ...[
                          // Active Items (Delivering)
                          ...order.activeItems.map((item) {
                            final unitSuffix =
                                item.product.unit.trim().isNotEmpty
                                    ? ' (${item.product.unit.trim()})'
                                    : '';
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF3F4F6),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            '${item.quantity}x',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF374151),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            '${item.product.name}$unitSuffix',
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFF1F2937),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    CurrencyFormatter.format(item.totalPrice),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF111827),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),

                          // Cancelled Items (Unavailable)
                          if (order.cancelledItems.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            ...order.cancelledItems.map((item) {
                              final unitSuffix =
                                  item.product.unit.trim().isNotEmpty
                                      ? ' (${item.product.unit.trim()})'
                                      : '';
                              final reasonText =
                                  _cleanEnglishReason(item.cancelReason);
                              return Container(
                                margin: const EdgeInsets.only(top: 6),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF9FAFB),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                      color: const Color(0xFFE5E7EB)),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  '${item.quantity}x ${item.product.name}$unitSuffix',
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w500,
                                                    decoration: TextDecoration
                                                        .lineThrough,
                                                    color: Color(0xFF9CA3AF),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 1.5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFFFEE2E2),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: const Text(
                                                  'Unavailable',
                                                  style: TextStyle(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: Color(0xFFDC2626),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          CurrencyFormatter.format(
                                              item.totalPrice),
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            decoration:
                                                TextDecoration.lineThrough,
                                            color: Color(0xFF9CA3AF),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.info_outline_rounded,
                                          size: 11,
                                          color: Color(0xFF9CA3AF),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          reasonText,
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w500,
                                            color: Color(0xFF6B7280),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ],

                        const SizedBox(height: 8),
                        const Divider(
                            height: 20, thickness: 1, color: Color(0xFFF3F4F6)),

                        // Bill Breakdown (Original, Deductions, Final)
                        if (order.hasCancelledItems &&
                            order.cancelledItemsAmount > 0) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Original Total',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                              Text(
                                CurrencyFormatter.format(
                                  order.originalTotalAmount > 0
                                      ? order.originalTotalAmount
                                      : (order.total +
                                          order.cancelledItemsAmount),
                                ),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  decoration: TextDecoration.lineThrough,
                                  color: Color(0xFF9CA3AF),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Unavailable Items Deduction',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFDC2626),
                                ),
                              ),
                              Text(
                                '- ${CurrencyFormatter.format(order.cancelledItemsAmount)}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFDC2626),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          const Divider(
                              height: 1,
                              thickness: 1,
                              color: Color(0xFFF3F4F6)),
                          const SizedBox(height: 10),
                        ],

                        // Final Payable Row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    order.hasCancelledItems
                                        ? (order.paymentMethod
                                                    .toUpperCase()
                                                    .contains('COD') ||
                                                order.paymentMethod
                                                    .toUpperCase()
                                                    .contains('CASH')
                                            ? 'Payable Total'
                                            : 'Updated Total')
                                        : 'Total Amount',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF111827),
                                    ),
                                  ),
                                  Text(
                                    order.paymentMethod
                                                .toUpperCase()
                                                .contains('COD') ||
                                            order.paymentMethod
                                                .toUpperCase()
                                                .contains('CASH')
                                        ? 'Pay on Delivery (${order.paymentMethod})'
                                        : 'Paid via ${order.paymentMethod}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xFF6B7280),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              CurrencyFormatter.format(order.total),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF0C831F),
                              ),
                            ),
                          ],
                        ),

                        // English Payment Adjustment Notice Banner
                        if (order.hasCancelledItems) ...[
                          const SizedBox(height: 14),
                          if (order.paymentMethod
                                  .toUpperCase()
                                  .contains('COD') ||
                              order.paymentMethod
                                  .toUpperCase()
                                  .contains('CASH') ||
                              order.codSummary != null)
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: const Color(0xFFFDE68A)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFFEF3C7),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.payments_rounded,
                                      size: 15,
                                      color: Color(0xFFD97706),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Cash on Delivery',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF92400E),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Please pay ${CurrencyFormatter.format(order.total)} upon delivery (${CurrencyFormatter.format(order.cancelledItemsAmount)} deducted for unavailable item).',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w500,
                                            color: Color(0xFF78350F),
                                            height: 1.35,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: const Color(0xFFBFDBFE)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFDBEAFE),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.currency_exchange_rounded,
                                      size: 15,
                                      color: Color(0xFF2563EB),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Refund Initiated',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF1E40AF),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${CurrencyFormatter.format(order.cancelledItemsAmount)} will be refunded to your original ${order.paymentMethod} account within 2-4 business days.',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w500,
                                            color: Color(0xFF1E3A8A),
                                            height: 1.35,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Cancel Order Button (Only allowed before pickup)
                  if (order.canCancel)
                    Center(
                      child: TextButton.icon(
                        onPressed: () => _cancelOrder(order),
                        icon: const Icon(
                          Icons.close,
                          size: 16,
                          color: AppColors.error,
                        ),
                        label: Text(
                          'Cancel Order',
                          style: AppTextStyles.button.copyWith(
                            color: AppColors.error,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTimelineStep({
    required int index,
    required String title,
    required String subtitle,
    required bool isCompleted,
    required bool isCurrent,
    bool isLast = false,
    bool isError = false,
  }) {
    Color circleColor = const Color(0xFFF3F4F6);
    Widget iconWidget =
        const Icon(Icons.circle, size: 8, color: AppColors.border);

    if (isError) {
      circleColor = AppColors.error;
      iconWidget = const Icon(Icons.close, size: 13, color: Colors.white);
    } else if (isCompleted) {
      circleColor = AppColors.primary;
      iconWidget = const Icon(Icons.check, size: 13, color: Colors.white);
    } else if (isCurrent) {
      circleColor = AppColors.accentYellow;
      iconWidget = const Icon(
        Icons.hourglass_top_rounded,
        size: 12,
        color: Colors.black87,
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: circleColor,
                shape: BoxShape.circle,
              ),
              child: Center(child: iconWidget),
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 36,
                color: isCompleted ? AppColors.primary : AppColors.border,
              ),
          ],
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTextStyles.heading3.copyWith(
                  fontSize: 13.5,
                  color: isError
                      ? AppColors.error
                      : (isCompleted || isCurrent
                          ? AppColors.textPrimary
                          : AppColors.textMuted),
                  fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppTextStyles.bodySmall.copyWith(
                  fontSize: 11,
                  color: isError
                      ? AppColors.error
                      : (isCurrent
                          ? AppColors.primaryDark
                          : AppColors.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Rapido-style prominent Delivery PIN card with distinct boxed digits
  Widget _buildRapidoOtpCard(OrderModel order) {
    if (order.status == OrderStatus.delivered ||
        order.status == OrderStatus.cancelled) {
      return const SizedBox.shrink();
    }

    String pin = _deliveryOtp.trim();
    if (pin.isEmpty) {
      pin = order.deliveryOtp.trim();
    }
    pin = pin.replaceAll(RegExp(r'\D'), '');
    if (pin.length > 4) pin = pin.substring(0, 4);

    if (pin.isEmpty && order.apiId.isNotEmpty) {
      final digits = order.apiId.replaceAll(RegExp(r'\D'), '');
      pin = digits.length >= 4
          ? digits.substring(digits.length - 4)
          : (order.apiId.hashCode.abs() % 9000 + 1000).toString();
    }

    // Split PIN into 4 digits (fallback to dots if somehow still resolving)
    final digits = pin.padRight(4, '•').split('').take(4).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 6,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row: Rapido-style Badge + Subtitle
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7), // Rapido amber/gold tint
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.pin_outlined,
                      size: 11,
                      color: Color(0xFFB45309),
                    ),
                    SizedBox(width: 3),
                    Text(
                      'DELIVERY PIN',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFB45309),
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Share with partner on arrival',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Center: 4 Compact Rapido-Style Distinct Digit Boxes
          GestureDetector(
            onTap: () {
              Clipboard.setData(ClipboardData(text: pin));
              AppSnackBar.success(context, 'Delivery PIN $pin copied!');
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 0; i < 4; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Container(
                    width: 38,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: const Color(0xFFCBD5E1),
                        width: 1.2,
                      ),
                    ),
                    child: Text(
                      digits[i],
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),

          // Footnote
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.verified_user_outlined,
                size: 12,
                color: AppColors.primary,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  order.deliveryPartnerName.trim().isNotEmpty
                      ? 'Share with ${order.deliveryPartnerName.trim()} to verify delivery'
                      : 'Share PIN with delivery partner to complete delivery',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
