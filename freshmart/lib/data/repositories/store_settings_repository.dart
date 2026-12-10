import '../../core/constants/app_constants.dart';
import '../../core/network/api_client.dart';

/// Global store configuration from GET /store-settings.
class StoreSettingsModel {
  final String storeName;
  final String supportEmail;
  final String supportPhone;
  final String address;
  final double? latitude;
  final double? longitude;
  final String currency;
  final String currencySymbol;
  final double taxRatePercent;
  final double minOrderAmount;
  final double defaultDeliveryCharge;
  final double freeDeliveryThreshold;
  final bool isOpen;
  final String businessHoursStart;
  final String businessHoursEnd;

  const StoreSettingsModel({
    this.storeName = '',
    this.supportEmail = '',
    this.supportPhone = '',
    this.address = '',
    this.latitude,
    this.longitude,
    this.currency = 'INR',
    this.currencySymbol = AppConstants.currencySymbol,
    this.taxRatePercent = 0,
    this.minOrderAmount = 0,
    this.defaultDeliveryCharge = 0,
    this.freeDeliveryThreshold = 0,
    this.isOpen = true,
    this.businessHoursStart = '',
    this.businessHoursEnd = '',
  });

  factory StoreSettingsModel.fromJson(Map<String, dynamic> json) {
    const d = StoreSettingsModel();
    double n(dynamic v, double f) =>
        v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? f;
    double? nOpt(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
    String s(dynamic v, String f) =>
        v == null || v.toString().isEmpty ? f : v.toString();
    return StoreSettingsModel(
      storeName: s(json['storeName'] ?? json['name'], d.storeName),
      supportEmail: s(json['supportEmail'] ?? json['email'], d.supportEmail),
      supportPhone: s(json['supportPhone'] ?? json['phone'], d.supportPhone),
      address: s(json['address'] ?? json['storeAddress'], d.address),
      latitude: nOpt(
        json['latitude'] ?? json['lat'] ?? json['storeLatitude'],
      ),
      longitude: nOpt(
        json['longitude'] ?? json['lng'] ?? json['storeLongitude'],
      ),
      currency: s(json['currency'], d.currency),
      currencySymbol: s(json['currencySymbol'], d.currencySymbol),
      taxRatePercent: n(json['taxRatePercent'], d.taxRatePercent),
      minOrderAmount: n(json['minOrderAmount'], d.minOrderAmount),
      defaultDeliveryCharge:
          n(json['defaultDeliveryCharge'], d.defaultDeliveryCharge),
      freeDeliveryThreshold:
          n(json['freeDeliveryThreshold'], d.freeDeliveryThreshold),
      isOpen: json['isOpen'] != false,
      businessHoursStart: s(json['businessHoursStart'], d.businessHoursStart),
      businessHoursEnd: s(json['businessHoursEnd'], d.businessHoursEnd),
    );
  }
}

/// Loads and caches store settings from `GET /store-settings`.
class StoreSettingsRepository {
  StoreSettingsRepository._();
  static final StoreSettingsRepository instance = StoreSettingsRepository._();

  StoreSettingsModel _current = const StoreSettingsModel();
  StoreSettingsModel get current => _current;

  Future<StoreSettingsModel> load() async {
    try {
      final res =
          await ApiClient.instance.get('/store-settings', auth: false);
      _current = StoreSettingsModel.fromJson(res.dataMap);
    } catch (_) {}
    return _current;
  }
}
