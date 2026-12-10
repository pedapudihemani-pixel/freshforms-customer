import '../../core/network/api_client.dart';
import '../../core/network/api_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/token_storage.dart';
import '../../core/services/firebase_notification_service.dart';
import '../models/auth_tokens_model.dart';
import '../models/user_model.dart';

/// Result of a successful login / registration.
class AuthSession {
  final UserModel? user;
  final AuthTokensModel? tokens;
  final String message;

  const AuthSession({this.user, this.tokens, this.message = ''});

  bool get isLoggedIn => user != null && tokens != null && tokens!.isValid;
}

/// All auth-related API calls + session persistence.
class AuthRepository {
  AuthRepository({ApiClient? client, TokenStorage? storage})
      : _client = client ?? ApiClient.instance,
        _storage = storage ?? TokenStorage.instance;

  final ApiClient _client;
  final TokenStorage _storage;

  // ── Session ───────────────────────────────────────────────────────────────

  Future<bool> hasSession() async {
    final tokens = await _storage.readTokens();
    return tokens != null && tokens.isValid;
  }

  Future<UserModel?> cachedUser() async {
    final json = await _storage.readUserJson();
    return json == null ? null : UserModel.fromJson(json);
  }

  Future<void> clearSession() => _storage.clear();

  Future<void> _persist(UserModel? user, AuthTokensModel? tokens) async {
    if (tokens != null && tokens.isValid) await _storage.saveTokens(tokens);
    if (user != null) await _storage.saveUserJson(user.toJson());
  }

  AuthSession _parseSession(ApiResponse res) {
    final data = res.dataMap;
    final userJson = data['user'];
    final tokenJson = data['tokens'];
    return AuthSession(
      user: userJson is Map
          ? UserModel.fromJson(Map<String, dynamic>.from(userJson))
          : null,
      tokens: tokenJson is Map
          ? AuthTokensModel.fromJson(Map<String, dynamic>.from(tokenJson))
          : null,
      message: res.message,
    );
  }

  // ── Endpoints ─────────────────────────────────────────────────────────────

  /// POST /auth/login
  Future<AuthSession> login({
    required String identifier,
    required String password,
  }) async {
    final res = await _client.post(
      AuthEndpoints.login,
      auth: false,
      data: {
        'identifier': identifier.trim(),
        'password': password,
        'accountType': ApiConfig.accountType,
      },
    );
    final session = _parseSession(res);
    if (!session.isLoggedIn) {
      throw const ApiException('Unexpected response from server. Please try again.');
    }
    await _persist(session.user, session.tokens);
    // Register FCM device token via POST /api/v1/notifications/device-token
    FirebaseNotificationService.instance.syncDeviceTokenWithBackend();
    return session;
  }

  /// POST /auth/register
  ///
  /// If the backend returns tokens the user is logged in immediately,
  /// otherwise the caller should send the user to the login screen.
  Future<AuthSession> register({
    required String firstName,
    required String lastName,
    required String email,
    required String phone,
    required String password,
  }) async {
    final res = await _client.post(
      AuthEndpoints.register,
      auth: false,
      data: {
        'firstName': firstName.trim(),
        'lastName': lastName.trim(),
        'email': email.trim(),
        'phone': normalizePhone(phone),
        'password': password,
        'accountType': ApiConfig.accountType,
      },
    );
    final session = _parseSession(res);
    if (session.isLoggedIn) {
      await _persist(session.user, session.tokens);
      FirebaseNotificationService.instance.syncDeviceTokenWithBackend();
    }
    return session;
  }

  /// POST /auth/logout – removes FCM device token via
  /// `DELETE /api/v1/notifications/device-token`, then clears local session.
  Future<void> logout() async {
    final tokens = await _storage.readTokens();
    if (tokens != null && tokens.accessToken.isNotEmpty) {
      await FirebaseNotificationService.instance.removeDeviceTokenFromBackend(
        accessToken: tokens.accessToken,
      );
    }
    await _storage.clear();
    if (tokens == null) return;
    try {
      await _client.post(
        AuthEndpoints.logout,
        auth: false, // tokens already cleared – send them explicitly
        headers: {'Authorization': 'Bearer ${tokens.accessToken}'},
        data: {'refreshToken': tokens.refreshToken},
      );
    } catch (_) {
      // Ignore – the user is logged out locally either way.
    }
  }

  /// POST /auth/forgot-password
  Future<({String message, String? resetToken})> forgotPassword({
    required String identifier,
  }) async {
    final res = await _client.post(
      AuthEndpoints.forgotPassword,
      auth: false,
      data: {'identifier': identifier.trim()},
    );
    final data = res.dataMap;
    final token = (data['resetToken'] ?? data['token'])?.toString();
    final msg = res.message.isNotEmpty
        ? res.message
        : 'Password reset instructions have been sent.';
    return (
      message: msg,
      resetToken: (token != null && token.isNotEmpty) ? token : null,
    );
  }

