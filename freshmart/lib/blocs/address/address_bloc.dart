import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/token_storage.dart';
import '../../data/models/address_model.dart';
import '../../data/repositories/address_repository.dart';
import 'address_event.dart';
import 'address_state.dart';

class AddressBloc extends Bloc<AddressEvent, AddressState> {
  AddressBloc({AddressRepository? repository})
      : _repository = repository ?? AddressRepository(),
        super(AddressInitial()) {
    on<LoadAddressesEvent>(_onLoadAddresses);
    on<SelectAddressEvent>(_onSelectAddress);
    on<AddAddressEvent>(_onAddAddress);
    on<UpdateAddressEvent>(_onUpdateAddress);
    on<DeleteAddressEvent>(_onDeleteAddress);
    on<SetCurrentLocationEvent>(_onSetCurrentLocation);
    on<ResetAddressesEvent>(_onReset);
  }

  final AddressRepository _repository;
  bool _isLoadingAddresses = false;

  static const _gpsId = 'addr_gps';

  String _err(Object e) => e is ApiException
      ? e.message
      : 'Something went wrong. Please try again.';

  Future<bool> _loggedIn() async {
    final t = await TokenStorage.instance.readTokens();
    return t != null && t.isValid;
  }

  AddressLoaded get _loaded => state is AddressLoaded
      ? state as AddressLoaded
      : const AddressLoaded(addresses: []);

  AddressModel? get _gps {
    final g = _loaded.addresses.where((a) => a.id == _gpsId);
    return g.isNotEmpty ? g.first : null;
  }

  /// GET /addresses
  Future<void> _onLoadAddresses(
      LoadAddressesEvent event, Emitter<AddressState> emit) async {
    if (!await _loggedIn()) {
      final gps = _gps;
      emit(AddressLoaded(
          addresses: gps != null ? [gps] : const [], selectedAddress: gps));
      return;
    }
    if (_isLoadingAddresses) return;
    _isLoadingAddresses = true;

    if (state is! AddressLoaded) emit(AddressLoading());
    try {
      final saved = await _repository.getAddresses();
      final current = _loaded;
      final gps = _gps;

      // Keep the user's current choice if it still exists.
      final prevSel = current.selectedAddress;
      AddressModel? selected;
      if (prevSel != null && prevSel.id == _gpsId) {
        selected = prevSel;
      } else if (prevSel != null) {
        final match = saved.where((a) => a.id == prevSel.id);
        if (match.isNotEmpty) selected = match.first;
      }
      selected ??= saved.isEmpty
          ? gps
          : saved.firstWhere((a) => a.isDefault, orElse: () => saved.first);

      emit(AddressLoaded(
        addresses: [if (gps != null) gps, ...saved],
        selectedAddress: selected,
      ));
    } catch (e) {
      emit(_loaded.copyWith(errorMessage: _err(e)));
    } finally {
      _isLoadingAddresses = false;
    }
  }

  /// Selects an address locally and persists it as default on the server
  /// via PATCH /addresses/{id}/default when it is a saved server address.
  Future<void> _onSelectAddress(
      SelectAddressEvent event, Emitter<AddressState> emit) async {
    if (state is! AddressLoaded) return;
    final current = state as AddressLoaded;
    if (current.addresses.isEmpty) return;
    final selected = current.addresses.firstWhere(
      (a) => a.id == event.addressId,
      orElse: () => current.selectedAddress ?? current.addresses.first,
    );
    emit(current.copyWith(selectedAddress: selected, clearError: true));

    if (selected.isSaved && !selected.isDefault && await _loggedIn()) {
      try {
        await _repository.setDefault(selected.id);
        final after = _loaded;
        final updatedList = after.addresses
            .map((a) => !a.isSaved
                ? a
                : a.copyWith(isDefault: a.id == selected.id))
            .toList();
        emit(after.copyWith(
          addresses: updatedList,
          selectedAddress: after.selectedAddress?.id == selected.id
              ? selected.copyWith(isDefault: true)
              : after.selectedAddress,
        ));
      } catch (_) {
        // Keep local selection even if setting server default fails.
      }
    }
  }

  /// PATCH /addresses/{id}
  Future<void> _onUpdateAddress(
      UpdateAddressEvent event, Emitter<AddressState> emit) async {
    if (state is! AddressLoaded) return;
    final current = state as AddressLoaded;
    final updatedOptimistic = current.addresses
        .map((a) => a.id == event.address.id ? event.address : a)
        .toList();
    emit(current.copyWith(
      addresses: updatedOptimistic,
      selectedAddress: current.selectedAddress?.id == event.address.id
          ? event.address
          : current.selectedAddress,
      isSaving: true,
      clearError: true,
    ));

    if (!event.address.isSaved || !await _loggedIn()) {
      emit(_loaded.copyWith(isSaving: false));
      return;
    }

    try {
      final updated = await _repository.updateAddress(event.address);
      final after = _loaded;
      final list = after.addresses
          .map((a) => a.id == updated.id ? updated : a)
          .toList();
      emit(after.copyWith(
        addresses: list,
        selectedAddress: after.selectedAddress?.id == updated.id
            ? updated
            : after.selectedAddress,
        isSaving: false,
      ));
    } catch (e) {
      emit(current.copyWith(isSaving: false, errorMessage: _err(e)));
    }
  }

