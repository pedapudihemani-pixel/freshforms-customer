import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../blocs/address/address_bloc.dart';
import '../../../blocs/address/address_event.dart';
import '../../../blocs/address/address_state.dart';
import '../../../blocs/auth/auth_bloc.dart';
import '../../../blocs/auth/auth_state.dart';
import '../../../core/services/google_maps_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_ui.dart';
import '../../../core/utils/page_transitions.dart';
import '../../../data/models/address_model.dart';
import '../../../data/repositories/address_repository.dart';
import '../../../data/repositories/store_settings_repository.dart';
import '../../widgets/osm_fallback_map.dart';

class AddAddressScreen extends StatefulWidget implements RepeatableScreen {
  final AddressModel? existingAddress;

  const AddAddressScreen({super.key, this.existingAddress});

  @override
  State<AddAddressScreen> createState() => _AddAddressScreenState();
}

class _AddAddressScreenState extends State<AddAddressScreen> {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();
  String _selectedTag = 'Home';
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _houseController = TextEditingController();
  final _streetController = TextEditingController();
  final _landmarkController = TextEditingController();
  final _cityController = TextEditingController();
  final _pincodeController = TextEditingController();
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  String _stateName = '';

  GoogleMapController? _mapController;
  LatLng? _selectedLatLng;
  String _resolvedTitle = '';
  String _resolvedMapAddress = '';
  bool _isLocating = false;

  // Swiggy-style real-time place search state
  Timer? _searchDebounce;
  bool _isSearchingPlaces = false;
  bool _hasSearchedOnce = false;
  List<GeocodedPlace> _searchResults = const [];

  bool get _isEditing => widget.existingAddress != null;

