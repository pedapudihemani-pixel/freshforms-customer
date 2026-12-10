import 'package:equatable/equatable.dart';
import '../../data/models/address_model.dart';

abstract class AddressEvent extends Equatable {
  const AddressEvent();
  @override
  List<Object?> get props => [];
}

class LoadAddressesEvent extends AddressEvent {}

class SelectAddressEvent extends AddressEvent {
  final String addressId;
  const SelectAddressEvent(this.addressId);
  @override
  List<Object?> get props => [addressId];
}

class AddAddressEvent extends AddressEvent {
  final AddressModel address;
  const AddAddressEvent(this.address);
  @override
  List<Object?> get props => [address];
}

class UpdateAddressEvent extends AddressEvent {
  final AddressModel address;
  const UpdateAddressEvent(this.address);
  @override
  List<Object?> get props => [address];
}

class DeleteAddressEvent extends AddressEvent {
  final String addressId;
  const DeleteAddressEvent(this.addressId);
  @override
  List<Object?> get props => [addressId];
}

class SetCurrentLocationEvent extends AddressEvent {
  final String locality;
  final String subLocality;
  final double latitude;
  final double longitude;
  final String houseNumber;
  final String postalCode;
  final String state;

  const SetCurrentLocationEvent({
    required this.locality,
    required this.subLocality,
    required this.latitude,
    required this.longitude,
    this.houseNumber = '',
    this.postalCode = '',
    this.state = '',
  });

  @override
  List<Object?> get props => [
        locality,
        subLocality,
        latitude,
        longitude,
        houseNumber,
        postalCode,
        state,
      ];
}

/// Clears addresses on logout.
class ResetAddressesEvent extends AddressEvent {}