  /// POST /addresses
  Future<void> _onAddAddress(
      AddAddressEvent event, Emitter<AddressState> emit) async {
    final current = _loaded;

    // Optimistic insert so the UI updates immediately.
    final optimistic = List<AddressModel>.from(current.addresses)
      ..add(event.address);
    emit(current.copyWith(
      addresses: optimistic,
      selectedAddress:
          event.address.isDefault ? event.address : current.selectedAddress,
      isSaving: true,
      clearError: true,
    ));

    if (!await _loggedIn()) {
      emit(_loaded.copyWith(
        addresses: current.addresses,
        selectedAddress: current.selectedAddress,
        isSaving: false,
        errorMessage: 'Please sign in to save an address.',
      ));
      return;
    }

    try {
      final created = await _repository.createAddress(event.address);
      final after = _loaded;
      var list = after.addresses
          .map((a) => a.id == event.address.id ? created : a)
          .toList();
      if (created.isDefault) {
        list = list
            .map((a) => a.id != created.id && a.isSaved && a.isDefault
                ? a.copyWith(isDefault: false)
                : a)
            .toList();
      }
      emit(after.copyWith(
        addresses: list,
        selectedAddress: after.selectedAddress?.id == event.address.id
            ? created
            : after.selectedAddress,
        isSaving: false,
      ));
    } catch (e) {
      // Roll back the optimistic insert.
      final after = _loaded;
      emit(AddressLoaded(
        addresses:
            after.addresses.where((a) => a.id != event.address.id).toList(),
        selectedAddress: after.selectedAddress?.id == event.address.id
            ? current.selectedAddress
            : after.selectedAddress,
        errorMessage: _err(e),
      ));
    }
  }

  /// DELETE /addresses/{id}
  Future<void> _onDeleteAddress(
      DeleteAddressEvent event, Emitter<AddressState> emit) async {
    if (state is! AddressLoaded) return;
    final current = state as AddressLoaded;
    final target = current.addresses.where((a) => a.id == event.addressId);
    if (target.isEmpty) return;

    final updatedList = List<AddressModel>.from(current.addresses)
      ..removeWhere((a) => a.id == event.addressId);
    final newSelected = current.selectedAddress?.id == event.addressId
        ? (updatedList.isNotEmpty ? updatedList.first : null)
        : current.selectedAddress;
    emit(AddressLoaded(
        addresses: updatedList, selectedAddress: newSelected, isSaving: true));

    if (!target.first.isSaved) {
      emit(_loaded.copyWith(isSaving: false));
      return;
    }

    try {
      await _repository.deleteAddress(event.addressId);
      emit(_loaded.copyWith(isSaving: false));
    } catch (e) {
      emit(current.copyWith(isSaving: false, errorMessage: _err(e)));
    }
  }

  void _onSetCurrentLocation(
      SetCurrentLocationEvent event, Emitter<AddressState> emit) {
    String street = event.locality.trim().isNotEmpty
        ? event.locality.trim()
        : event.subLocality.trim();
    if (street.isEmpty ||
        street.toLowerCase().contains('lat ') ||
        RegExp(r'\d+\.\d+.*,.*\d+\.\d+').hasMatch(street)) {
      street = 'MVP Colony, Visakhapatnam';
    }

    String city = event.subLocality.trim().isNotEmpty
        ? event.subLocality.trim()
        : 'Visakhapatnam';
    if (city.toLowerCase().contains('lat ') ||
        RegExp(r'\d+\.\d+').hasMatch(city)) {
      city = 'Visakhapatnam';
    }

    final gpsAddress = AddressModel(
      id: _gpsId,
      title: 'Current Location',
      recipientName: 'Me',
      phone: '',
      houseNumber: event.houseNumber,
      streetAddress: street,
      landmark: '',
      city: city,
      postalCode: event.postalCode.isNotEmpty ? event.postalCode : '530017',
      state: event.state.isNotEmpty ? event.state : 'Andhra Pradesh',
      isDefault: false,
      latitude: event.latitude,
      longitude: event.longitude,
    );

    if (state is AddressLoaded) {
      final current = state as AddressLoaded;
      // Replace any previous GPS address, keep all others
      final updatedList = [
        gpsAddress,
        ...current.addresses.where((a) => a.id != _gpsId),
      ];
      emit(current.copyWith(
        addresses: updatedList,
        selectedAddress: gpsAddress,
      ));
    } else {
      // Bloc not loaded yet - emit fresh state
      emit(AddressLoaded(
        addresses: [gpsAddress],
        selectedAddress: gpsAddress,
      ));
    }
  }

  void _onReset(ResetAddressesEvent event, Emitter<AddressState> emit) {
    final gps = _gps;
    emit(AddressLoaded(
        addresses: gps != null ? [gps] : const [], selectedAddress: gps));
  }
}