  void _populateFromAddress(AddressModel addr) {
    final tag = addr.title;
    _selectedTag = ['Home', 'Work', 'Other'].contains(tag) ? tag : 'Other';
    _nameController.text = addr.recipientName;
    final digits = addr.phone.replaceAll(RegExp(r'[^0-9]'), '');
    _phoneController.text =
        digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    _houseController.text = addr.houseNumber;
    _streetController.text = addr.streetAddress;
    _landmarkController.text = addr.landmark;
    _cityController.text = addr.city;
    _pincodeController.text = addr.postalCode;
    if (addr.state.isNotEmpty) {
      _stateName = addr.state;
    }
    _resolvedTitle = addr.streetAddress.isNotEmpty
        ? addr.streetAddress
        : (addr.city.isNotEmpty ? addr.city : addr.title);
    _resolvedMapAddress = addr.fullAddress;
    if (addr.latitude != null && addr.longitude != null) {
      _selectedLatLng = LatLng(addr.latitude!, addr.longitude!);
    }
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existingAddress;
    if (existing != null) {
      _populateFromAddress(existing);
      if (existing.isSaved && existing.id.isNotEmpty) {
        AddressRepository().getAddressById(existing.id).then((fresh) {
          if (mounted) {
            setState(() => _populateFromAddress(fresh));
            _ensureInitialMapPosition(fromExisting: fresh);
          }
        }).catchError((_) {
          _ensureInitialMapPosition(fromExisting: existing);
        });
      } else {
        _ensureInitialMapPosition(fromExisting: existing);
      }
      return;
    }

    final authState = context.read<AuthBloc>().state;
    if (authState is AuthenticatedState) {
      _nameController.text = authState.user.name;
      final digits = authState.user.phone.replaceAll(RegExp(r'[^0-9]'), '');
      _phoneController.text =
          digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ensureInitialMapPosition();
    });
  }

  Future<void> _ensureInitialMapPosition({AddressModel? fromExisting}) async {
    if (_selectedLatLng != null) {
      _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(_selectedLatLng!, 16.5),
      );
      await _updatePinAndReverseGeocode(
        _selectedLatLng!,
        overwriteFields: !_isEditing && _streetController.text.trim().isEmpty,
      );
      return;
    }

    if (fromExisting != null && fromExisting.fullAddress.trim().isNotEmpty) {
      final geocoded = await GoogleMapsService.instance
          .geocodeAddress(fromExisting.fullAddress);
      if (geocoded != null && mounted) {
        setState(() {
          _selectedLatLng = geocoded;
          _resolvedMapAddress = fromExisting.fullAddress;
        });
        _mapController?.animateCamera(
          CameraUpdate.newLatLngZoom(geocoded, 16.5),
        );
        return;
      }
    }

    if (!mounted) return;
    final addrState = context.read<AddressBloc>().state;
    if (addrState is AddressLoaded &&
        addrState.selectedAddress?.latitude != null &&
        addrState.selectedAddress?.longitude != null &&
        !_isEditing) {
      final sel = addrState.selectedAddress!;
      await _updatePinAndReverseGeocode(
        LatLng(sel.latitude!, sel.longitude!),
        overwriteFields: _streetController.text.trim().isEmpty,
      );
      return;
    }

    await _locateCurrentGps(
      overwriteFields: !_isEditing && _streetController.text.trim().isEmpty,
    );

    if (_selectedLatLng == null && mounted) {
      final storeAddr =
          StoreSettingsRepository.instance.current.address.trim();
      if (storeAddr.isNotEmpty) {
        final storeCoords =
            await GoogleMapsService.instance.geocodeAddress(storeAddr);
        if (storeCoords != null && mounted) {
          await _updatePinAndReverseGeocode(
            storeCoords,
            overwriteFields: false,
          );
        }
      }
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < 2) {
      setState(() {
        _isSearchingPlaces = false;
        _hasSearchedOnce = false;
        _searchResults = const [];
      });
      return;
    }
    setState(() => _isSearchingPlaces = true);
    _searchDebounce = Timer(const Duration(milliseconds: 300), () async {
      final results = await GoogleMapsService.instance.searchPlaces(
        trimmed,
        bias: _selectedLatLng,
      );
      if (!mounted) return;
      setState(() {
        _isSearchingPlaces = false;
        _hasSearchedOnce = true;
        _searchResults = results;
      });
    });
  }

  Future<void> _onSearchSubmitted(String value) async {
    final trimmed = value.trim();
    if (trimmed.length < 2) return;
    _searchDebounce?.cancel();
    setState(() => _isSearchingPlaces = true);
    final results = await GoogleMapsService.instance.searchPlaces(
      trimmed,
      bias: _selectedLatLng,
    );
    if (!mounted) return;
    setState(() {
      _isSearchingPlaces = false;
      _hasSearchedOnce = true;
      _searchResults = results;
    });
    if (results.length == 1) {
      await _selectSearchedPlace(results.first);
    }
  }

  Future<void> _selectSearchedPlace(GeocodedPlace place) async {
    _searchFocusNode.unfocus();
    final latLng = LatLng(place.latitude, place.longitude);
    setState(() {
      _searchController.text = place.displayTitle;
      _searchResults = const [];
      _hasSearchedOnce = false;
      _selectedLatLng = latLng;
      _resolvedTitle = place.displayTitle;
      _resolvedMapAddress = place.displaySubtitle;
      if (place.houseNumber.isNotEmpty) {
        _houseController.text = place.houseNumber;
      }
      if (place.streetAddress.isNotEmpty) {
        _streetController.text = place.streetAddress;
      } else if (place.locality.isNotEmpty) {
        _streetController.text = place.locality;
      } else if (place.displayTitle.isNotEmpty) {
        _streetController.text = place.displayTitle;
      }
      if (place.landmark.isNotEmpty) {
        _landmarkController.text = place.landmark;
      }
      if (place.city.isNotEmpty) {
        _cityController.text = place.city;
      }
      if (place.postalCode.isNotEmpty) {
        _pincodeController.text = place.postalCode;
      }
      if (place.state.isNotEmpty) {
        _stateName = place.state;
      }
    });

    _mapController?.animateCamera(CameraUpdate.newLatLngZoom(latLng, 16.5));

    // Enrich missing pincode/city/street via reverseGeocode
    if (place.postalCode.isEmpty || place.city.isEmpty) {
      await _updatePinAndReverseGeocode(latLng, overwriteFields: true);
    }
  }

  /// Opens the Swiggy-style Location Search Modal Sheet when the user taps
  /// the `CHANGE` button on the pinned location banner.
  Future<void> _openChangeLocationSheet() async {
    final result = await showModalBottomSheet<_LocationSheetSelection>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _SwiggyLocationSearchSheet(
        currentLatLng: _selectedLatLng,
        initialQuery: '',
      ),
    );

    if (!mounted || result == null) return;

    // Scroll smoothly to top so user sees the updated map & pin banner
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }

    if (result.useCurrentGps) {
      await _locateCurrentGps(overwriteFields: true);
    } else if (result.place != null) {
      await _selectSearchedPlace(result.place!);
    }
  }

  Future<void> _locateCurrentGps({bool overwriteFields = true}) async {
    if (_isLocating) return;
    setState(() => _isLocating = true);
    try {
      final pos = await GoogleMapsService.instance.getCurrentPosition();
      if (pos != null && mounted) {
        final latLng = LatLng(pos.latitude, pos.longitude);
        await _updatePinAndReverseGeocode(
          latLng,
          overwriteFields: overwriteFields,
        );
      }
    } catch (_) {}
    if (mounted) {
      setState(() => _isLocating = false);
    }
  }

  Future<void> _updatePinAndReverseGeocode(
    LatLng latLng, {
    bool overwriteFields = true,
  }) async {
    setState(() {
      _selectedLatLng = latLng;
      _isLocating = true;
    });
    _mapController?.animateCamera(CameraUpdate.newLatLngZoom(latLng, 16.5));

    final place = await GoogleMapsService.instance.reverseGeocode(
      latLng.latitude,
      latLng.longitude,
    );
    if (!mounted) return;

    setState(() {
      _isLocating = false;
      if (place != null) {
        _resolvedTitle = place.displayTitle;
        _resolvedMapAddress = place.displaySubtitle;
        if (overwriteFields) {
          if (place.houseNumber.isNotEmpty) {
            _houseController.text = place.houseNumber;
          }
          if (place.streetAddress.isNotEmpty) {
            _streetController.text = place.streetAddress;
          } else if (place.locality.isNotEmpty) {
            _streetController.text = place.locality;
          }
          if (place.landmark.isNotEmpty) {
            _landmarkController.text = place.landmark;
          }
          if (place.city.isNotEmpty) {
            _cityController.text = place.city;
          }
          if (place.postalCode.isNotEmpty) {
            _pincodeController.text = place.postalCode;
          }
        }
        if (place.state.isNotEmpty) {
          _stateName = place.state;
        }
      }
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _scrollController.dispose();
    _mapController?.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _houseController.dispose();
    _streetController.dispose();
    _landmarkController.dispose();
    _cityController.dispose();
    _pincodeController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _onSaveAddress() async {
    if (!_formKey.currentState!.validate()) return;

    LatLng? coords = _selectedLatLng;
    if (coords == null) {
      final fullText = [
        _houseController.text.trim(),
        _streetController.text.trim(),
        _landmarkController.text.trim(),
        _cityController.text.trim(),
        _pincodeController.text.trim(),
      ].where((s) => s.isNotEmpty).join(', ');
      coords = await GoogleMapsService.instance.geocodeAddress(fullText);
    }

    if (!mounted) return;
    final existing = widget.existingAddress;
    final address = AddressModel(
      id: existing?.id ?? 'addr_${DateTime.now().millisecondsSinceEpoch}',
      title: _selectedTag,
      recipientName: _nameController.text.trim(),
      phone:
          '+91${_phoneController.text.trim().replaceAll(RegExp(r'[^0-9]'), '')}',
      houseNumber: _houseController.text.trim(),
      streetAddress: _streetController.text.trim(),
      landmark: _landmarkController.text.trim(),
      city: _cityController.text.trim(),
      postalCode: _pincodeController.text.trim(),
      state: _stateName.isNotEmpty ? _stateName : _cityController.text.trim(),
      isDefault: existing?.isDefault ?? true,
      isSaved: existing?.isSaved ?? false,
      latitude: coords?.latitude ?? existing?.latitude,
      longitude: coords?.longitude ?? existing?.longitude,
    );

    if (_isEditing) {
      context.read<AddressBloc>().add(UpdateAddressEvent(address));
      AppSnackBar.success(context, 'Address updated successfully! 📍');
    } else {
      context.read<AddressBloc>().add(AddAddressEvent(address));
      AppSnackBar.success(context, 'Address saved successfully! 📍');
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        title: Text(
          _isEditing ? 'Edit Delivery Address' : 'Select Delivery Location',
          style: AppTextStyles.heading2.copyWith(fontSize: 17.5),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.of(context).padding.bottom + 16,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 14,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: ElevatedButton(
          onPressed: _onSaveAddress,
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(double.infinity, 52),
            backgroundColor: AppColors.primary,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: Text(
            'Save Address & Proceed',
            style: AppTextStyles.button.copyWith(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
      body: SingleChildScrollView(
        controller: _scrollController,
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── 1. Swiggy-Style Top Search Header (Outside Web Map Iframe) ──
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFE2E8F0),
                        width: 1.2,
                      ),
                    ),
                    child: TextField(
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      onChanged: _onSearchChanged,
                      onSubmitted: _onSearchSubmitted,
                      textInputAction: TextInputAction.search,
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0F172A),
                      ),
                      decoration: InputDecoration(
                        hintText:
                            'Search for area, street name, landmark...',
                        hintStyle: AppTextStyles.bodySmall.copyWith(
                          color: const Color(0xFF94A3B8),
                          fontSize: 13,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: AppColors.primary,
                          size: 22,
                        ),
                        suffixIcon: _isSearchingPlaces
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
                            : (_searchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: Color(0xFF64748B),
                                    ),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() {
                                        _searchResults = const [];
                                        _isSearchingPlaces = false;
                                        _hasSearchedOnce = false;
                                      });
                                    },
                                  )
                                : null),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                      ),
                    ),
                  ),

                  // Live Autocomplete Search Results Dropdown (Outside Map Iframe so every click works on Web!)
                  if (_searchResults.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 8),
                      constraints: const BoxConstraints(maxHeight: 250),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.08),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        shrinkWrap: true,
                        itemCount: _searchResults.length,
                        separatorBuilder: (_, __) => const Divider(
                          height: 1,
                          indent: 48,
                          color: Color(0xFFF1F5F9),
                        ),
                        itemBuilder: (context, index) {
                          final place = _searchResults[index];
                          double? distKm;
                          if (_selectedLatLng != null) {
                            distKm = GoogleMapsService.instance.distanceKm(
                              _selectedLatLng!,
                              LatLng(place.latitude, place.longitude),
                            );
                          }
                          return InkWell(
                            onTap: () => _selectSearchedPlace(place),
                            borderRadius: BorderRadius.circular(10),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 11,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    margin: const EdgeInsets.only(top: 2),
                                    padding: const EdgeInsets.all(6),
                                    decoration: const BoxDecoration(
                                      color: AppColors.primaryLight,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.north_west_rounded,
                                      size: 14,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          place.displayTitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              AppTextStyles.heading3.copyWith(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFF0F172A),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          place.displaySubtitle,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              AppTextStyles.bodySmall.copyWith(
                                            fontSize: 11.5,
                                            color: const Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (distKm != null && distKm > 0.1) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      '${distKm.toStringAsFixed(1)} km',
                                      style: AppTextStyles.bodySmall.copyWith(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    )
                  else if (_hasSearchedOnce &&
                      !_isSearchingPlaces &&
                      _searchController.text.trim().length >= 2)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: Color(0xFF64748B),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'No matching places found. Try searching a nearby area, city, or pincode.',
                              style: AppTextStyles.bodySmall.copyWith(
                                fontSize: 12,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            // ── 2. Interactive Google Map Section ──────────────────────────
            SizedBox(
              height: 275,
              width: double.infinity,
              child: _selectedLatLng == null
                  ? Container(
                      color: const Color(0xFFEFF6EE),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_isLocating)
                              const CircularProgressIndicator(
                                color: AppColors.primary,
                              )
                            else
                              const Icon(
                                Icons.location_searching_rounded,
                                size: 40,
                                color: AppColors.primary,
                              ),
                            const SizedBox(height: 12),
                            Text(
                              _isLocating
                                  ? 'Detecting your live location...'
                                  : 'Search above or tap Use Current Location below',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : MapTileFallback(
                      builder: (context, useOsm) => useOsm
                          ? OsmAddressPickerMap(
                              target: _selectedLatLng!,
                              zoom: 16.5,
                              onTap: (latLng) {
                                _searchFocusNode.unfocus();
                                setState(() => _searchResults = const []);
                                _updatePinAndReverseGeocode(
                                  latLng,
                                  overwriteFields: true,
                                );
                              },
                            )
                          : GoogleMap(
                              initialCameraPosition: CameraPosition(
                                target: _selectedLatLng!,
                                zoom: 16.5,
                              ),
                              myLocationEnabled: true,
                              myLocationButtonEnabled: false,
                              zoomControlsEnabled: true,
                              mapToolbarEnabled: false,
                              gestureRecognizers: <Factory<
                                  OneSequenceGestureRecognizer>>{
                                Factory<OneSequenceGestureRecognizer>(
                                  () => EagerGestureRecognizer(),
                                ),
                              },
                              onMapCreated: (controller) {
                                _mapController = controller;
                              },
                              onTap: (latLng) {
                                _searchFocusNode.unfocus();
                                setState(() => _searchResults = const []);
                                _updatePinAndReverseGeocode(
                                  latLng,
                                  overwriteFields: true,
                                );
                              },
                              markers: {
                                Marker(
                                  markerId: const MarkerId('delivery_pin'),
                                  position: _selectedLatLng!,
                                  draggable: true,
                                  onDragEnd: (latLng) =>
                                      _updatePinAndReverseGeocode(
                                    latLng,
                                    overwriteFields: true,
                                  ),
                                  infoWindow: InfoWindow(
                                    title: _resolvedTitle.isNotEmpty
                                        ? _resolvedTitle
                                        : 'Order will be delivered here',
                                    snippet:
                                        'Tap or drag pin to exact delivery spot',
                                  ),
                                ),
                              },
                            ),
                    ),
            ),

            // ── 2b. Swiggy/Zomato "Use Current Location (GPS)" Bar (Outside Web Iframe)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: const BoxDecoration(
                color: Color(0xFFF0FDF4),
                border: Border(
                  top: BorderSide(color: Color(0xFFDCFCE7)),
                  bottom: BorderSide(color: Color(0xFFDCFCE7)),
                ),
              ),
              child: Row(
                children: [
                  InkWell(
                    onTap: _isLocating
                        ? null
                        : () => _locateCurrentGps(overwriteFields: true),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppColors.primary.withOpacity(0.35),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withOpacity(0.08),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isLocating)
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.primary,
                              ),
                            )
                          else
                            const Icon(
                              Icons.my_location_rounded,
                              size: 16,
                              color: AppColors.primary,
                            ),
                          const SizedBox(width: 6),
                          Text(
                            _isLocating
                                ? 'Fetching GPS...'
                                : 'Use current location',
                            style: AppTextStyles.button.copyWith(
                              color: AppColors.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Tap anywhere on map or drag pin to adjust exact spot',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySmall.copyWith(
                        fontSize: 11,
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── 3. Swiggy-Style Pinned Location Summary Banner + CHANGE ────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  bottom: BorderSide(color: Color(0xFFE2E8F0)),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.location_on_rounded,
                      color: AppColors.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _resolvedTitle.isNotEmpty
                              ? _resolvedTitle
                              : (_streetController.text.isNotEmpty
                                  ? _streetController.text
                                  : 'Select Delivery Area'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.heading2.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _isLocating
                              ? 'Fetching exact street address...'
                              : (_resolvedMapAddress.isNotEmpty
                                  ? _resolvedMapAddress
                                  : 'Tap on the map or search above to pin your exact delivery spot'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: const Color(0xFF64748B),
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _openChangeLocationSheet,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      side: const BorderSide(color: AppColors.primary),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      'CHANGE',
                      style: AppTextStyles.button.copyWith(
                        color: AppColors.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── 4. Address Form Section ────────────────────────────────────
            Padding(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Save Address As Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SAVE ADDRESS AS',
                            style: AppTextStyles.bodySmall.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF64748B),
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: ['Home', 'Work', 'Other'].map((tag) {
                              final isSelected = _selectedTag == tag;
                              IconData icon = Icons.home_rounded;
                              if (tag == 'Work') icon = Icons.work_rounded;
                              if (tag == 'Other') {
                                icon = Icons.location_on_rounded;
                              }

                              return Expanded(
                                child: GestureDetector(
                                  onTap: () =>
                                      setState(() => _selectedTag = tag),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    margin: EdgeInsets.only(
                                      right: tag == 'Other' ? 0 : 10,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? AppColors.primaryLight
                                          : const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: isSelected
                                            ? AppColors.primary
                                            : const Color(0xFFE2E8F0),
                                        width: isSelected ? 1.6 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          icon,
                                          size: 16,
                                          color: isSelected
                                              ? AppColors.primary
                                              : AppColors.textSecondary,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          tag,
                                          style:
                                              AppTextStyles.bodyMedium.copyWith(
                                            fontSize: 13,
                                            fontWeight: isSelected
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            color: isSelected
                                                ? AppColors.primaryDark
                                                : AppColors.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Complete Address Details Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'COMPLETE ADDRESS DETAILS',
                            style: AppTextStyles.bodySmall.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF64748B),
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _houseController,
                            decoration: const InputDecoration(
                              labelText: 'House / Flat / Floor / Building *',
                              prefixIcon: Icon(
                                Icons.home_work_outlined,
                                size: 20,
                              ),
                            ),
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'Please enter house / flat / building no.'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _streetController,
                            decoration: const InputDecoration(
                              labelText: 'Apartment / Road / Area / Colony *',
                              prefixIcon: Icon(
                                Icons.signpost_outlined,
                                size: 20,
                              ),
                            ),
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'Please enter road or area'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _landmarkController,
                            decoration: const InputDecoration(
                              labelText:
                                  'Nearby Landmark / Directions (Optional)',
                              prefixIcon: Icon(
                                Icons.place_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _cityController,
                                  decoration: const InputDecoration(
                                    labelText: 'City *',
                                  ),
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                          ? 'Enter city'
                                          : null,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextFormField(
                                  controller: _pincodeController,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Pincode *',
                                  ),
                                  validator: (v) =>
                                      v == null || v.trim().length < 6
                                          ? 'Enter 6-digit pin'
                                          : null,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Receiver Contact Details Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'RECEIVER DETAILS FOR THIS ADDRESS',
                            style: AppTextStyles.bodySmall.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF64748B),
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _nameController,
                            decoration: const InputDecoration(
                              labelText: 'Recipient Name *',
                              prefixIcon: Icon(
                                Icons.person_outline_rounded,
                                size: 20,
                              ),
                            ),
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'Please enter recipient name'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Phone Number *',
                              prefixText: '+91 ',
                              prefixIcon: Icon(
                                Icons.phone_outlined,
                                size: 20,
                              ),
                            ),
                            validator: (v) => v == null || v.trim().length < 10
                                ? 'Enter valid 10-digit phone number'
                                : null,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocationSheetSelection {
  final GeocodedPlace? place;
  final bool useCurrentGps;

  const _LocationSheetSelection({
    this.place,
    this.useCurrentGps = false,
  });
}

/// Dedicated Swiggy-Style Location Search Modal Sheet opened when clicking `CHANGE`.
class _SwiggyLocationSearchSheet extends StatefulWidget {
  final LatLng? currentLatLng;
  final String initialQuery;

  const _SwiggyLocationSearchSheet({
    required this.currentLatLng,
    required this.initialQuery,
  });

  @override
  State<_SwiggyLocationSearchSheet> createState() =>
      _SwiggyLocationSearchSheetState();
}

class _SwiggyLocationSearchSheetState
    extends State<_SwiggyLocationSearchSheet> {
  late final TextEditingController _queryController;
  final FocusNode _focusNode = FocusNode();
  Timer? _debounce;
  bool _loading = false;
  bool _searchedOnce = false;
  List<GeocodedPlace> _results = const [];

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController(text: widget.initialQuery);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < 2) {
      setState(() {
        _loading = false;
        _searchedOnce = false;
        _results = const [];
      });
      return;
    }

    setState(() => _loading = true);
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      final places = await GoogleMapsService.instance.searchPlaces(
        trimmed,
        bias: widget.currentLatLng,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _searchedOnce = true;
        _results = places;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final sheetHeight = MediaQuery.of(context).size.height * 0.85;

    return Container(
      height: sheetHeight,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        top: 14,
        left: 18,
        right: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Header row
          Row(
            children: [
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back_rounded, size: 22),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Search Delivery Location',
                  style: AppTextStyles.heading2.copyWith(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Auto-focused Swiggy Search Input
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.primary.withOpacity(0.5),
                width: 1.4,
              ),
            ),
            child: TextField(
              controller: _queryController,
              focusNode: _focusNode,
              autofocus: true,
              onChanged: _onQueryChanged,
              textInputAction: TextInputAction.search,
              style: AppTextStyles.bodyMedium.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF0F172A),
              ),
              decoration: InputDecoration(
                hintText: 'Search for area, street name, landmark...',
                hintStyle: AppTextStyles.bodySmall.copyWith(
                  color: const Color(0xFF94A3B8),
                  fontSize: 13.5,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppColors.primary,
                  size: 22,
                ),
                suffixIcon: _loading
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
                    : (_queryController.text.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _queryController.clear();
                              setState(() {
                                _results = const [];
                                _loading = false;
                                _searchedOnce = false;
                              });
                            },
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: Color(0xFF64748B),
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
          const SizedBox(height: 12),

          // Use Current Location via GPS Card
          InkWell(
            onTap: () {
              Navigator.pop(
                context,
                const _LocationSheetSelection(useCurrentGps: true),
              );
            },
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.primaryLight.withOpacity(0.45),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.primary.withOpacity(0.25),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.my_location_rounded,
                      color: Colors.white,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Use current location',
                          style: AppTextStyles.heading3.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                        Text(
                          'Using GPS to pin your exact location on map',
                          style: AppTextStyles.bodySmall.copyWith(
                            fontSize: 11.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.primary,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Search Results List
          Expanded(
            child: _results.isNotEmpty
                ? ListView.separated(
                    itemCount: _results.length,
                    separatorBuilder: (_, __) => const Divider(
                      height: 1,
                      indent: 48,
                      color: Color(0xFFF1F5F9),
                    ),
                    itemBuilder: (context, index) {
                      final place = _results[index];
                      double? distKm;
                      if (widget.currentLatLng != null) {
                        distKm = GoogleMapsService.instance.distanceKm(
                          widget.currentLatLng!,
                          LatLng(place.latitude, place.longitude),
                        );
                      }
                      return InkWell(
                        onTap: () {
                          Navigator.pop(
                            context,
                            _LocationSheetSelection(place: place),
                          );
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 12,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                margin: const EdgeInsets.only(top: 2),
                                padding: const EdgeInsets.all(8),
                                decoration: const BoxDecoration(
                                  color: AppColors.primaryLight,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.location_on_outlined,
                                  size: 16,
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
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF0F172A),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      place.displaySubtitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.bodySmall.copyWith(
                                        fontSize: 12,
                                        color: const Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (distKm != null && distKm > 0.1) ...[
                                const SizedBox(width: 8),
                                Text(
                                  '${distKm.toStringAsFixed(1)} km',
                                  style: AppTextStyles.bodySmall.copyWith(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF94A3B8),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  )
                : (_searchedOnce && !_loading)
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.search_off_rounded,
                              size: 42,
                              color: Color(0xFFCBD5E1),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No matching locations found',
                              style: AppTextStyles.heading3.copyWith(
                                fontSize: 14.5,
                                color: const Color(0xFF475569),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Try typing an area name, colony, street, or city',
                              style: AppTextStyles.bodySmall.copyWith(
                                fontSize: 12,
                                color: const Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      )
                    : Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight.withOpacity(0.5),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.travel_explore_rounded,
                                size: 30,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Search for your delivery area',
                              style: AppTextStyles.heading3.copyWith(
                                fontSize: 14.5,
                                color: const Color(0xFF334155),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Type at least 2 characters to see live suggestions',
                              style: AppTextStyles.bodySmall.copyWith(
                                fontSize: 12,
                                color: const Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
