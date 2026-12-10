import 'package:equatable/equatable.dart';
import '../../data/models/user_model.dart';

abstract class AuthState extends Equatable {
  const AuthState();
  @override
  List<Object?> get props => [];
}

class AuthInitial extends AuthState {}

class AuthLoading extends AuthState {}

class AuthenticatedState extends AuthState {
  final UserModel user;
  const AuthenticatedState(this.user);
  @override
  List<Object?> get props => [user];
}

class UnauthenticatedState extends AuthState {}

class AuthErrorState extends AuthState {
  final String message;
  const AuthErrorState(this.message);
  @override
  List<Object?> get props => [message];
}

// ── API-backed auth states ──────────────────────────────────────────────────

/// Registration succeeded but the backend did not log the user in.
class RegistrationSuccessState extends UnauthenticatedState {
  final String message;
  RegistrationSuccessState(this.message);
  @override
  List<Object?> get props => [message];
}

/// Forgot-password request accepted.
class PasswordResetRequestedState extends UnauthenticatedState {
  final String message;
  final String? resetToken;
  PasswordResetRequestedState(this.message, {this.resetToken});
  @override
  List<Object?> get props => [message, resetToken];
}

/// Password reset completed – user should sign in again.
class PasswordResetSuccessState extends UnauthenticatedState {
  final String message;
  PasswordResetSuccessState(this.message);
  @override
  List<Object?> get props => [message];
}

/// Refresh token rejected – the user has been signed out.
class SessionExpiredState extends UnauthenticatedState {
  final String message;
  SessionExpiredState(
      [this.message = 'Your session has expired. Please sign in again.']);
  @override
  List<Object?> get props => [message];
}

enum PasswordChangeStatus { loading, success, failure }

/// Change-password progress. Extends [AuthenticatedState] so the user stays
/// signed in (and all existing `is AuthenticatedState` checks keep working).
class PasswordChangeState extends AuthenticatedState {
  final PasswordChangeStatus status;
  final String message;

  const PasswordChangeState(
    super.user, {
    required this.status,
    this.message = '',
  });

  bool get isLoading => status == PasswordChangeStatus.loading;

  @override
  List<Object?> get props => [user, status, message];
}
