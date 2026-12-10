import 'package:equatable/equatable.dart';
import '../../data/models/address_model.dart';

abstract class AddressState extends Equatable {
  const AddressState();
  @override
  List<Object?> get props => [];
}

class AddressInitial extends AddressState {}

class AddressLoading extends AddressState {}

class AddressLoaded extends AddressState {
  final List<AddressModel> addresses;
  final AddressModel? selectedAddress;

  /// True while an address request is in flight.
  final bool isSaving;

  /// Last API error (null when the last request succeeded).
  final String? errorMessage;

  const AddressLoaded({
    required this.addresses,
    this.selectedAddress,
    this.isSaving = false,
    this.errorMessage,
  });

  /// Saved (server) address to deliver to: the selected one if it is saved,
  /// otherwise the default / first saved address.
  AddressModel? get deliveryAddress {
    if (selectedAddress?.isSaved == true) return selectedAddress;
    final saved = addresses.where((a) => a.isSaved).toList();
    if (saved.isEmpty) return null;
    return saved.firstWhere((a) => a.isDefault, orElse: () => saved.first);
  }

  AddressLoaded copyWith({
    List<AddressModel>? addresses,
    AddressModel? selectedAddress,
    bool clearSelected = false,
    bool? isSaving,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AddressLoaded(
      addresses: addresses ?? this.addresses,
      selectedAddress:
          clearSelected ? null : (selectedAddress ?? this.selectedAddress),
      isSaving: isSaving ?? this.isSaving,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [addresses, selectedAddress, isSaving, errorMessage];
}
