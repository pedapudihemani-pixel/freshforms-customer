import 'package:equatable/equatable.dart';

class AddressModel extends Equatable {
  final String id;
  final String title; // "Home", "Work", "Other"
  final String recipientName;
  final String phone;
  final String houseNumber;
  final String streetAddress;
  final String landmark;
  final String city;
  final String postalCode;
  final bool isDefault;

  // ── Fields populated from the backend (optional for local addresses) ─────
  final String state;
  final double? latitude;
  final double? longitude;

  /// True when this address exists on the server (usable for orders).
  final bool isSaved;

  const AddressModel({
    required this.id,
    required this.title,
    required this.recipientName,
    required this.phone,
    required this.houseNumber,
    required this.streetAddress,
    this.landmark = '',
    this.city = '',
    this.postalCode = '',
    this.isDefault = false,
    this.state = '',
    this.latitude,
    this.longitude,
    this.isSaved = false,
  });

  String get fullAddress {
    final parts = <String>[
      if (houseNumber.trim().isNotEmpty) houseNumber.trim(),
      if (streetAddress.trim().isNotEmpty) streetAddress.trim(),
      if (landmark.trim().isNotEmpty) 'Near ${landmark.trim()}',
      if (city.trim().isNotEmpty) city.trim(),
      if (postalCode.trim().isNotEmpty) postalCode.trim(),
    ];
    return parts.join(', ');
  }

  /// Parses an address from GET/POST /addresses.
  factory AddressModel.fromJson(Map<String, dynamic> json) {
    String s(dynamic v) => v == null ? '' : v.toString();
    double? d(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
    return AddressModel(
      id: s(json['id']),
      title: s(json['label']).isNotEmpty ? s(json['label']) : 'Other',
      recipientName: s(json['recipientName']),
      phone: s(json['recipientPhone']),
      houseNumber: s(json['addressLine1']),
      streetAddress: s(json['addressLine2']),
      landmark: s(json['landmark']),
      city: s(json['city']),
      postalCode: s(json['postalCode']),
      isDefault: json['isDefault'] == true,
      state: s(json['state']),
      latitude: d(json['latitude']),
      longitude: d(json['longitude']),
      isSaved: true,
    );
  }

  static String _normalizePhone(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[\s\-()]'), '');
    if (cleaned.isEmpty) return '';
    if (cleaned.startsWith('+')) return cleaned;
    if (cleaned.length == 10 && RegExp(r'^\d{10}$').hasMatch(cleaned)) {
      return '+91$cleaned';
    }
    if (cleaned.length == 12 && cleaned.startsWith('91')) {
      return '+$cleaned';
    }
    return '+$cleaned';
  }

  /// Body for POST /addresses and PATCH /addresses/{id}.
  Map<String, dynamic> toRequestJson() => {
        'label': title.isNotEmpty ? title : 'Home',
        'recipientName': recipientName,
        'recipientPhone': _normalizePhone(phone),
        'addressLine1': houseNumber,
        if (streetAddress.isNotEmpty) 'addressLine2': streetAddress,
        'city': city,
        'state': state.isNotEmpty ? state : city,
        'postalCode': postalCode,
        if (landmark.isNotEmpty) 'landmark': landmark,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        'isDefault': isDefault,
      };

  /// Full JSON representation for local persistence.
  Map<String, dynamic> toJson() => {
        'id': id,
        'label': title,
        'recipientName': recipientName,
        'recipientPhone': phone,
        'addressLine1': houseNumber,
        'addressLine2': streetAddress,
        'landmark': landmark,
        'city': city,
        'postalCode': postalCode,
        'isDefault': isDefault,
        'state': state,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      };

  AddressModel copyWith({
    String? id,
    String? title,
    String? recipientName,
    String? phone,
    String? houseNumber,
    String? streetAddress,
    String? landmark,
    String? city,
    String? postalCode,
    bool? isDefault,
    String? state,
    double? latitude,
    double? longitude,
    bool? isSaved,
  }) {
    return AddressModel(
      id: id ?? this.id,
      title: title ?? this.title,
      recipientName: recipientName ?? this.recipientName,
      phone: phone ?? this.phone,
      houseNumber: houseNumber ?? this.houseNumber,
      streetAddress: streetAddress ?? this.streetAddress,
      landmark: landmark ?? this.landmark,
      city: city ?? this.city,
      postalCode: postalCode ?? this.postalCode,
      isDefault: isDefault ?? this.isDefault,
      state: state ?? this.state,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      isSaved: isSaved ?? this.isSaved,
    );
  }

  @override
  List<Object?> get props => [
        id,
        title,
        recipientName,
        phone,
        houseNumber,
        streetAddress,
        landmark,
        city,
        postalCode,
        isDefault,
        state,
        latitude,
        longitude,
        isSaved,
      ];
}
