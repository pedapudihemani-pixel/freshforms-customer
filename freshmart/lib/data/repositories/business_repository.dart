import '../../core/network/api_client.dart';
import '../../core/network/api_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/token_storage.dart';
import '../../core/services/firebase_notification_service.dart';
import '../models/auth_tokens_model.dart';
import '../models/product_model.dart';
import '../models/user_model.dart';
import 'auth_repository.dart';

class BusinessRepository {
  BusinessRepository({ApiClient? client, TokenStorage? storage})
      : _client = client ?? ApiClient.instance,
        _storage = storage ?? TokenStorage.instance;

  final ApiClient _client;
  final TokenStorage _storage;

  /// GET /api/v1/business/list
  Future<List<Map<String, dynamic>>> getRegisteredBusinessList({
    String? search,
    String? category,
  }) async {
    try {
      final res = await _client.get(
        BusinessEndpoints.businessList,
        auth: false,
        query: {
          if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
          if (category != null && category.trim().isNotEmpty)
            'businessCategory': category.trim(),
          'limit': 50,
        },
      );
      final raw = res.data is List
          ? (res.data as List)
          : (res.dataMap['data'] is List ? (res.dataMap['data'] as List) : const []);
      return raw.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    } catch (_) {
      return const [];
    }
  }

  /// GET /api/v1/business/categories
  Future<List<String>> getBusinessCategories() async {
    try {
      final res = await _client.get(
        BusinessEndpoints.businessCategories,
        auth: false,
      );
      final list = res.data is List
          ? (res.data as List)
          : (res.dataMap['data'] is List ? (res.dataMap['data'] as List) : const []);
      final categories = <String>[];
      for (final item in list) {
        if (item is Map && item['name'] != null) {
          categories.add(item['name'].toString());
        } else if (item != null) {
          categories.add(item.toString());
        }
      }
      return categories;
    } catch (_) {
      return const [];
    }
  }

  /// GET /api/v1/business/list/:id
  Future<Map<String, dynamic>?> getBusinessDetail(dynamic id) async {
    try {
      final res = await _client.get(
        BusinessEndpoints.businessListDetail(id),
        auth: false,
      );
      return res.dataMap;
    } catch (_) {
      return null;
    }
  }

  /// POST /api/v1/business/login
  Future<AuthSession> loginBusiness({
    required String identifier,
    required String password,
  }) async {
    final res = await _client.post(
      BusinessEndpoints.login,
      auth: false,
      data: {
        'identifier': identifier.trim(),
        'password': password,
      },
    );
    final data = res.dataMap;
    final userJson = data['user'] is Map ? Map<String, dynamic>.from(data['user'] as Map) : null;
    final bizJson = data['business'] is Map ? Map<String, dynamic>.from(data['business'] as Map) : null;
    if (userJson != null && bizJson != null) {
      userJson['business'] = bizJson;
      userJson['accountType'] = 'BUSINESS';
    }
    final tokenJson = data['tokens'];

    final user = userJson != null ? UserModel.fromJson(userJson) : null;
    final tokens = tokenJson is Map
        ? AuthTokensModel.fromJson(Map<String, dynamic>.from(tokenJson))
        : null;

    final session = AuthSession(
      user: user,
      tokens: tokens,
      message: res.message,
    );

    if (!session.isLoggedIn) {
      throw const ApiException('Invalid business credentials or account inactive.');
    }

    if (tokens != null && tokens.isValid) await _storage.saveTokens(tokens);
    if (user != null) await _storage.saveUserJson(user.toJson());

    // Sync FCM push notification token with backend
    FirebaseNotificationService.instance.syncDeviceTokenWithBackend();
    return session;
  }

