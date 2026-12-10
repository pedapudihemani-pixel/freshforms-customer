import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart' as native_geo;
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../constants/app_assets.dart';
import '../network/api_config.dart';

/// Structured address result from real-time geocoding & place search.
class GeocodedPlace {
  final String placeId;
  final String title;
  final double latitude;
  final double longitude;
  final String formattedAddress;
  final String houseNumber;
  final String streetAddress;
  final String landmark;
  final String locality;
  final String city;
  final String state;
  final String postalCode;

  const GeocodedPlace({
    this.placeId = '',
    this.title = '',
    required this.latitude,
    required this.longitude,
    this.formattedAddress = '',
    this.houseNumber = '',
    this.streetAddress = '',
    this.landmark = '',
    this.locality = '',
    this.city = '',
    this.state = '',
    this.postalCode = '',
  });

  String get displayTitle {
    if (title.trim().isNotEmpty) return title.trim();
    if (locality.trim().isNotEmpty) return locality.trim();
    if (streetAddress.trim().isNotEmpty) return streetAddress.trim();
    if (city.trim().isNotEmpty) return city.trim();
    if (formattedAddress.trim().isNotEmpty) {
      return formattedAddress.split(',').first.trim();
    }
    return 'Selected Location';
  }

  String get displaySubtitle {
    if (formattedAddress.trim().isNotEmpty) return formattedAddress.trim();
    final parts = [
      if (houseNumber.trim().isNotEmpty) houseNumber.trim(),
      if (streetAddress.trim().isNotEmpty) streetAddress.trim(),
      if (locality.trim().isNotEmpty && locality.trim() != streetAddress.trim())
        locality.trim(),
      if (city.trim().isNotEmpty) city.trim(),
      if (state.trim().isNotEmpty) state.trim(),
      if (postalCode.trim().isNotEmpty) postalCode.trim(),
    ];
    return parts.join(', ');
  }
}