  /// POST /auth/reset-password
  Future<String> resetPassword({
    required String token,
    required String newPassword,
    String? identifier,
  }) async {
    final res = await _client.post(
      AuthEndpoints.resetPassword,
      auth: false,
      data: {
        'token': token.trim(),
        'newPassword': newPassword,
      },
    );
    return res.message.isNotEmpty
        ? res.message
        : 'Your password has been reset. Please sign in.';
  }

  /// PATCH /auth/change-password
  Future<String> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final res = await _client.patch(
      AuthEndpoints.changePassword,
      data: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
    return res.message.isNotEmpty
        ? res.message
        : 'Password changed successfully.';
  }

  /// GET /auth/profile
  Future<UserModel> getProfile() async {
    final prev = await cachedUser();
    final res = await _client.get(AuthEndpoints.profile);
    final data = res.dataMap;
    final userJson = data['user'] is Map
        ? Map<String, dynamic>.from(data['user'] as Map)
        : data;
    if (userJson.isEmpty) {
      throw const ApiException('Unable to load your profile.');
    }
    var user = UserModel.fromJson(userJson);
    if (user.customerId.isEmpty &&
        prev != null &&
        prev.customerId.isNotEmpty) {
      user = user.copyWith(customerId: prev.customerId);
    }
    await _storage.saveUserJson(user.toJson());
    return user;
  }

  /// GET /customers/{id}
  Future<UserModel> getCustomer(String customerId) async {
    final res = await _client.get(CustomerEndpoints.customer(customerId));
    final data = res.dataMap;
    final custJson = data['customer'] is Map
        ? Map<String, dynamic>.from(data['customer'] as Map)
        : data;
    return UserModel.fromJson(custJson);
  }

  /// PATCH /api/v1/auth/profile (with fallback to PUT /api/v1/auth/profile and PATCH /customers/{id})
  Future<UserModel> updateProfile({
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String? profileImage,
  }) async {
    String resolvedFirst = (firstName ?? '').trim();
    String resolvedLast = (lastName ?? '').trim();

    final payload = <String, dynamic>{
      if (resolvedFirst.isNotEmpty) 'firstName': resolvedFirst,
      if (resolvedLast.isNotEmpty) 'lastName': resolvedLast,
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      if (phone != null && phone.trim().isNotEmpty)
        'phone': normalizePhone(phone.trim()),
      if (profileImage != null && profileImage.trim().isNotEmpty)
        'profileImage': profileImage.trim(),
    };

    ApiResponse res;
    try {
      res = await _client.patch(AuthEndpoints.profile, data: payload);
    } catch (_) {
      try {
        res = await _client.put(AuthEndpoints.profile, data: payload);
      } catch (_) {
        final prev = await cachedUser();
        final targetId = prev?.customerId.isNotEmpty == true
            ? prev!.customerId
            : (prev?.id ?? '');
        res = await _client.patch(
          CustomerEndpoints.customer(targetId),
          data: payload,
        );
      }
    }

    final data = res.dataMap;
    final userJson = data['user'] is Map
        ? Map<String, dynamic>.from(data['user'] as Map)
        : (data['customer'] is Map
            ? Map<String, dynamic>.from(data['customer'] as Map)
            : data);
    final updated = UserModel.fromJson(userJson);
    await _storage.saveUserJson(updated.toJson());
    return updated;
  }

  /// POST /api/v1/auth/profile/image (or POST /api/v1/auth/upload-profile-image)
  Future<String> uploadProfileImage({
    required String base64Data,
    String fileName = 'avatar.jpg',
  }) async {
    ApiResponse res;
    try {
      res = await _client.post(
        AuthEndpoints.profileImage,
        data: {
          'base64Data': base64Data,
          'fileName': fileName,
        },
      );
    } catch (_) {
      res = await _client.post(
        '/auth/upload-profile-image',
        data: {
          'base64Data': base64Data,
          'fileName': fileName,
        },
      );
    }
    final data = res.dataMap;
    final imgUrl = (data['fullUrl'] ?? data['profileImage'] ?? '').toString();
    if (data['user'] is Map) {
      final updated =
          UserModel.fromJson(Map<String, dynamic>.from(data['user'] as Map));
      await _storage.saveUserJson(updated.toJson());
    }
    return imgUrl;
  }

  /// Backward-compatible wrapper around [updateProfile]
  Future<UserModel> updateUser({
    required String id,
    String? customerId,
    String? name,
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String status = 'ACTIVE',
    List<String> roleIdsOrNames = const ['CUSTOMER'],
  }) async {
    return updateProfile(
      firstName: firstName,
      lastName: lastName,
      email: email,
      phone: phone,
    );
  }

  /// Persists the current [user] locally in [TokenStorage].
  Future<void> saveLocalUser(UserModel user) =>
      _storage.saveUserJson(user.toJson());

  /// Adds the +91 country code to bare 10-digit Indian numbers.
  static String normalizePhone(String phone) {
    final p = phone.replaceAll(RegExp(r'[\s\-()]'), '');
    if (RegExp(r'^\d{10}$').hasMatch(p)) return '+91$p';
    if (RegExp(r'^91\d{10}$').hasMatch(p)) return '+$p';
    return p;
  }
}