  /// POST /api/v1/business/register
  Future<AuthSession> registerBusiness({
    required String businessName,
    required String contactPersonName,
    required String email,
    required String mobileNumber,
    required String password,
    required String businessCategory,
    String? gstNumber,
    String? panNumber,
    String? businessAddress,
    String? city,
    String? state,
    String? postalCode,
  }) async {
    final res = await _client.post(
      BusinessEndpoints.register,
      auth: false,
      data: {
        'businessName': businessName.trim(),
        'contactPersonName': contactPersonName.trim(),
        'email': email.trim(),
        'mobileNumber': mobileNumber.trim(),
        'phone': mobileNumber.trim(),
        'password': password,
        'businessCategory': businessCategory.trim(),
        if (gstNumber != null && gstNumber.trim().isNotEmpty)
          'gstNumber': gstNumber.trim(),
        if (panNumber != null && panNumber.trim().isNotEmpty)
          'panNumber': panNumber.trim(),
        if (businessAddress != null && businessAddress.trim().isNotEmpty)
          'businessAddress': businessAddress.trim(),
        if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
        if (state != null && state.trim().isNotEmpty) 'state': state.trim(),
        if (postalCode != null && postalCode.trim().isNotEmpty)
          'postalCode': postalCode.trim(),
      },
    );

    final data = res.dataMap;
    final userJson = data['user'] is Map ? Map<String, dynamic>.from(data['user'] as Map) : null;
    final bizJson = data['business'] is Map ? Map<String, dynamic>.from(data['business'] as Map) : null;
    if (userJson != null && bizJson != null) {
      userJson['business'] = bizJson;
      userJson['accountType'] = 'BUSINESS';
    }
    final tokenJson = data['tokens'];

    final user = userJson != null ? UserModel.fromJson(userJson) : null;
    final tokens = tokenJson is Map
        ? AuthTokensModel.fromJson(Map<String, dynamic>.from(tokenJson))
        : null;

    final session = AuthSession(
      user: user,
      tokens: tokens,
      message: res.message,
    );

    if (tokens != null && tokens.isValid) await _storage.saveTokens(tokens);
    if (user != null) await _storage.saveUserJson(user.toJson());

    FirebaseNotificationService.instance.syncDeviceTokenWithBackend();
    return session;
  }

  /// GET /api/v1/business/products (B2B Bulk Products)
  Future<List<ProductModel>> getBulkProducts() async {
    try {
      final res = await _client.get(BusinessEndpoints.bulkProducts);
      final raw = res.data is List
          ? (res.data as List)
          : (res.dataMap['data'] is List ? (res.dataMap['data'] as List) : const []);
      return raw
          .whereType<Map>()
          .map((m) => ProductModel.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// GET /api/v1/business/dashboard
  Future<Map<String, dynamic>> getBusinessDashboard() async {
    try {
      final res = await _client.get(BusinessEndpoints.dashboard);
      return res.dataMap;
    } catch (_) {
      return const {};
    }
  }

  /// POST /api/v1/business/forgot-password
  Future<({String message, String? resetToken})> forgotPassword({
    required String identifier,
  }) async {
    final res = await _client.post(
      BusinessEndpoints.forgotPassword,
      auth: false,
      data: {'identifier': identifier.trim()},
    );
    final data = res.dataMap;
    final token = (data['resetToken'] ?? data['token'])?.toString();
    final msg = res.message.isNotEmpty
        ? res.message
        : 'Password reset instructions have been sent to your business contact.';
    return (
      message: msg,
      resetToken: (token != null && token.isNotEmpty) ? token : null,
    );
  }

  /// POST /api/v1/business/reset-password
  Future<String> resetPassword({
    required String token,
    required String newPassword,
    String? identifier,
  }) async {
    final res = await _client.post(
      BusinessEndpoints.resetPassword,
      auth: false,
      data: {
        'token': token.trim(),
        'newPassword': newPassword,
        if (identifier != null && identifier.trim().isNotEmpty)
          'identifier': identifier.trim(),
      },
    );
    return res.message.isNotEmpty
        ? res.message
        : 'Your business password has been reset. Please sign in.';
  }

  /// PATCH /api/v1/business/change-password
  Future<String> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final res = await _client.patch(
      BusinessEndpoints.changePassword,
      data: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
    return res.message.isNotEmpty
        ? res.message
        : 'Business password changed successfully.';
  }
}
