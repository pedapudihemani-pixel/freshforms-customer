import 'package:equatable/equatable.dart';
import '../../core/network/api_config.dart';

class UserModel extends Equatable {
  final String id;
  final String name;
  final String phone;
  final String email;
  final String profilePic;

  // ── Fields populated from the backend ─────────────────────────────────────
  final String customerId;
  final String firstName;
  final String lastName;
  final String status;
  final List<String> roles;
  final List<String> permissions;

  // ── Business Account Fields ───────────────────────────────────────────────
  final String accountType; // 'CUSTOMER' | 'BUSINESS'
  final String businessAccountId;
  final String businessName;
  final String businessCategory;
  final String gstNumber;

  const UserModel({
    required this.id,
    required this.name,
    required this.phone,
    this.email = '',
    this.profilePic = '',
    this.customerId = '',
    this.firstName = '',
    this.lastName = '',
    this.status = '',
    this.roles = const [],
    this.permissions = const [],
    this.accountType = 'CUSTOMER',
    this.businessAccountId = '',
    this.businessName = '',
    this.businessCategory = '',
    this.gstNumber = '',
  });

  /// Parses the `user` object returned by `/auth/login`, `/auth/register`,
  /// `/auth/profile`, `/business/login`, `/business/register`, and `/users/{id}`.
  factory UserModel.fromJson(Map<String, dynamic> json) {
    String str(dynamic v) => v == null ? '' : v.toString();
    List<String> list(dynamic v) =>
        v is List ? v.map((e) => e.toString()).toList() : const <String>[];

    final first = str(json['firstName']);
    final last = str(json['lastName']);
    final fullName = [first, last].where((s) => s.trim().isNotEmpty).join(' ');

    final rawBiz = json['business'];
    final biz = rawBiz is Map ? Map<String, dynamic>.from(rawBiz) : const <String, dynamic>{};

    final rawType = str(json['accountType']);
    final bizId = str(json['businessAccountId'] ?? json['businessId'] ?? biz['id']);
    final resolvedType = rawType.isNotEmpty
        ? rawType
        : (bizId.isNotEmpty ? 'BUSINESS' : 'CUSTOMER');

    return UserModel(
      id: str(json['id']),
      name: fullName.isNotEmpty
          ? fullName
          : str(json['name'] ?? biz['businessName']),
      phone: str(json['phone'] ?? biz['phone']),
      email: str(json['email'] ?? biz['email']),
      profilePic: str(json['profileImage'] ??
          json['profilePic'] ??
          biz['profileImage'] ??
          json['avatar'] ??
          json['avatarUrl']),
      customerId: str(json['customerId'] ?? biz['customerId']),
      firstName: first,
      lastName: last,
      status: str(json['status'] ?? biz['approvalStatus']),
      roles: list(json['roles']),
      permissions: list(json['permissions']),
      accountType: resolvedType,
      businessAccountId: bizId,
      businessName: str(json['businessName'] ?? biz['businessName']),
      businessCategory: str(json['businessCategory'] ?? biz['businessCategory']),
      gstNumber: str(json['gstNumber'] ?? biz['gstNumber']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerId': customerId,
        'name': name,
        'firstName': firstName,
        'lastName': lastName,
        'phone': phone,
        'email': email,
        'profilePic': profilePic,
        'profileImage': profilePic,
        'status': status,
        'roles': roles,
        'permissions': permissions,
        'accountType': accountType,
        'businessAccountId': businessAccountId,
        'businessName': businessName,
        'businessCategory': businessCategory,
        'gstNumber': gstNumber,
      };

  /// Returns the full image URL with host/port if the backend returned a relative
  /// `/uploads/...` path.
  String get resolvedProfileImageUrl => ApiConfig.resolveImageUrl(profilePic);

  bool get isAdmin =>
      roles.any((r) => r == 'ADMIN' || r == 'SUPER_ADMIN');

  bool get isBusiness =>
      accountType.toUpperCase() == 'BUSINESS' ||
      roles.any((r) => r.toUpperCase() == 'BUSINESS') ||
      businessAccountId.isNotEmpty;

  UserModel copyWith({
    String? id,
    String? customerId,
    String? name,
    String? phone,
    String? email,
    String? profilePic,
    String? firstName,
    String? lastName,
    String? status,
    List<String>? roles,
    List<String>? permissions,
    String? accountType,
    String? businessAccountId,
    String? businessName,
    String? businessCategory,
    String? gstNumber,
  }) {
    return UserModel(
      id: id ?? this.id,
      customerId: customerId ?? this.customerId,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      profilePic: profilePic ?? this.profilePic,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      status: status ?? this.status,
      roles: roles ?? this.roles,
      permissions: permissions ?? this.permissions,
      accountType: accountType ?? this.accountType,
      businessAccountId: businessAccountId ?? this.businessAccountId,
      businessName: businessName ?? this.businessName,
      businessCategory: businessCategory ?? this.businessCategory,
      gstNumber: gstNumber ?? this.gstNumber,
    );
  }

  @override
  List<Object?> get props => [
        id,
        customerId,
        name,
        phone,
        email,
        profilePic,
        firstName,
        lastName,
        status,
        roles,
        permissions,
        accountType,
        businessAccountId,
        businessName,
        businessCategory,
        gstNumber,
      ];
}
