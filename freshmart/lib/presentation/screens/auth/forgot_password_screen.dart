import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../blocs/auth/auth_bloc.dart';
import '../../../blocs/auth/auth_event.dart';
import '../../../blocs/auth/auth_state.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_ui.dart';
import '../../../core/utils/page_transitions.dart';

class ForgotPasswordScreen extends StatefulWidget implements AuthFlowScreen {
  final String initialIdentifier;
  final String initialToken;
  final bool isBusiness;

  const ForgotPasswordScreen({
    super.key,
    this.initialIdentifier = '',
    this.initialToken = '',
    this.isBusiness = false,
  });

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final TextEditingController _identifierCtrl;
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  String _resetToken = '';
  bool _isResetStep = false;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  @override
  void initState() {
    super.initState();
    _identifierCtrl = TextEditingController(text: widget.initialIdentifier);
    _resetToken = widget.initialToken;
    if (_resetToken.isNotEmpty) {
      _isResetStep = true;
    }
  }

  @override
  void dispose() {
    _identifierCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  void _onRequestReset() {
    final identifier = _identifierCtrl.text.trim();
    if (identifier.isEmpty) {
      AppSnackBar.error(context,
          widget.isBusiness
              ? 'Please enter your business email or mobile number'
              : 'Please enter your email or phone number');
      return;
    }
    FocusScope.of(context).unfocus();
    context.read<AuthBloc>().add(
          ForgotPasswordEvent(
            identifier,
            isBusiness: widget.isBusiness,
          ),
        );
  }

  void _onResetPassword() {
    final newPassword = _newPasswordCtrl.text;
    final confirmPassword = _confirmPasswordCtrl.text;

    if (newPassword.length < 8) {
      AppSnackBar.error(
          context, 'New password must be at least 8 characters long');
      return;
    }
    if (newPassword != confirmPassword) {
      AppSnackBar.error(context, 'Passwords do not match');
      return;
    }

    FocusScope.of(context).unfocus();
    final token = _resetToken.isNotEmpty
        ? _resetToken
        : _identifierCtrl.text.trim();
    context.read<AuthBloc>().add(
          ResetPasswordEvent(
            token: token,
            newPassword: newPassword,
            identifier: _identifierCtrl.text.trim(),
            isBusiness: widget.isBusiness,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is PasswordResetRequestedState) {
          if (state.resetToken != null && state.resetToken!.isNotEmpty) {
            _resetToken = state.resetToken!;
          }
          if (state.message.isNotEmpty) {
            AppSnackBar.info(context, state.message);
          }
          setState(() => _isResetStep = true);
        } else if (state is PasswordResetSuccessState) {
          if (state.message.isNotEmpty) {
            AppSnackBar.success(context, state.message);
          }
          Navigator.pop(context);
        } else if (state is AuthErrorState) {
          AppSnackBar.error(context, state.message);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                size: 20, color: AppColors.textPrimary),
            onPressed: () {
              if (_isResetStep) {
                setState(() => _isResetStep = false);
              } else {
                Navigator.pop(context);
              }
            },
          ),
          title: Text(
            _isResetStep
                ? (widget.isBusiness
                    ? 'Reset Business Password'
                    : 'Reset Password')
                : (widget.isBusiness
                    ? 'Business Forgot Password'
                    : 'Forgot Password'),
            style: AppTextStyles.heading2.copyWith(fontSize: 18),
          ),
        ),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.translucent,
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Image.asset(
                      AppAssets.logo,
                      width: 115,
                      height: 115,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.shopping_basket_rounded,
                        color: AppColors.primary,
                        size: 58,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Center(
                    child: Text(
                      _isResetStep
                          ? 'Set a New Password'
                          : (widget.isBusiness
                              ? 'Forgot Business Password?'
                              : 'Forgot your password?'),
                      style: AppTextStyles.heading1.copyWith(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: Text(
                      _isResetStep
                          ? 'Enter and confirm your new password below.'
                          : (widget.isBusiness
                              ? 'Enter your registered business email or mobile number to receive password reset instructions.'
                              : 'Enter your registered email or phone number to receive password reset instructions.'),
                      textAlign: TextAlign.center,
                      style: AppTextStyles.bodySmall.copyWith(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (!_isResetStep) ...[
                    Text(
                      widget.isBusiness
                          ? 'Business Email or Mobile'
                          : 'Email or Phone Number',
                      style: AppTextStyles.bodySmall.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildTextField(
                      controller: _identifierCtrl,
                      hint: widget.isBusiness
                          ? 'e.g. business@freshies.com or +919876543220'
                          : 'e.g. rahul@example.com or +919123456789',
                      icon: widget.isBusiness
                          ? Icons.business_center_rounded
                          : Icons.person_outline_rounded,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _onRequestReset(),
                    ),
                    const SizedBox(height: 24),
                    BlocBuilder<AuthBloc, AuthState>(
                      builder: (context, state) {
                        final isLoading = state is AuthLoading;
                        return SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton(
                            onPressed: isLoading ? null : _onRequestReset,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14)),
                            ),
                            child: isLoading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                          Colors.white),
                                    ),
                                  )
                                : const Text(
                                    'Continue',
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                          ),
                        );
                      },
                    ),
                  ] else ...[
                    Text(
                      'New Password',
                      style: AppTextStyles.bodySmall.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildTextField(
                      controller: _newPasswordCtrl,
                      hint: 'Enter new password (min 8 chars)',
                      icon: Icons.lock_outline_rounded,
                      obscureText: _obscureNew,
                      textInputAction: TextInputAction.next,
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureNew
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 20,
                          color: AppColors.textMuted,
                        ),
                        onPressed: () =>
                            setState(() => _obscureNew = !_obscureNew),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Confirm New Password',
                      style: AppTextStyles.bodySmall.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildTextField(
                      controller: _confirmPasswordCtrl,
                      hint: 'Re-enter new password',
                      icon: Icons.lock_reset_rounded,
                      obscureText: _obscureConfirm,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _onResetPassword(),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureConfirm
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 20,
                          color: AppColors.textMuted,
                        ),
                        onPressed: () =>
                            setState(() => _obscureConfirm = !_obscureConfirm),
                      ),
                    ),
                    const SizedBox(height: 24),
                    BlocBuilder<AuthBloc, AuthState>(
                      builder: (context, state) {
                        final isLoading = state is AuthLoading;
                        return SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton(
                            onPressed: isLoading ? null : _onResetPassword,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14)),
                            ),
                            child: isLoading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                          Colors.white),
                                    ),
                                  )
                                : const Text(
                                    'Reset Password',
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscureText = false,
    Widget? suffixIcon,
    TextInputAction? textInputAction,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      style: AppTextStyles.bodyLarge
          .copyWith(fontSize: 15, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppTextStyles.bodySmall
            .copyWith(color: AppColors.textMuted, fontSize: 14),
        prefixIcon:
            Icon(icon, color: AppColors.primary.withOpacity(0.7), size: 20),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.primary.withOpacity(0.25)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        isDense: true,
      ),
    );
  }
}

