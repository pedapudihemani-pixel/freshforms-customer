import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/business_repository.dart';
import 'auth_event.dart';
import 'auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  UserModel? _currentUser;
  final AuthRepository _repository;
  final BusinessRepository _businessRepository;

  AuthBloc({
    AuthRepository? repository,
    BusinessRepository? businessRepository,
  })  : _repository = repository ?? AuthRepository(),
        _businessRepository = businessRepository ?? BusinessRepository(),
        super(AuthInitial()) {
    on<CheckAuthStatusEvent>(_onCheckAuthStatus);
    on<LoginWithCredentialsEvent>(_onLoginWithCredentials);
    on<LogoutEvent>(_onLogout);
    on<UpdateProfileEvent>(_onUpdateProfile);
    on<RegisterEvent>(_onRegister);
    on<LoginBusinessEvent>(_onLoginBusiness);
    on<RegisterBusinessEvent>(_onRegisterBusiness);
    on<ForgotPasswordEvent>(_onForgotPassword);
    on<ResetPasswordEvent>(_onResetPassword);
    on<ChangePasswordEvent>(_onChangePassword);
    on<LoadProfileEvent>(_onLoadProfile);
    on<SessionExpiredEvent>(_onSessionExpired);

    // Refresh token rejected anywhere in the app → sign the user out.
    ApiClient.instance.onSessionExpired = () {
      if (!isClosed) add(SessionExpiredEvent());
    };
  }

  String _errorMessage(Object e) => e is ApiException
      ? e.message
      : 'Something went wrong. Please try again.';

  /// Restores a stored session on app start and refreshes it from
  /// GET /auth/profile.
  Future<void> _onCheckAuthStatus(
      CheckAuthStatusEvent event, Emitter<AuthState> emit) async {
    if (_currentUser != null) {
      emit(AuthenticatedState(_currentUser!));
      return;
    }

    if (!await _repository.hasSession()) {
      emit(UnauthenticatedState());
      return;
    }

    // Show the cached user immediately (works offline), then refresh.
    final cached = await _repository.cachedUser();
    if (cached != null) {
      _currentUser = cached;
      emit(AuthenticatedState(cached));
    } else {
      emit(AuthLoading());
    }

    try {
      _currentUser = await _repository.getProfile();
      emit(AuthenticatedState(_currentUser!));
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        _currentUser = null;
        await _repository.clearSession();
        emit(UnauthenticatedState());
      } else if (_currentUser == null) {
        // No cached user and the server is unreachable.
        emit(UnauthenticatedState());
      }
      // Otherwise keep the cached user (e.g. offline).
    }
  }

  /// POST /auth/login
  Future<void> _onLoginWithCredentials(
      LoginWithCredentialsEvent event, Emitter<AuthState> emit) async {
    emit(AuthLoading());
    try {
      final session = await _repository.login(
        identifier: event.username,
        password: event.password,
      );
      _currentUser = session.user;
      emit(AuthenticatedState(_currentUser!));
    } catch (e) {
      emit(AuthErrorState(_errorMessage(e)));
    }
  }

  /// POST /auth/register
  Future<void> _onRegister(RegisterEvent event, Emitter<AuthState> emit) async {
    emit(AuthLoading());
    try {
      final session = await _repository.register(
        firstName: event.firstName,
        lastName: event.lastName,
        email: event.email,
        phone: event.phone,
        password: event.password,
      );
      if (session.isLoggedIn) {
        _currentUser = session.user;
        emit(AuthenticatedState(_currentUser!));
      } else {
        emit(RegistrationSuccessState(session.message.isNotEmpty
            ? session.message
            : 'Account created successfully. Please sign in.'));
      }
    } catch (e) {
      emit(AuthErrorState(_errorMessage(e)));
    }
  }

  /// POST /business/login
  Future<void> _onLoginBusiness(
      LoginBusinessEvent event, Emitter<AuthState> emit) async {
    emit(AuthLoading());
    try {
      final session = await _businessRepository.loginBusiness(
        identifier: event.identifier,
        password: event.password,
      );
      _currentUser = session.user;
      emit(AuthenticatedState(_currentUser!));
    } catch (e) {
      emit(AuthErrorState(_errorMessage(e)));
    }
  }

  /// POST /business/register
  Future<void> _onRegisterBusiness(
      RegisterBusinessEvent event, Emitter<AuthState> emit) async {
    emit(AuthLoading());
    try {
      final session = await _businessRepository.registerBusiness(
        businessName: event.businessName,
        contactPersonName: event.contactPersonName,
        email: event.email,
        mobileNumber: event.mobileNumber,
        password: event.password,
        businessCategory: event.businessCategory,
        gstNumber: event.gstNumber,
        panNumber: event.panNumber,
        businessAddress: event.businessAddress,
        city: event.city,
        state: event.state,
        postalCode: event.postalCode,
      );
      if (session.isLoggedIn) {
        _currentUser = session.user;
        emit(AuthenticatedState(_currentUser!));
      } else {
        emit(RegistrationSuccessState(session.message.isNotEmpty
            ? session.message
            : 'Business Account registered successfully. Please sign in.'));
      }
    } catch (e) {
      emit(AuthErrorState(_errorMessage(e)));
    }
  }

  /// POST /auth/logout
  Future<void> _onLogout(LogoutEvent event, Emitter<AuthState> emit) async {
    _currentUser = null;
    emit(UnauthenticatedState());
    await _repository.logout();
  }

  /// POST /auth/forgot-password or /business/forgot-password
  Future<void> _onForgotPassword(
      ForgotPasswordEvent event, Emitter<AuthState> emit) async {
    emit(AuthLoading());
    try {
      final res = event.isBusiness
          ? await _businessRepository.forgotPassword(
              identifier: event.identifier,
            )
          : await _repository.forgotPassword(
              identifier: event.identifier,
            );
      emit(PasswordResetRequestedState(res.message,
          resetToken: res.resetToken));
    } catch (e) {
      emit(AuthErrorState(_errorMessage(e)));
    }
  }

  /// POST /auth/reset-password or /business/reset-password
  Future<void> _onResetPassword(
      ResetPasswordEvent event, Emitter<AuthState> emit) async {
    emit(AuthLoading());
    try {
      final msg = event.isBusiness
          ? await _businessRepository.resetPassword(
              token: event.token,
              newPassword: event.newPassword,
              identifier: event.identifier,
            )
          : await _repository.resetPassword(
              token: event.token,
              newPassword: event.newPassword,
              identifier: event.identifier,
            );
      emit(PasswordResetSuccessState(msg));
    } catch (e) {
      emit(AuthErrorState(_errorMessage(e)));
    }
  }

  /// PATCH /auth/change-password
  Future<void> _onChangePassword(
      ChangePasswordEvent event, Emitter<AuthState> emit) async {
    final user = _currentUser;
    if (user == null) {
      emit(const AuthErrorState('Please sign in to change your password.'));
      return;
    }
    emit(PasswordChangeState(user, status: PasswordChangeStatus.loading));
    try {
      final msg = await _repository.changePassword(
        currentPassword: event.currentPassword,
        newPassword: event.newPassword,
      );
      emit(PasswordChangeState(user,
          status: PasswordChangeStatus.success, message: msg));
    } catch (e) {
      // Session may have expired during the call.
      if (_currentUser == null) return;
      emit(PasswordChangeState(user,
          status: PasswordChangeStatus.failure, message: _errorMessage(e)));
    }
  }

  /// GET /auth/profile
  Future<void> _onLoadProfile(
      LoadProfileEvent event, Emitter<AuthState> emit) async {
    if (_currentUser == null && !await _repository.hasSession()) return;
    try {
      _currentUser = await _repository.getProfile();
      emit(AuthenticatedState(_currentUser!));
    } on ApiException catch (e) {
      // Keep the current user on transient errors; expiry is handled by
      // SessionExpiredEvent.
      if (_currentUser == null && e.isUnauthorized) {
        emit(UnauthenticatedState());
      }
    }
  }

  void _onSessionExpired(SessionExpiredEvent event, Emitter<AuthState> emit) {
    if (_currentUser == null) return;
    _currentUser = null;
    emit(SessionExpiredState());
  }

  /// PATCH /users/{id} (with fallback to PATCH /customers/{id})
  Future<void> _onUpdateProfile(
      UpdateProfileEvent event, Emitter<AuthState> emit) async {
    final prev = _currentUser;
    if (prev == null) return;

    String firstName = event.firstName.trim();
    String lastName = event.lastName.trim();
    if (firstName.isEmpty && event.name.trim().isNotEmpty) {
      final parts = event.name.trim().split(RegExp(r'\s+'));
      firstName = parts.isNotEmpty ? parts.first : '';
      lastName = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    }
    final fullName = [firstName, lastName]
        .where((s) => s.isNotEmpty)
        .join(' ')
        .trim();
    final resolvedName = fullName.isNotEmpty ? fullName : event.name.trim();
    final resolvedPhone = event.phone.trim().isNotEmpty
        ? AuthRepository.normalizePhone(event.phone.trim())
        : prev.phone;

    final resolvedProfilePic =
        event.profilePic.isNotEmpty ? event.profilePic : prev.profilePic;

    _currentUser = prev.copyWith(
      name: resolvedName.isNotEmpty ? resolvedName : prev.name,
      firstName: firstName.isNotEmpty ? firstName : prev.firstName,
      lastName: lastName.isNotEmpty ? lastName : prev.lastName,
      email: event.email.trim().isNotEmpty ? event.email.trim() : prev.email,
      phone: resolvedPhone,
      profilePic: resolvedProfilePic,
    );
    emit(AuthenticatedState(_currentUser!));
    await _repository.saveLocalUser(_currentUser!);

    try {
      final updated = await _repository.updateProfile(
        firstName: firstName.isNotEmpty ? firstName : prev.firstName,
        lastName: lastName.isNotEmpty ? lastName : prev.lastName,
        email: event.email.trim().isNotEmpty ? event.email.trim() : prev.email,
        phone: resolvedPhone,
        profileImage: resolvedProfilePic,
      );
      _currentUser = _currentUser!.copyWith(
        name: updated.name.isNotEmpty ? updated.name : _currentUser!.name,
        firstName: updated.firstName.isNotEmpty
            ? updated.firstName
            : _currentUser!.firstName,
        lastName: updated.lastName.isNotEmpty
            ? updated.lastName
            : _currentUser!.lastName,
        email: updated.email.isNotEmpty ? updated.email : _currentUser!.email,
        phone: updated.phone.isNotEmpty ? updated.phone : _currentUser!.phone,
        profilePic: updated.profilePic.isNotEmpty
            ? updated.profilePic
            : _currentUser!.profilePic,
        status:
            updated.status.isNotEmpty ? updated.status : _currentUser!.status,
        roles: updated.roles.isNotEmpty ? updated.roles : _currentUser!.roles,
        permissions: updated.permissions.isNotEmpty
            ? updated.permissions
            : _currentUser!.permissions,
      );
      emit(AuthenticatedState(_currentUser!));
      await _repository.saveLocalUser(_currentUser!);
    } catch (_) {
      // Optimistic update remains active locally
    }
  }
}