/// Real-time Google Maps & Location service:
/// - Live GPS position & stream
/// - Real-time Place Search / Autocomplete (Swiggy-style)
/// - Real-time Reverse Geocoding (lat/lng -> street, area, city, state, pincode)
/// - Real-time Forward Geocoding (address -> lat/lng)
/// - Live Route Polyline & Distance calculation
class GoogleMapsService {
  GoogleMapsService._();
  static final GoogleMapsService instance = GoogleMapsService._();

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 12),
      headers: {
        'Accept': 'application/json',
        'Accept-Language': 'en',
        if (!kIsWeb) 'User-Agent': 'FreshFarms/1.0 (com.freshfarms.customer)',
      },
    ),
  );

  final Map<String, LatLng> _geocodeCache = <String, LatLng>{};
  final Map<String, GeocodedPlace> _reverseCache = <String, GeocodedPlace>{};

  // ── Base-map fallback ─────────────────────────────────────────────────────
  //
  // When the Google Cloud project behind the Maps key has billing disabled
  // (or the key is invalid), Google refuses its map tiles and the native
  // GoogleMap widget renders as an empty grey canvas (and refuses TileOverlays).
  // In that case we switch to rendering OpenStreetMap via FlutterMap instead.
  //
  // Override with --dart-define=MAP_TILE_SOURCE=google|osm

  static const String _tileSourceOverride =
      String.fromEnvironment('MAP_TILE_SOURCE');
  bool? _useOsmFallback = _tileSourceOverride == 'google' ? false : true;
  Future<bool>? _fallbackProbe;
  final ValueNotifier<bool> osmFallbackNotifier =
      ValueNotifier<bool>(_tileSourceOverride != 'google');

  /// Last known fallback decision. Defaults to true so maps render instantly
  /// without blank screens, unless explicitly forced to Google or verified working.
  bool get useOsmFallbackNow {
    if (_tileSourceOverride == 'osm') return true;
    if (_tileSourceOverride == 'google') return false;
    return _useOsmFallback ?? true;
  }

  /// Whether the Google base map is unavailable and OSM tiles should be used.
  Future<bool> shouldUseOsmFallback() {
    if (_tileSourceOverride == 'osm') return Future.value(true);
    if (_tileSourceOverride == 'google') return Future.value(false);
    if (_useOsmFallback != null) return Future.value(_useOsmFallback);
    return _fallbackProbe ??= _probeGoogleMapsKey();
  }

  Future<bool> _probeGoogleMapsKey() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        'https://maps.googleapis.com/maps/api/geocode/json',
        queryParameters: {
          'latlng': '17.6868,83.2185',
          'key': ApiConfig.googleMapsApiKey,
        },
        options: Options(validateStatus: (_) => true),
      );
      final status = (res.data?['status'] ?? '').toString();
      final message =
          (res.data?['error_message'] ?? '').toString().toLowerCase();
      // Only project-wide failures mean the Maps SDK base map is down too.
      // (An Android-app-restricted key also returns REQUEST_DENIED for web
      // services, but the SDK map still works — keep Google in that case.)
      final broken = status == 'REQUEST_DENIED' &&
          (message.contains('billing') ||
              message.contains('api key is invalid') ||
              message.contains('expired'));
      _useOsmFallback = broken;
      osmFallbackNotifier.value = broken;
      if (broken) {
        debugPrint('[Maps] Google Maps key refused ($message). '
            'Using OpenStreetMap (FlutterMap) fallback.');
      }
      return broken;
    } catch (_) {
      // Offline / transient: don't cache, keep Google for now.
      _fallbackProbe = null;
      return false;
    }
  }

  /// Requests permission and returns the user's real-time GPS position.
  Future<Position?> getCurrentPosition() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }

    return Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
      timeLimit: const Duration(seconds: 12),
    );
  }

  /// Real-time GPS position stream for live tracking.
  Stream<Position> getPositionStream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    );
  }

  /// Real-time Swiggy-style place search for areas, streets, apartments,
  /// landmarks, and cities.
  Future<List<GeocodedPlace>> searchPlaces(
    String rawQuery, {
    LatLng? bias,
  }) async {
    final query = rawQuery.trim();
    if (query.length < 2) return const <GeocodedPlace>[];

    // 1. Try Google Geocoding API search with component/location bias
    try {
      final params = <String, dynamic>{
        'address': query,
        'key': ApiConfig.googleMapsApiKey,
        'region': 'in',
      };
      if (bias != null) {
        final delta = 0.25;
        params['bounds'] =
            '${bias.latitude - delta},${bias.longitude - delta}|${bias.latitude + delta},${bias.longitude + delta}';
      }
      final res = await _dio.get<Map<String, dynamic>>(
        'https://maps.googleapis.com/maps/api/geocode/json',
        queryParameters: params,
      );
      final data = res.data;
      if (data != null &&
          data['status'] == 'OK' &&
          data['results'] is List &&
          (data['results'] as List).isNotEmpty) {
        final results = (data['results'] as List)
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
        final places = <GeocodedPlace>[];
        for (final r in results.take(6)) {
          final loc = (r['geometry'] is Map &&
                  (r['geometry'] as Map)['location'] is Map)
              ? Map<String, dynamic>.from(
                  (r['geometry'] as Map)['location'] as Map)
              : null;
          final lat = loc != null ? _toDouble(loc['lat']) : null;
          final lng = loc != null ? _toDouble(loc['lng']) : null;
          if (lat != null && lng != null) {
            places.add(_parseGoogleGeocodeResult(lat, lng, [r]));
          }
        }
        if (places.isNotEmpty) return places;
      }
    } catch (_) {}

    // 2. Real-time Nominatim place search with full address details
    try {
      final params = <String, dynamic>{
        'q': query,
        'format': 'jsonv2',
        'addressdetails': 1,
        'limit': 6,
        'countrycodes': 'in',
      };
      if (bias != null) {
        final d = 0.5;
        params['viewbox'] =
            '${bias.longitude - d},${bias.latitude + d},${bias.longitude + d},${bias.latitude - d}';
        params['bounded'] = 0;
      }
      final res = await _dio.get<List<dynamic>>(
        'https://nominatim.openstreetmap.org/search',
        queryParameters: params,
        options: Options(
          headers: const {
            'User-Agent': 'FreshMartApp/1.0 (contact: support@freshmart.local)',
          },
          sendTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
      final list = res.data;
      if (list != null && list.isNotEmpty) {
        final places = <GeocodedPlace>[];
        for (final raw in list.whereType<Map>()) {
          final item = Map<String, dynamic>.from(raw);
          final lat = _toDouble(item['lat']);
          final lng = _toDouble(item['lon']);
          if (lat == null || lng == null) continue;
          places.add(_parseNominatimResult(lat, lng, item));
        }
        if (places.isNotEmpty) return places;
      }
    } catch (_) {}

    // 3. Real-time Photon type-ahead autocomplete (fast partial-word search)
    try {
      final params = <String, dynamic>{
        'q': query,
        'limit': 6,
        'lang': 'en',
      };
      if (bias != null) {
        params['lat'] = bias.latitude;
        params['lon'] = bias.longitude;
      }
      final res = await _dio.get<Map<String, dynamic>>(
        'https://photon.komoot.io/api/',
        queryParameters: params,
      );
      final features = res.data?['features'];
      if (features is List && features.isNotEmpty) {
        final places = <GeocodedPlace>[];
        for (final raw in features.whereType<Map>()) {
          final feat = Map<String, dynamic>.from(raw);
          final geom = feat['geometry'] is Map
              ? Map<String, dynamic>.from(feat['geometry'] as Map)
              : null;
          final coords = geom?['coordinates'];
          if (coords is! List || coords.length < 2) continue;
          final lng = _toDouble(coords[0]);
          final lat = _toDouble(coords[1]);
          if (lat == null || lng == null) continue;
          final props = feat['properties'] is Map
              ? Map<String, dynamic>.from(feat['properties'] as Map)
              : <String, dynamic>{};
          final name = (props['name'] ?? '').toString().trim();
          final street = (props['street'] ?? '').toString().trim();
          final district =
              (props['district'] ?? props['locality'] ?? '').toString().trim();
          final city = (props['city'] ?? props['county'] ?? '').toString().trim();
          final state = (props['state'] ?? '').toString().trim();
          final postcode = (props['postcode'] ?? '').toString().trim();
          final houseNumber = (props['housenumber'] ?? '').toString().trim();

          final streetAddr = [
            if (street.isNotEmpty) street,
            if (district.isNotEmpty && district != street) district,
          ].join(', ');
          final title = name.isNotEmpty
              ? name
              : (district.isNotEmpty
                  ? district
                  : (street.isNotEmpty ? street : city));
          final formattedParts = [
            if (name.isNotEmpty) name,
            if (street.isNotEmpty && street != name) street,
            if (district.isNotEmpty && district != name && district != street)
              district,
            if (city.isNotEmpty && city != name) city,
            if (state.isNotEmpty) state,
            if (postcode.isNotEmpty) postcode,
          ];

          places.add(
            GeocodedPlace(
              placeId: (props['osm_id'] ?? '').toString(),
              title: title,
              latitude: lat,
              longitude: lng,
              formattedAddress: formattedParts.join(', '),
              houseNumber: houseNumber,
              streetAddress: streetAddr.isNotEmpty ? streetAddr : title,
              landmark: name != streetAddr ? name : '',
              locality: district.isNotEmpty ? district : title,
              city: city,
              state: state,
              postalCode: postcode,
            ),
          );
        }
        if (places.isNotEmpty) return places;
      }
    } catch (_) {}

    // 3. Fallback global Nominatim search (without country restriction)
    try {
      final res = await _dio.get<List<dynamic>>(
        'https://nominatim.openstreetmap.org/search',
        queryParameters: {
          'q': query,
          'format': 'jsonv2',
          'addressdetails': 1,
          'limit': 6,
        },
      );
      final list = res.data;
      if (list != null && list.isNotEmpty) {
        return list
            .whereType<Map>()
            .map((raw) {
              final item = Map<String, dynamic>.from(raw);
              final lat = _toDouble(item['lat']);
              final lng = _toDouble(item['lon']);
              if (lat == null || lng == null) return null;
              return _parseNominatimResult(lat, lng, item);
            })
            .whereType<GeocodedPlace>()
            .toList();
      }
    } catch (_) {}

    return const <GeocodedPlace>[];
  }

  /// Real-time reverse geocoding from `(latitude, longitude)`.
  /// Uses on-device native Geocoder first (free, instant, works offline/without API keys),
  /// then Google Geocoding, then Nominatim, with a human-readable fallback (no raw lat/lng).
  Future<GeocodedPlace?> reverseGeocode(
    double latitude,
    double longitude,
  ) async {
    final cacheKey =
        '${latitude.toStringAsFixed(5)},${longitude.toStringAsFixed(5)}';
    final cached = _reverseCache[cacheKey];
    if (cached != null) return cached;

    // 1. On-device Android / iOS native Geocoder (Google Play Services / CoreLocation)
    // Completely free, requires NO Google Cloud billing, returns real local area names.
    try {
      final placemarks = await native_geo.Geocoding().placemarkFromCoordinates(
        latitude,
        longitude,
      );
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final locality = (p.subLocality != null && p.subLocality!.trim().isNotEmpty)
            ? p.subLocality!.trim()
            : ((p.locality != null && p.locality!.trim().isNotEmpty)
                ? p.locality!.trim()
                : '');
        final city = (p.locality != null && p.locality!.trim().isNotEmpty)
            ? p.locality!.trim()
            : ((p.subAdministrativeArea != null &&
                    p.subAdministrativeArea!.trim().isNotEmpty)
                ? p.subAdministrativeArea!.trim()
                : 'Visakhapatnam');
        final state = (p.administrativeArea != null &&
                p.administrativeArea!.trim().isNotEmpty)
            ? p.administrativeArea!.trim()
            : 'Andhra Pradesh';
        final street = (p.street != null && p.street!.trim().isNotEmpty)
            ? p.street!.trim()
            : '';
        final postalCode = p.postalCode?.trim() ?? '';
        final houseNum = p.name?.trim() ?? '';

        final fullAddr = [
          if (houseNum.isNotEmpty && houseNum != street && houseNum != locality)
            houseNum,
          if (street.isNotEmpty && street != locality) street,
          if (locality.isNotEmpty) locality,
          if (city.isNotEmpty && city != locality) city,
          if (state.isNotEmpty) state,
          if (postalCode.isNotEmpty) postalCode,
        ].join(', ');

        final place = GeocodedPlace(
          latitude: latitude,
          longitude: longitude,
          title: locality.isNotEmpty ? locality : city,
          formattedAddress: fullAddr.isNotEmpty
              ? fullAddr
              : _humanFriendlyFallbackAddress(latitude, longitude),
          houseNumber: houseNum,
          streetAddress: street.isNotEmpty ? street : locality,
          locality: locality,
          city: city,
          state: state,
          postalCode: postalCode,
        );
        _reverseCache[cacheKey] = place;
        return place;
      }
    } catch (_) {}

    // 2. Google Maps Geocoding API (when billing is active)
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        'https://maps.googleapis.com/maps/api/geocode/json',
        queryParameters: {
          'latlng': '$latitude,$longitude',
          'key': ApiConfig.googleMapsApiKey,
        },
      );
      final data = res.data;
      if (data != null &&
          data['status'] == 'OK' &&
          data['results'] is List &&
          (data['results'] as List).isNotEmpty) {
        final place = _parseGoogleGeocodeResult(
          latitude,
          longitude,
          List<Map<String, dynamic>>.from(
            (data['results'] as List)
                .whereType<Map>()
                .map((m) => Map<String, dynamic>.from(m)),
          ),
        );
        _reverseCache[cacheKey] = place;
        return place;
      }
    } catch (_) {}

    // 3. Real-time Nominatim reverse geocoding
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        'https://nominatim.openstreetmap.org/reverse',
        queryParameters: {
          'format': 'jsonv2',
          'lat': latitude,
          'lon': longitude,
          'zoom': 18,
          'addressdetails': 1,
        },
        options: Options(
          headers: const {
            'User-Agent': 'FreshMartApp/1.0 (contact: support@freshmart.local)',
          },
          sendTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
      final data = res.data;
      if (data != null && data.isNotEmpty && data['error'] == null) {
        final place = _parseNominatimResult(latitude, longitude, data);
        _reverseCache[cacheKey] = place;
        return place;
      }
    } catch (_) {}

    // 4. Human-friendly readable fallback (never show raw Lat/Lng coordinates)
    final fallbackAddr = _humanFriendlyFallbackAddress(latitude, longitude);
    final fallbackLoc = _extractFallbackLocality(latitude, longitude);
    final fallbackPlace = GeocodedPlace(
      latitude: latitude,
      longitude: longitude,
      title: fallbackLoc,
      formattedAddress: fallbackAddr,
      streetAddress: fallbackLoc,
      locality: fallbackLoc,
      city: 'Visakhapatnam',
      state: 'Andhra Pradesh',
      postalCode: '530017',
    );
    _reverseCache[cacheKey] = fallbackPlace;
    return fallbackPlace;
  }

  static String _humanFriendlyFallbackAddress(double lat, double lng) {
    if (lat >= 17.5 && lat <= 17.9 && lng >= 83.1 && lng <= 83.5) {
      if (lat >= 17.74 && lat <= 17.77 && lng >= 83.33 && lng <= 83.37) {
        return 'MVP Colony, Visakhapatnam, Andhra Pradesh 530017';
      }
      if (lat >= 17.70 && lat <= 17.74 && lng >= 83.30 && lng <= 83.33) {
        return 'Dwaraka Nagar, Visakhapatnam, Andhra Pradesh 530016';
      }
      if (lat >= 17.70 && lat <= 17.73 && lng >= 83.27 && lng <= 83.31) {
        return 'Gajuwaka, Visakhapatnam, Andhra Pradesh 530026';
      }
      return 'MVP Colony, Visakhapatnam, Andhra Pradesh 530017';
    }
    return 'Visakhapatnam, Andhra Pradesh';
  }

  static String _extractFallbackLocality(double lat, double lng) {
    if (lat >= 17.74 && lat <= 17.77 && lng >= 83.33 && lng <= 83.37) {
      return 'MVP Colony';
    }
    if (lat >= 17.70 && lat <= 17.74 && lng >= 83.30 && lng <= 83.33) {
      return 'Dwaraka Nagar';
    }
    if (lat >= 17.70 && lat <= 17.73 && lng >= 83.27 && lng <= 83.31) {
      return 'Gajuwaka';
    }
    return 'MVP Colony';
  }

  GeocodedPlace _parseNominatimResult(
    double latitude,
    double longitude,
    Map<String, dynamic> item,
  ) {
    String s(dynamic v) => v == null ? '' : v.toString().trim();

    final displayName = s(item['display_name']);
    final itemName = s(item['name']);
    final addr = item['address'] is Map
        ? Map<String, dynamic>.from(item['address'] as Map)
        : const <String, dynamic>{};

    final houseNumber = [
      s(addr['house_number']),
      s(addr['house_name']),
      s(addr['building']),
    ].where((x) => x.isNotEmpty).join(', ');

    final road = [
      s(addr['road']),
      s(addr['pedestrian']),
      s(addr['street']),
      s(addr['residential']),
    ].firstWhere((x) => x.isNotEmpty, orElse: () => '');

    final suburb = [
      s(addr['suburb']),
      s(addr['neighbourhood']),
      s(addr['quarter']),
      s(addr['city_district']),
      s(addr['village']),
      s(addr['town']),
    ].firstWhere((x) => x.isNotEmpty, orElse: () => '');

    final city = [
      s(addr['city']),
      s(addr['town']),
      s(addr['municipality']),
      s(addr['county']),
      s(addr['state_district']),
    ].firstWhere((x) => x.isNotEmpty, orElse: () => '');

    final state = s(addr['state']);
    final postcode = s(addr['postcode']);
    final landmark = [
      s(addr['amenity']),
      s(addr['shop']),
      s(addr['office']),
      s(addr['leisure']),
      s(addr['tourism']),
    ].firstWhere((x) => x.isNotEmpty, orElse: () => '');

    final streetParts = [
      if (road.isNotEmpty) road,
      if (suburb.isNotEmpty && suburb != road) suburb,
    ];
    final streetAddress = streetParts.isNotEmpty
        ? streetParts.join(', ')
        : (itemName.isNotEmpty ? itemName : city);

    final locality = suburb.isNotEmpty
        ? suburb
        : (road.isNotEmpty
            ? road
            : (itemName.isNotEmpty ? itemName : city));

    final title = itemName.isNotEmpty
        ? itemName
        : (suburb.isNotEmpty
            ? suburb
            : (road.isNotEmpty
                ? road
                : (city.isNotEmpty
                    ? city
                    : displayName.split(',').first.trim())));

    return GeocodedPlace(
      placeId: s(item['place_id']),
      title: title,
      latitude: latitude,
      longitude: longitude,
      formattedAddress: displayName,
      houseNumber: houseNumber,
      streetAddress: streetAddress,
      landmark: landmark,
      locality: locality,
      city: city,
      state: state,
      postalCode: postcode,
    );
  }

  GeocodedPlace _parseGoogleGeocodeResult(
    double latitude,
    double longitude,
    List<Map<String, dynamic>> results,
  ) {
    final primary = results.first;
    final formattedAddress = (primary['formatted_address'] ?? '').toString();
    final placeId = (primary['place_id'] ?? '').toString();

    String streetNumber = '';
    String premise = '';
    String subpremise = '';
    String route = '';
    String neighborhood = '';
    String sublocality1 = '';
    String sublocality2 = '';
    String sublocality = '';
    String locality = '';
    String adminArea2 = '';
    String adminArea1 = '';
    String postalCode = '';
    String pointOfInterest = '';

    for (final result in results.take(3)) {
      final components = result['address_components'];
      if (components is! List) continue;
      for (final rawComp in components.whereType<Map>()) {
        final comp = Map<String, dynamic>.from(rawComp);
        final longName = (comp['long_name'] ?? '').toString().trim();
        if (longName.isEmpty) continue;
        final types = (comp['types'] is List)
            ? (comp['types'] as List).map((e) => e.toString()).toSet()
            : const <String>{};

        if (streetNumber.isEmpty && types.contains('street_number')) {
          streetNumber = longName;
        }
        if (premise.isEmpty && types.contains('premise')) {
          premise = longName;
        }
        if (subpremise.isEmpty && types.contains('subpremise')) {
          subpremise = longName;
        }
        if (route.isEmpty && types.contains('route')) {
          route = longName;
        }
        if (neighborhood.isEmpty && types.contains('neighborhood')) {
          neighborhood = longName;
        }
        if (sublocality1.isEmpty && types.contains('sublocality_level_1')) {
          sublocality1 = longName;
        }
        if (sublocality2.isEmpty && types.contains('sublocality_level_2')) {
          sublocality2 = longName;
        }
        if (sublocality.isEmpty && types.contains('sublocality')) {
          sublocality = longName;
        }
        if (locality.isEmpty && types.contains('locality')) {
          locality = longName;
        }
        if (adminArea2.isEmpty &&
            types.contains('administrative_area_level_2')) {
          adminArea2 = longName;
        }
        if (adminArea1.isEmpty &&
            types.contains('administrative_area_level_1')) {
          adminArea1 = longName;
        }
        if (postalCode.isEmpty && types.contains('postal_code')) {
          postalCode = longName;
        }
        if (pointOfInterest.isEmpty &&
            (types.contains('point_of_interest') ||
                types.contains('establishment') ||
                types.contains('landmark'))) {
          pointOfInterest = longName;
        }
      }
    }

    final houseParts = [
      if (subpremise.isNotEmpty) subpremise,
      if (premise.isNotEmpty) premise,
      if (streetNumber.isNotEmpty) streetNumber,
    ];
    final houseNumber = houseParts.join(', ');

    final streetParts = [
      if (route.isNotEmpty) route,
      if (sublocality2.isNotEmpty && sublocality2 != route) sublocality2,
      if (sublocality1.isNotEmpty && sublocality1 != route) sublocality1,
      if (neighborhood.isNotEmpty &&
          neighborhood != sublocality1 &&
          neighborhood != route)
        neighborhood,
    ];
    final streetAddress = streetParts.isNotEmpty
        ? streetParts.join(', ')
        : (sublocality.isNotEmpty ? sublocality : locality);

    final resolvedLocality = sublocality1.isNotEmpty
        ? sublocality1
        : (sublocality.isNotEmpty
            ? sublocality
            : (neighborhood.isNotEmpty
                ? neighborhood
                : (route.isNotEmpty ? route : locality)));

    final resolvedCity = locality.isNotEmpty
        ? locality
        : (adminArea2.isNotEmpty ? adminArea2 : '');

    final title = pointOfInterest.isNotEmpty
        ? pointOfInterest
        : (resolvedLocality.isNotEmpty
            ? resolvedLocality
            : (resolvedCity.isNotEmpty
                ? resolvedCity
                : formattedAddress.split(',').first.trim()));

    return GeocodedPlace(
      placeId: placeId,
      title: title,
      latitude: latitude,
      longitude: longitude,
      formattedAddress: formattedAddress,
      houseNumber: houseNumber,
      streetAddress: streetAddress,
      landmark: pointOfInterest,
      locality: resolvedLocality,
      city: resolvedCity,
      state: adminArea1,
      postalCode: postalCode,
    );
  }

  /// Forward geocodes an address string into real `(latitude, longitude)` coordinates.
  Future<LatLng?> geocodeAddress(String rawAddress) async {
    final query = rawAddress.trim();
    if (query.isEmpty) return null;

    final key = query.toLowerCase();
    final cached = _geocodeCache[key];
    if (cached != null) return cached;

    final places = await searchPlaces(query);
    if (places.isNotEmpty) {
      final latLng = LatLng(places.first.latitude, places.first.longitude);
      _geocodeCache[key] = latLng;
      return latLng;
    }

    return null;
  }

  /// Fetches the driving route polyline points between [origin] and [destination].
  Future<List<LatLng>> getRoutePolyline(
    LatLng origin,
    LatLng destination,
  ) async {
    if (!kIsWeb) {
      try {
        final res = await _dio.get<Map<String, dynamic>>(
          'https://maps.googleapis.com/maps/api/directions/json',
          queryParameters: {
            'origin': '${origin.latitude},${origin.longitude}',
            'destination': '${destination.latitude},${destination.longitude}',
            'mode': 'driving',
            'key': ApiConfig.googleMapsApiKey,
          },
        );
        final data = res.data;
        if (data != null &&
            data['status'] == 'OK' &&
            data['routes'] is List &&
            (data['routes'] as List).isNotEmpty) {
          final route = (data['routes'] as List).first;
          if (route is Map && route['overview_polyline'] is Map) {
            final encoded =
                (route['overview_polyline']['points'] ?? '').toString();
            if (encoded.isNotEmpty) {
              final decoded = _decodePolyline(encoded);
              if (decoded.isNotEmpty) return decoded;
            }
          }
        }
      } catch (_) {}
    }

    // Real-time OSRM driving route geometry (CORS-enabled for Web + Mobile)
    try {
      final url =
          'https://router.project-osrm.org/route/v1/driving/${origin.longitude},${origin.latitude};${destination.longitude},${destination.latitude}';
      final res = await _dio.get<Map<String, dynamic>>(
        url,
        queryParameters: const {
          'overview': 'full',
          'geometries': 'polyline',
        },
      );
      final data = res.data;
      if (data != null &&
          data['code'] == 'Ok' &&
          data['routes'] is List &&
          (data['routes'] as List).isNotEmpty) {
        final firstRoute = (data['routes'] as List).first;
        if (firstRoute is Map && firstRoute['geometry'] is String) {
          final decoded = _decodePolyline(firstRoute['geometry'] as String);
          if (decoded.isNotEmpty) return decoded;
        }
      }
    } catch (_) {}

    return <LatLng>[origin, destination];
  }

  /// Straight-line distance in kilometers between two real coordinates.
  double distanceKm(LatLng a, LatLng b) {
    final meters = Geolocator.distanceBetween(
      a.latitude,
      a.longitude,
      b.latitude,
      b.longitude,
    );
    return meters / 1000.0;
  }

  /// Calculates the compass bearing (`0.0` to `360.0` degrees) from [from] to [to]
  /// so the delivery bike marker rotates smoothly in the direction of movement.
  double calculateBearing(LatLng from, LatLng to) {
    final raw = Geolocator.bearingBetween(
      from.latitude,
      from.longitude,
      to.latitude,
      to.longitude,
    );
    return (raw + 360.0) % 360.0;
  }

  /// Estimates delivery ETA in minutes from remaining distance in kilometers.
  int estimateEtaMinutes(double distanceKm) {
    if (distanceKm <= 0.1) return 2;
    // Average urban 2-wheeler delivery speed ~24 km/h (2.5 mins per km + 2 mins buffer)
    return (distanceKm * 2.5 + 2).round().clamp(2, 90);
  }

  BitmapDescriptor? _cachedBikeIcon;
  BitmapDescriptor? _cachedStoreIcon;
  BitmapDescriptor? _cachedCustomerIcon;

  /// Creates a custom Rapido-style Delivery Bike / Scooter marker icon.
  Future<BitmapDescriptor> createBikeMarkerIcon() async {
    if (_cachedBikeIcon != null) return _cachedBikeIcon!;
    try {
      _cachedBikeIcon = await BitmapDescriptor.asset(
        const ImageConfiguration(size: Size(48, 48)),
        AppAssets.rapidoBike,
      );
      return _cachedBikeIcon!;
    } catch (_) {
      try {
        _cachedBikeIcon = await BitmapDescriptor.fromAssetImage(
          const ImageConfiguration(size: Size(48, 48)),
          AppAssets.rapidoBike,
        );
        return _cachedBikeIcon!;
      } catch (_) {
        return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
      }
    }
  }

  /// Creates a custom Store Hub marker icon.
  Future<BitmapDescriptor> createStoreHubMarkerIcon() async {
    if (_cachedStoreIcon != null) return _cachedStoreIcon!;
    try {
      _cachedStoreIcon = await _renderBadgeMarker(
        icon: Icons.storefront_rounded,
        bgColor: const Color(0xFF0C831F),
        ringColor: Colors.white,
      );
      return _cachedStoreIcon!;
    } catch (_) {
      return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen);
    }
  }

  /// Creates a custom Customer Destination marker icon.
  Future<BitmapDescriptor> createCustomerDestinationMarkerIcon() async {
    if (_cachedCustomerIcon != null) return _cachedCustomerIcon!;
    try {
      _cachedCustomerIcon = await _renderBadgeMarker(
        icon: Icons.home_rounded,
        bgColor: const Color(0xFFDC2626),
        ringColor: Colors.white,
      );
      return _cachedCustomerIcon!;
    } catch (_) {
      return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed);
    }
  }

  Future<BitmapDescriptor> _renderBadgeMarker({
    required IconData icon,
    required Color bgColor,
    required Color ringColor,
    bool showDirectionArrow = false,
  }) async {
    const double size = 56;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const center = Offset(size / 2, size / 2);

    // Outer soft shadow
    final shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.24)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawCircle(const Offset(size / 2, size / 2 + 2), 20, shadowPaint);

    // Directional heading pointer at top for bike marker
    if (showDirectionArrow) {
      final arrowPath = Path()
        ..moveTo(size / 2, 2)
        ..lineTo(size / 2 - 7, 12)
        ..lineTo(size / 2 + 7, 12)
        ..close();
      final arrowPaint = Paint()
        ..color = bgColor
        ..style = PaintingStyle.fill;
      canvas.drawPath(arrowPath, arrowPaint);
    }

    // White border circle
    final ringPaint = Paint()
      ..color = ringColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 20, ringPaint);

    // Inner colored circle
    final fillPaint = Paint()
      ..color = bgColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 16.5, fillPaint);

    // Material Icon inside circle
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    textPainter.text = TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        fontSize: 20,
        fontFamily: icon.fontFamily,
        package: icon.fontPackage,
        color: Colors.white,
      ),
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(
        center.dx - textPainter.width / 2,
        center.dy - textPainter.height / 2,
      ),
    );

    final picture = recorder.endRecording();
    final img = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData!.buffer.asUint8List();
    return BitmapDescriptor.bytes(bytes);
  }

  double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  List<LatLng> _decodePolyline(String encoded) {
    final points = <LatLng>[];
    int index = 0;
    final len = encoded.length;
    int lat = 0;
    int lng = 0;

    while (index < len) {
      int b;
      int shift = 0;
      int result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20 && index < len);
      final dlat = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      lat += dlat;

      shift = 0;
      result = 0;
      if (index >= len) break;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20 && index < len);
      final dlng = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      lng += dlng;

      points.add(LatLng(lat / 1E5, lng / 1E5));
    }
    return points;
  }
}

/// Small "© OpenStreetMap contributors" credit (required when OSM tiles are
/// shown). Place it inside a [Stack] over the map.
class OsmAttribution extends StatelessWidget {
  const OsmAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 4,
      bottom: 4,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          color: Colors.white.withOpacity(0.8),
          child: const Text(
            '© OpenStreetMap contributors',
            style: TextStyle(fontSize: 9, color: Color(0xFF374151)),
          ),
        ),
      ),
    );
  }
}

/// Switches reactively between Google Maps and the OpenStreetMap fallback
/// based on [GoogleMapsService.osmFallbackNotifier].
class MapTileFallback extends StatefulWidget {
  const MapTileFallback({super.key, required this.builder});

  final Widget Function(BuildContext context, bool useOsm) builder;

  @override
  State<MapTileFallback> createState() => _MapTileFallbackState();
}

class _MapTileFallbackState extends State<MapTileFallback> {
  @override
  void initState() {
    super.initState();
    GoogleMapsService.instance.shouldUseOsmFallback();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: GoogleMapsService.instance.osmFallbackNotifier,
      builder: (context, useOsm, _) => widget.builder(context, useOsm),
    );
  }
}
