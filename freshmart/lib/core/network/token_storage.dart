import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../data/models/auth_tokens_model.dart';

/// Secure persistence for auth tokens and the cached logged-in user.
///
/// Uses Keychain (iOS/macOS), Keystore-backed encryption (Android),
/// DPAPI (Windows), libsecret (Linux) and WebCrypto-encrypted storage (Web).
class TokenStorage {
  TokenStorage._();
  static final TokenStorage instance = TokenStorage._();

  static const _kAccessToken = 'auth_access_token';
  static const _kRefreshToken = 'auth_refresh_token';
  static const _kTokenType = 'auth_token_type';
  static const _kExpiresAt = 'auth_expires_at';
  static const _kUser = 'auth_user';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  // In-memory cache so every request does not hit secure storage.
  AuthTokensModel? _cached;
  bool _loaded = false;

  Future<AuthTokensModel?> readTokens() async {
    if (_loaded) return _cached;
    try {
      final access = await _storage.read(key: _kAccessToken);
      final refresh = await _storage.read(key: _kRefreshToken);
      final type = await _storage.read(key: _kTokenType);
      final expires = await _storage.read(key: _kExpiresAt);
      if (access != null && access.isNotEmpty) {
        _cached = AuthTokensModel(
          accessToken: access,
          refreshToken: refresh ?? '',
          tokenType: type ?? 'Bearer',
          expiresAt: expires != null ? DateTime.tryParse(expires) : null,
        );
      }
    } catch (_) {
      // Corrupted / unreadable storage – treat as logged out.
      _cached = null;
    }
    _loaded = true;
    return _cached;
  }

  Future<void> saveTokens(AuthTokensModel tokens) async {
    _cached = tokens;
    _loaded = true;
    await _storage.write(key: _kAccessToken, value: tokens.accessToken);
    await _storage.write(key: _kRefreshToken, value: tokens.refreshToken);
    await _storage.write(key: _kTokenType, value: tokens.tokenType);
    if (tokens.expiresAt != null) {
      await _storage.write(
          key: _kExpiresAt, value: tokens.expiresAt!.toIso8601String());
    } else {
      await _storage.delete(key: _kExpiresAt);
    }
  }

  Future<Map<String, dynamic>?> readUserJson() async {
    try {
      final raw = await _storage.read(key: _kUser);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveUserJson(Map<String, dynamic> json) async {
    await _storage.write(key: _kUser, value: jsonEncode(json));
  }

  String _ordersKeyFor(String userKey) =>
      'customer_orders_${userKey.trim().isEmpty ? 'default' : userKey.trim()}';

  Future<List<Map<String, dynamic>>> readUserOrdersJson(String userKey) async {
    try {
      final raw = await _storage.read(key: _ordersKeyFor(userKey));
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<void> saveUserOrdersJson(
    String userKey,
    List<Map<String, dynamic>> orders,
  ) async {
    try {
      await _storage.write(
        key: _ordersKeyFor(userKey),
        value: jsonEncode(orders),
      );
    } catch (_) {}
  }

  Future<void> clear() async {
    _cached = null;
    _loaded = true;
    for (final k in [_kAccessToken, _kRefreshToken, _kTokenType, _kExpiresAt, _kUser]) {
      try {
        await _storage.delete(key: k);
      } catch (_) {}
    }
  }
}

