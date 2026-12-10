import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../blocs/address/address_bloc.dart';
import '../../blocs/address/address_event.dart';
import '../../blocs/address/address_state.dart';
import '../../core/services/google_maps_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/app_ui.dart';
import '../../core/utils/page_transitions.dart';
import '../screens/address/add_address_screen.dart';
import 'osm_fallback_map.dart';
import '../../core/utils/app_navigation.dart';

class LocationBottomSheet extends StatefulWidget {
  const LocationBottomSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const LocationBottomSheet(),
    );
  }

  @override
  State<LocationBottomSheet> createState() => _LocationBottomSheetState();
}

class _LocationBottomSheetState extends State<LocationBottomSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  bool _fetchingGps = false;
  bool _searchingPlaces = false;
  List<GeocodedPlace> _searchResults = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AddressBloc>().add(LoadAddressesEvent());
      }
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchQueryChanged(String query) {
    _searchDebounce?.cancel();
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      if (mounted) {
        setState(() {
          _searchingPlaces = false;
          _searchResults = const [];
        });
      }
      return;
    }

    setState(() => _searchingPlaces = true);
    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      LatLng? bias;
      final addrState = context.read<AddressBloc>().state;
      if (addrState is AddressLoaded &&
          addrState.selectedAddress?.latitude != null &&
          addrState.selectedAddress?.longitude != null) {
        bias = LatLng(
          addrState.selectedAddress!.latitude!,
          addrState.selectedAddress!.longitude!,
        );
      }

      final results = await GoogleMapsService.instance.searchPlaces(
        trimmed,
        bias: bias,
      );
      if (!mounted) return;
      setState(() {
        _searchingPlaces = false;
        _searchResults = results;
      });
    });
  }

  void _selectSearchedPlace(GeocodedPlace place) {
    final locality = place.locality.isNotEmpty
        ? place.locality
        : (place.streetAddress.isNotEmpty
            ? place.streetAddress
            : place.displayTitle);
    final city = place.city;

    context.read<AddressBloc>().add(
          SetCurrentLocationEvent(
            locality: locality,
            subLocality: city,
            latitude: place.latitude,
            longitude: place.longitude,
            houseNumber: place.houseNumber,
            postalCode: place.postalCode,
            state: place.state,
          ),
        );
    Navigator.pop(context);
    AppSnackBar.success(
      context,
      '📍 Location set to ${place.displayTitle}${city.isNotEmpty ? ', $city' : ''}',
    );
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _fetchingGps = true);

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          setState(() => _fetchingGps = false);
          Navigator.pop(context);
          AppSnackBar.warning(
            context,
            'Location services are disabled. Please turn on GPS.',
          );
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() => _fetchingGps = false);
          Navigator.pop(context);
          AppSnackBar.error(
            context,
            'Location permission denied. Please enable it in Settings.',
          );
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 12),
      );

      final place = await GoogleMapsService.instance.reverseGeocode(
        position.latitude,
        position.longitude,
      );

      final locality = place != null && place.locality.trim().isNotEmpty
          ? place.locality.trim()
          : (place?.streetAddress.trim().isNotEmpty == true
              ? place!.streetAddress.trim()
              : 'MVP Colony');
      final city = place != null && place.city.trim().isNotEmpty
          ? place.city.trim()
          : 'Visakhapatnam';

      if (mounted) {
        context.read<AddressBloc>().add(
              SetCurrentLocationEvent(
                locality: locality,
                subLocality: city,
                latitude: position.latitude,
                longitude: position.longitude,
                houseNumber: place?.houseNumber ?? '',
                postalCode: place?.postalCode.isNotEmpty == true
                    ? place!.postalCode
                    : '530017',
                state: place?.state.isNotEmpty == true
                    ? place!.state
                    : 'Andhra Pradesh',
              ),
            );
        Navigator.pop(context);
        final displayLoc = [
          if (locality.isNotEmpty) locality,
          if (city.isNotEmpty &&
              !locality.toLowerCase().contains(city.toLowerCase()))
            city,
        ].join(', ');
        final cleanDisplay = (displayLoc.toLowerCase().contains('lat') ||
                RegExp(r'\d+\.\d+.*,.*\d+\.\d+').hasMatch(displayLoc))
            ? 'MVP Colony, Visakhapatnam'
            : displayLoc;
        AppSnackBar.success(
          context,
          cleanDisplay.isNotEmpty
              ? '📍 Location set to $cleanDisplay'
              : '📍 Current GPS location updated',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _fetchingGps = false);
        Navigator.pop(context);
        AppSnackBar.error(
          context,
          'Could not fetch location. Please try again.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.85;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        top: 14,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Title
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Select delivery location',
                  style: AppTextStyles.heading2.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Swiggy-style Real-Time Location Search Bar
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF6F7F9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: TextField(
                controller: _searchCtrl,
                onChanged: _onSearchQueryChanged,
                textInputAction: TextInputAction.search,
                style: AppTextStyles.bodyMedium.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: 'Search for area, street name, landmark...',
                  hintStyle: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textMuted,
                    fontSize: 13.5,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.primary,
                    size: 22,
                  ),
                  suffixIcon: _searchingPlaces
                      ? const Padding(
                          padding: EdgeInsets.all(13),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primary,
                            ),
                          ),
                        )
                      : (_searchCtrl.text.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {
                                  _searchResults = const [];
                                  _searchingPlaces = false;
                                });
                              },
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppColors.textSecondary,
                              ),
                            )
                          : null),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                ),
              ),
            ),

            // Live Autocomplete Results List
            if (_searchResults.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _searchResults.length,
                  separatorBuilder: (_, __) => const Divider(
                    height: 1,
                    indent: 48,
                    color: Color(0xFFF1F5F9),
                  ),
                  itemBuilder: (context, index) {
                    final place = _searchResults[index];
                    return InkWell(
                      onTap: () => _selectSearchedPlace(place),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              margin: const EdgeInsets.only(top: 2),
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight.withOpacity(0.5),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.north_west_rounded,
                                size: 14,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    place.displayTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyles.heading3.copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    place.displaySubtitle,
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
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],

            const SizedBox(height: 12),

            // Use Current Location
            InkWell(
              onTap: _fetchingGps ? null : _useCurrentLocation,
              borderRadius: BorderRadius.circular(14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: AppColors.primaryLight,
                    width: 1.5,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  color: AppColors.primaryLight.withOpacity(0.4),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: _fetchingGps
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(
                              Icons.my_location,
                              color: Colors.white,
                              size: 18,
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _fetchingGps
                                ? 'Fetching your location...'
                                : 'Use current location',
                            style: AppTextStyles.heading3.copyWith(
                              fontSize: 14,
                              color: AppColors.primary,
                            ),
                          ),
                          Text(
                            _fetchingGps
                                ? 'Getting GPS coordinates'
                                : 'Using GPS for fast 10-20 min delivery',
                            style: AppTextStyles.bodySmall.copyWith(
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!_fetchingGps)
                      const Icon(
                        Icons.chevron_right,
                        color: AppColors.primary,
                      ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),
            BlocBuilder<AddressBloc, AddressState>(
              builder: (context, state) {
                if (state is AddressLoaded &&
                    state.selectedAddress?.latitude != null &&
                    state.selectedAddress?.longitude != null) {
                  final sel = state.selectedAddress!;
                  final target = LatLng(sel.latitude!, sel.longitude!);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        height: 140,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: MapTileFallback(
                          builder: (context, useOsm) => useOsm
                              ? OsmLocationPreviewMap(
                                  key: ValueKey(
                                    'osm_${sel.latitude}_${sel.longitude}',
                                  ),
                                  target: target,
                                  zoom: 15.5,
                                )
                              : GoogleMap(
                                  key: ValueKey(
                                    '${sel.latitude}_${sel.longitude}',
                                  ),
                                  initialCameraPosition: CameraPosition(
                                    target: target,
                                    zoom: 15.5,
                                  ),
                                  myLocationEnabled: true,
                                  myLocationButtonEnabled: false,
                                  zoomControlsEnabled: false,
                                  mapToolbarEnabled: false,
                                  markers: {
                                    Marker(
                                      markerId:
                                          const MarkerId('selected_location'),
                                      position: target,
                                      infoWindow: InfoWindow(
                                        title: sel.title,
                                        snippet: sel.fullAddress,
                                      ),
                                    ),
                                  },
                                ),
                        ),
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
            Text(
              'SAVED ADDRESSES',
              style: AppTextStyles.bodySmall.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textMuted,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 10),

            // Saved Addresses
            BlocBuilder<AddressBloc, AddressState>(
              builder: (context, state) {
                if (state is AddressLoaded) {
                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: state.addresses.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final addr = state.addresses[index];
                      final isSelected = state.selectedAddress?.id == addr.id;

                      IconData iconData = Icons.location_on_outlined;
                      if (addr.title.toLowerCase().contains('home')) {
                        iconData = Icons.home_outlined;
                      } else if (addr.title.toLowerCase().contains('work')) {
                        iconData = Icons.work_outline;
                      }

                      return InkWell(
                        onTap: () {
                          context
                              .read<AddressBloc>()
                              .add(SelectAddressEvent(addr.id));
                          Navigator.pop(context);
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.primary
                                  : AppColors.border,
                              width: isSelected ? 1.8 : 1,
                            ),
                            color: isSelected
                                ? AppColors.primaryLight.withOpacity(0.3)
                                : Colors.white,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                iconData,
                                color: isSelected
                                    ? AppColors.primary
                                    : AppColors.textSecondary,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          addr.title,
                                          style:
                                              AppTextStyles.heading3.copyWith(
                                            fontSize: 14,
                                            color: isSelected
                                                ? AppColors.primary
                                                : AppColors.textPrimary,
                                          ),
                                        ),
                                        if (isSelected) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.primary,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              'SELECTED',
                                              style: AppTextStyles.bodySmall
                                                  .copyWith(
                                                color: Colors.white,
                                                fontSize: 9,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      addr.fullAddress,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.bodySmall.copyWith(
                                        color: AppColors.textSecondary,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                }
                return const SizedBox.shrink();
              },
            ),

            const SizedBox(height: 16),
            // Add New Address
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                AppNav.push(
                  context,
                  SmoothPageRoute(page: const AddAddressScreen()),
                );
              },
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add New Address on Map'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
