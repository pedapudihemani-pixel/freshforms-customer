import 'package:equatable/equatable.dart';

/// Access / refresh token pair returned by the auth endpoints.
class AuthTokensModel extends Equatable {
  final String accessToken;
  final String refreshToken;
  final String tokenType;

  /// Absolute time at which the access token expires (null if unknown).
  final DateTime? expiresAt;

  const AuthTokensModel({
    required this.accessToken,
    required this.refreshToken,
    this.tokenType = 'Bearer',
    this.expiresAt,
  });

  /// Parses `{ accessToken, refreshToken, expiresIn, tokenType }`.
  /// `expiresIn` is in seconds.
  factory AuthTokensModel.fromJson(Map<String, dynamic> json) {
    final expiresIn = json['expiresIn'];
    final seconds = expiresIn is num
        ? expiresIn.toInt()
        : int.tryParse(expiresIn?.toString() ?? '');
    return AuthTokensModel(
      accessToken: (json['accessToken'] ?? '').toString(),
      refreshToken: (json['refreshToken'] ?? '').toString(),
      tokenType: (json['tokenType'] ?? 'Bearer').toString(),
      expiresAt:
          seconds != null ? DateTime.now().add(Duration(seconds: seconds)) : null,
    );
  }

  bool get isValid => accessToken.isNotEmpty;

  /// True when the access token is expired or about to expire.
  bool get isAccessTokenExpired {
    if (expiresAt == null) return false;
    return DateTime.now()
        .isAfter(expiresAt!.subtract(const Duration(seconds: 30)));
  }

  AuthTokensModel copyWith({
    String? accessToken,
    String? refreshToken,
    String? tokenType,
    DateTime? expiresAt,
  }) {
    return AuthTokensModel(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      tokenType: tokenType ?? this.tokenType,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }

  @override
  List<Object?> get props => [accessToken, refreshToken, tokenType, expiresAt];
}

