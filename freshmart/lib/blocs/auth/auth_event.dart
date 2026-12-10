import 'package:equatable/equatable.dart';

abstract class AuthEvent extends Equatable {
  const AuthEvent();
  @override
  List<Object?> get props => [];
}

class CheckAuthStatusEvent extends AuthEvent {}

class LoginWithCredentialsEvent extends AuthEvent {
  final String username;
  final String password;

  const LoginWithCredentialsEvent({
    required this.username,
    required this.password,
  });

  @override
  List<Object?> get props => [username, password];
}

class LogoutEvent extends AuthEvent {}

class UpdateProfileEvent extends AuthEvent {
  final String name;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String profilePic;

  const UpdateProfileEvent({
    this.name = '',
    this.firstName = '',
    this.lastName = '',
    required this.email,
    this.phone = '',
    this.profilePic = '',
  });

  @override
  List<Object?> get props => [name, firstName, lastName, email, phone, profilePic];
}

// ── API-backed auth events ──────────────────────────────────────────────────

/// POST /auth/register
class RegisterEvent extends AuthEvent {
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String password;

  const RegisterEvent({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    required this.password,
  });

  @override
  List<Object?> get props => [firstName, lastName, email, phone, password];
}

/// POST /auth/forgot-password or /business/forgot-password
class ForgotPasswordEvent extends AuthEvent {
  final String identifier;
  final bool isBusiness;

  const ForgotPasswordEvent(
    this.identifier, {
    this.isBusiness = false,
  });

  @override
  List<Object?> get props => [identifier, isBusiness];
}

/// POST /auth/reset-password or /business/reset-password
class ResetPasswordEvent extends AuthEvent {
  final String token;
  final String newPassword;
  final String? identifier;
  final bool isBusiness;

  const ResetPasswordEvent({
    required this.token,
    required this.newPassword,
    this.identifier,
    this.isBusiness = false,
  });

  @override
  List<Object?> get props => [token, newPassword, identifier, isBusiness];
}

/// PATCH /auth/change-password
class ChangePasswordEvent extends AuthEvent {
  final String currentPassword;
  final String newPassword;

  const ChangePasswordEvent({
    required this.currentPassword,
    required this.newPassword,
  });

  @override
  List<Object?> get props => [currentPassword, newPassword];
}

/// GET /auth/profile
class LoadProfileEvent extends AuthEvent {}

/// Fired internally when the refresh token is rejected.
class SessionExpiredEvent extends AuthEvent {}

// ── Business Account Auth Events ──────────────────────────────────────────

/// POST /business/login
class LoginBusinessEvent extends AuthEvent {
  final String identifier;
  final String password;

  const LoginBusinessEvent({
    required this.identifier,
    required this.password,
  });

  @override
  List<Object?> get props => [identifier, password];
}

/// POST /business/register
class RegisterBusinessEvent extends AuthEvent {
  final String businessName;
  final String contactPersonName;
  final String email;
  final String mobileNumber;
  final String password;
  final String businessCategory;
  final String? gstNumber;
  final String? panNumber;
  final String? businessAddress;
  final String? city;
  final String? state;
  final String? postalCode;

  const RegisterBusinessEvent({
    required this.businessName,
    required this.contactPersonName,
    required this.email,
    required this.mobileNumber,
    required this.password,
    required this.businessCategory,
    this.gstNumber,
    this.panNumber,
    this.businessAddress,
    this.city,
    this.state,
    this.postalCode,
  });

  @override
  List<Object?> get props => [
        businessName,
        contactPersonName,
        email,
        mobileNumber,
        password,
        businessCategory,
        gstNumber,
        panNumber,
        businessAddress,
        city,
        state,
        postalCode,
      ];
}
