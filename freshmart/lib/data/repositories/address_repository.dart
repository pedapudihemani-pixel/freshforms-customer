import '../../core/network/api_client.dart';
import '../../core/network/api_config.dart';
import '../models/address_model.dart';

/// Customer delivery addresses (all endpoints require auth).
class AddressRepository {
  AddressRepository({ApiClient? client}) : _client = client ?? ApiClient.instance;
  final ApiClient _client;

  List<AddressModel> _parseList(dynamic data) {
    final list = data is List
        ? data
        : (data is Map && data['items'] is List ? data['items'] as List : const []);
    return list
        .whereType<Map>()
        .map((m) => AddressModel.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  /// GET /addresses
  Future<List<AddressModel>> getAddresses() async {
    final res = await _client.get(CustomerEndpoints.addresses);
    return _parseList(res.data);
  }

  /// GET /addresses/{id}
  Future<AddressModel> getAddressById(String id) async {
    final res = await _client.get(CustomerEndpoints.address(id));
    return AddressModel.fromJson(res.dataMap);
  }

  /// POST /addresses
  Future<AddressModel> createAddress(AddressModel address) async {
    final res = await _client.post(CustomerEndpoints.addresses,
        data: address.toRequestJson());
    return AddressModel.fromJson(res.dataMap);
  }

  /// PATCH /addresses/{id}
  Future<AddressModel> updateAddress(AddressModel address) async {
    final res = await _client.patch(CustomerEndpoints.address(address.id),
        data: address.toRequestJson());
    return AddressModel.fromJson(res.dataMap);
  }

  /// DELETE /addresses/{id}
  Future<void> deleteAddress(String id) =>
      _client.delete(CustomerEndpoints.address(id));

  /// PATCH /addresses/{id}/default
  Future<void> setDefault(String id) =>
      _client.patch(CustomerEndpoints.addressDefault(id));
}

