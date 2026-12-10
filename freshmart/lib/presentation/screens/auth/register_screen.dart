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
import '../../../data/repositories/business_repository.dart';
import '../main_navigation_screen.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget implements AuthFlowScreen {
  final String initialAccountType; // 'personal' or 'business'

  const RegisterScreen({
    super.key,
    this.initialAccountType = 'personal',
  });

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen>
    with SingleTickerProviderStateMixin {
  late String _accountType; // 'personal' or 'business'

  // ── Personal Form Controllers & Nodes ──────────────────────────────────────
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  final _firstNameFocus = FocusNode();
  final _lastNameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();

  // ── Business Form Controllers & Nodes ──────────────────────────────────────
  final _bizNameCtrl = TextEditingController();
  final _contactPersonCtrl = TextEditingController();
  final _bizEmailCtrl = TextEditingController();
  final _bizPhoneCtrl = TextEditingController();
  final _bizPasswordCtrl = TextEditingController();
  final _bizConfirmPasswordCtrl = TextEditingController();
  final _gstCtrl = TextEditingController();
  final _panCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController(text: 'Hyderabad');
  final _stateCtrl = TextEditingController(text: 'Telangana');
  final _postalCodeCtrl = TextEditingController();

  final _bizNameFocus = FocusNode();
  final _contactPersonFocus = FocusNode();
  final _bizEmailFocus = FocusNode();
  final _bizPhoneFocus = FocusNode();
  final _bizPasswordFocus = FocusNode();
  final _bizConfirmPasswordFocus = FocusNode();
  final _gstFocus = FocusNode();
  final _addressFocus = FocusNode();
  final _cityFocus = FocusNode();
  final _postalCodeFocus = FocusNode();

  String? _selectedCategory;
  List<String> _categories = [];
  bool _isLoadingCategories = false;

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  late final AnimationController _animCtrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _accountType = widget.initialAccountType.toLowerCase() == 'business'
        ? 'business'
        : 'personal';

    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _fade = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic));
    _animCtrl.forward();

    if (_accountType == 'business') {
      _loadCategories();
    }
  }

  Future<void> _loadCategories() async {
    if (_categories.isNotEmpty) return;
    setState(() => _isLoadingCategories = true);
    final list = await BusinessRepository().getBusinessCategories();
    if (mounted) {
      setState(() {
        _categories = list;
        if (_categories.isNotEmpty && _selectedCategory == null) {
          _selectedCategory = _categories.first;
        }
        _isLoadingCategories = false;
      });
    }
  }

  void _onAccountTypeChanged(String? newType) {
    if (newType == null || newType == _accountType) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _accountType = newType;
    });
    if (_accountType == 'business') {
      _loadCategories();
    }
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();

    _firstNameFocus.dispose();
    _lastNameFocus.dispose();
    _emailFocus.dispose();
    _phoneFocus.dispose();
    _passwordFocus.dispose();
    _confirmPasswordFocus.dispose();

    _bizNameCtrl.dispose();
    _contactPersonCtrl.dispose();
    _bizEmailCtrl.dispose();
    _bizPhoneCtrl.dispose();
    _bizPasswordCtrl.dispose();
    _bizConfirmPasswordCtrl.dispose();
    _gstCtrl.dispose();
    _panCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _postalCodeCtrl.dispose();

    _bizNameFocus.dispose();
    _contactPersonFocus.dispose();
    _bizEmailFocus.dispose();
    _bizPhoneFocus.dispose();
    _bizPasswordFocus.dispose();
    _bizConfirmPasswordFocus.dispose();
    _gstFocus.dispose();
    _addressFocus.dispose();
    _cityFocus.dispose();
    _postalCodeFocus.dispose();

    _animCtrl.dispose();
    super.dispose();
  }

  void _onRegisterPersonal() {
    final firstName = _firstNameCtrl.text.trim();
    final lastName = _lastNameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final password = _passwordCtrl.text;
    final confirmPassword = _confirmPasswordCtrl.text;

    if (firstName.isEmpty || lastName.isEmpty) {
      AppSnackBar.error(context, 'Please enter your first and last name');
      return;
    }
    if (email.isEmpty || !email.contains('@')) {
      AppSnackBar.error(context, 'Please enter a valid email address');
      return;
    }
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 10) {
      AppSnackBar.error(context, 'Please enter a valid 10-digit phone number');
      return;
    }
    if (password.length < 6) {
      AppSnackBar.error(context, 'Password must be at least 6 characters long');
      return;
    }
    if (password != confirmPassword) {
      AppSnackBar.error(context, 'Passwords do not match');
      return;
    }

    FocusScope.of(context).unfocus();
    context.read<AuthBloc>().add(
          RegisterEvent(
            firstName: firstName,
            lastName: lastName,
            email: email,
            phone: phone,
            password: password,
          ),
        );
  }

  void _onRegisterBusiness() {
    final bName = _bizNameCtrl.text.trim();
    final contact = _contactPersonCtrl.text.trim();
    final email = _bizEmailCtrl.text.trim();
    final phone = _bizPhoneCtrl.text.trim();
    final password = _bizPasswordCtrl.text;
    final confirm = _bizConfirmPasswordCtrl.text;

    if (bName.isEmpty) {
      AppSnackBar.error(context, 'Please enter registered Business Name');
      return;
    }
    if (contact.isEmpty) {
      AppSnackBar.error(context, 'Please enter Contact Person Name');
      return;
    }
    if (email.isEmpty || !email.contains('@')) {
      AppSnackBar.error(context, 'Please enter a valid business email');
      return;
    }
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 10) {
      AppSnackBar.error(context, 'Please enter a valid 10-digit mobile number');
      return;
    }
    if (password.length < 6) {
      AppSnackBar.error(context, 'Password must be at least 6 characters');
      return;
    }
    if (password != confirm) {
      AppSnackBar.error(context, 'Passwords do not match');
      return;
    }
    if (_selectedCategory == null || _selectedCategory!.isEmpty) {
      AppSnackBar.error(context, 'Please select a business category');
      return;
    }

    FocusScope.of(context).unfocus();
    context.read<AuthBloc>().add(
          RegisterBusinessEvent(
            businessName: bName,
            contactPersonName: contact,
            email: email,
            mobileNumber: phone,
            password: password,
            businessCategory: _selectedCategory!,
            gstNumber: _gstCtrl.text.trim(),
            panNumber: _panCtrl.text.trim(),
            businessAddress: _addressCtrl.text.trim(),
            city: _cityCtrl.text.trim(),
            state: _stateCtrl.text.trim(),
            postalCode: _postalCodeCtrl.text.trim(),
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final isBusiness = _accountType == 'business';

    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is AuthenticatedState) {
          AppSnackBar.success(
              context, 'Welcome to Freshies Farms, ${state.user.name}! 🎉');
          MainNavigationScreen.completeAuth(context);
        } else if (state is RegistrationSuccessState) {
          AppSnackBar.success(context, state.message);
          if (Navigator.canPop(context)) {
            Navigator.pop(context);
          } else {
            Navigator.pushReplacement(
              context,
              FadeScalePageRoute(page: const LoginScreen()),
            );
          }
        } else if (state is AuthErrorState) {
          AppSnackBar.error(context, state.message);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          toolbarHeight: 48,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                size: 18, color: AppColors.textPrimary),
            onPressed: () {
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              } else {
                Navigator.pushReplacement(
                  context,
                  FadeScalePageRoute(page: const LoginScreen()),
                );
              }
            },
          ),
        ),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.translucent,
          child: SafeArea(
            child: FadeTransition(
              opacity: _fade,
              child: SlideTransition(
                position: _slide,
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── App Logo & Title ─────────────────────────────────
                      Center(
                        child: Column(
                          children: [
                            Image.asset(
                              AppAssets.logo,
                              width: 76,
                              height: 76,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Center(
                                child: Icon(Icons.shopping_basket_rounded,
                                    size: 54, color: AppColors.primary),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Freshies Farms',
                              style: AppTextStyles.heading1.copyWith(
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                color: AppColors.primary,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Fresh groceries delivered to your doorstep in 10-20 mins',
                              style: AppTextStyles.bodySmall.copyWith(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 22),

                      // ── Header Title & Subtitle ──────────────────────────
                      Text(
                        'Create Account',
                        style: AppTextStyles.heading2.copyWith(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF1E293B),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isBusiness
                            ? 'Wholesale rates, bulk ordering & GST billing'
                            : 'Please fill in your details to get started',
                        style: AppTextStyles.bodySmall.copyWith(
                          color: const Color(0xFF64748B),
                          fontSize: 13,
                        ),
                      ),

                      const SizedBox(height: 18),

                      // ── Account Type Dropdown Selector ─────────────────────
                      const _FieldLabel(text: 'Account Type *'),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: const Color(0xFFCBD5E1), width: 1.2),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _accountType,
                            isExpanded: true,
                            icon: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: Color(0xFF475569),
                              size: 24,
                            ),
                            dropdownColor: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            items: [
                              DropdownMenuItem<String>(
                                value: 'personal',
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary
                                            .withOpacity(0.12),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.person_rounded,
                                        size: 16,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    const Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          'Personal Account',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF1E293B),
                                          ),
                                        ),
                                        Text(
                                          'For personal & home grocery shopping',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                            color: Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              DropdownMenuItem<String>(
                                value: 'business',
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0284C7)
                                            .withOpacity(0.12),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.business_center_rounded,
                                        size: 16,
                                        color: Color(0xFF0284C7),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    const Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          'Business Account (B2B)',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF1E293B),
                                          ),
                                        ),
                                        Text(
                                          'Wholesale rates, bulk order & GST',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                            color: Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            onChanged: _onAccountTypeChanged,
                          ),
                        ),
                      ),

                      const SizedBox(height: 18),

                      // ── Dynamic Form Fields: Personal vs. Business ────────
                      if (!isBusiness) ...[
                        // ── PERSONAL FIELDS ─────────────────────────────────
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const _FieldLabel(text: 'First Name *'),
                                  const SizedBox(height: 5),
                                  _InputField(
                                    controller: _firstNameCtrl,
                                    focusNode: _firstNameFocus,
                                    textInputAction: TextInputAction.next,
                                    hint: 'First name',
                                    icon: Icons.person_outline_rounded,
                                    onSubmitted: (_) => FocusScope.of(context)
                                        .requestFocus(_lastNameFocus),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const _FieldLabel(text: 'Last Name *'),
                                  const SizedBox(height: 5),
                                  _InputField(
                                    controller: _lastNameCtrl,
                                    focusNode: _lastNameFocus,
                                    textInputAction: TextInputAction.next,
                                    hint: 'Last name',
                                    icon: Icons.person_outline_rounded,
                                    onSubmitted: (_) => FocusScope.of(context)
                                        .requestFocus(_emailFocus),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 13),
                        const _FieldLabel(text: 'Email Address *'),
                        const SizedBox(height: 5),
                        _InputField(
                          controller: _emailCtrl,
                          focusNode: _emailFocus,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          hint: 'name@example.com',
                          icon: Icons.email_outlined,
                          onSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_phoneFocus),
                        ),
                        const SizedBox(height: 13),
                        const _FieldLabel(text: 'Phone Number *'),
                        const SizedBox(height: 5),
                        _InputField(
                          controller: _phoneCtrl,
                          focusNode: _phoneFocus,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          hint: '+91 91234 56789',
                          icon: Icons.phone_outlined,
                          onSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_passwordFocus),
                        ),
                        const SizedBox(height: 13),
                        const _FieldLabel(text: 'Password *'),
                        const SizedBox(height: 5),
                        _InputField(
                          controller: _passwordCtrl,
                          focusNode: _passwordFocus,
                          textInputAction: TextInputAction.next,
                          hint: 'Create password (min 6 chars)',
                          icon: Icons.lock_outline_rounded,
                          obscureText: _obscurePassword,
                          onSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_confirmPasswordFocus),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                 ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 20,
                              color: const Color(0xFF94A3B8),
                            ),
                            onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword),
                          ),
                        ),
                        const SizedBox(height: 13),
                        const _FieldLabel(text: 'Confirm Password *'),
                        const SizedBox(height: 5),
                        _InputField(
                          controller: _confirmPasswordCtrl,
                          focusNode: _confirmPasswordFocus,
                          textInputAction: TextInputAction.done,
                          hint: 'Re-enter your password',
                          icon: Icons.lock_reset_rounded,
                          obscureText: _obscureConfirmPassword,
                          onSubmitted: (_) => _onRegisterPersonal(),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureConfirmPassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 20,
                              color: const Color(0xFF94A3B8),
                            ),
                            onPressed: () => setState(() =>
                                _obscureConfirmPassword =
                                    !_obscureConfirmPassword),
                          ),
                        ),
                      ] else ...[
                        // ── BUSINESS FIELDS ─────────────────────────────────
                        const _FieldLabel(text: 'Business Name *'),
                        const SizedBox(height: 5),
                        _InputField(
                          controller: _bizNameCtrl,
                          focusNode: _bizNameFocus,
                          textInputAction: TextInputAction.next,
                          hint: 'e.g. Grand Heritage Hotel / Fresh Cafe',
                          icon: Icons.business_rounded,
                          onSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_contactPersonFocus),
                        ),
                        const SizedBox(height: 13),

                        const _FieldLabel(text: 'Business Category *'),
                        const SizedBox(height: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: const Color(0xFFCBD5E1), width: 1.2),
                          ),
                          child: _isLoadingCategories
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 12),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 1.5,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                  AppColors.primary),
                                        ),
                                      ),
                                      SizedBox(width: 10),
                                      Text(
                                        'Loading categories from server...',
                                        style: TextStyle(
                                            fontSize: 13,
                                            color: Color(0xFF94A3B8)),
                                      ),
                                    ],
                                  ),
                                )
                              : _categories.isEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 10),
                                      child: Row(
                                        children: [
                                          const Expanded(
                                            child: Text(
                                              'No categories available',
                                              style: TextStyle(
                                                  fontSize: 13,
                                                  color: Color(0xFF94A3B8)),
                                            ),
                                          ),
                                          InkWell(
                                            onTap: _loadCategories,
                                            child: const Text(
                                              'Retry',
                                              style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppColors.primary),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : DropdownButtonHideUnderline(
                                      child: DropdownButton<String>(
                                        isExpanded: true,
                                        value: _selectedCategory,
                                        hint: const Text('Select Category',
                                            style: TextStyle(
                                                fontSize: 13,
                                                color: Color(0xFF94A3B8))),
                                        icon: const Icon(
                                            Icons.arrow_drop_down_rounded,
                                            color: AppColors.textSecondary),
                                        items: _categories.map((c) {
                                          return DropdownMenuItem(
                                            value: c,
                                            child: Text(
                                              c,
                                              style: AppTextStyles.bodyMedium
                                                  .copyWith(fontSize: 13.5),
                                            ),
                                          );
                                        }).toList(),
                                        onChanged: (val) {
                                          if (val != null) {
                                            setState(() =>
                                                _selectedCategory = val);
                                          }
                                        },
                                      ),
                                    ),
                        ),
                        const SizedBox(height: 13),

                        const _FieldLabel(text: 'Contact Person *'),
                        const SizedBox(height: 5),
                        _InputField(
                          controller: _contactPersonCtrl,
                          focusNode: _contactPersonFocus,
                          textInputAction: TextInputAction.next,
                          hint: 'e.g. Rajesh Verma',
                          icon: Icons.person_rounded,
                          onSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_bizEmailFocus),
                        ),
                        const SizedBox(height: 13),

                        const _FieldLabel(text: 'Business Email *'),
                        const SizedBox(height: 5),
                        _InputField(
                          controller: _bizEmailCtrl,
                          focusNode: _bizEmailFocus,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          hint: 'procurement@company.com',
                          icon: Icons.email_outlined,
                          onSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_bizPhoneFocus),
                        ),
                        const SizedBox(height: 13),

                        const _FieldLabel(text: 'Mobile Number *'),
                        const SizedBox(height: 5),
                        _InputField(
                          controller: _bizPhoneCtrl,
                          focusNode: _bizPhoneFocus,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          hint: '+91 98765 43210',
                          icon: Icons.phone_outlined,
                          onSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_bizPasswordFocus),
                        ),
                        const SizedBox(height: 13),

                        const _FieldLabel(text: 'Password *'),
                        const SizedBox(height: 5),
                        _InputField(
                          controller: _bizPasswordCtrl,
                          focusNode: _bizPasswordFocus,
                          textInputAction: TextInputAction.next,
                          hint: 'Minimum 6 characters',
                          icon: Icons.lock_outline_rounded,
                          obscureText: _obscurePassword,
                          onSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_bizConfirmPasswordFocus),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 20,
                              color: const Color(0xFF94A3B8),
                            ),
                            onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword),
                          ),
                        ),
                        const SizedBox(height: 13),

                        const _FieldLabel(text: 'Confirm Password *'),
                        const SizedBox(height: 5),
                        _InputField(
                          controller: _bizConfirmPasswordCtrl,
                          focusNode: _bizConfirmPasswordFocus,
                          textInputAction: TextInputAction.next,
                          hint: 'Re-enter your password',
                          icon: Icons.lock_reset_rounded,
                          obscureText: _obscureConfirmPassword,
                          onSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_gstFocus),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureConfirmPassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 20,
                              color: const Color(0xFF94A3B8),
                            ),
                            onPressed: () => setState(() =>
                                _obscureConfirmPassword =
                                    !_obscureConfirmPassword),
                          ),
                        ),
                        const SizedBox(height: 13),

                        const _FieldLabel(text: 'GST Number (Optional)'),
                        const SizedBox(height: 5),
                        _InputField(
                          controller: _gstCtrl,
                          focusNode: _gstFocus,
                          textInputAction: TextInputAction.next,
                          hint: 'e.g. 36AABCU9603R1ZM',
                          icon: Icons.receipt_long_rounded,
                          onSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_addressFocus),
                        ),
                        const SizedBox(height: 13),

                        const _FieldLabel(text: 'Delivery Address (Optional)'),
                        const SizedBox(height: 5),
                        _InputField(
                          controller: _addressCtrl,
                          focusNode: _addressFocus,
                          textInputAction: TextInputAction.next,
                          hint: 'Street, Area, Landmark',
                          icon: Icons.location_on_outlined,
                          onSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_cityFocus),
                        ),
                        const SizedBox(height: 13),

                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const _FieldLabel(text: 'City (Optional)'),
                                  const SizedBox(height: 5),
                                  _InputField(
                                    controller: _cityCtrl,
                                    focusNode: _cityFocus,
                                    textInputAction: TextInputAction.next,
                                    hint: 'City',
                                    icon: Icons.location_city_rounded,
                                    onSubmitted: (_) => FocusScope.of(context)
                                        .requestFocus(_postalCodeFocus),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const _FieldLabel(
                                      text: 'Postal Code (Optional)'),
                                  const SizedBox(height: 5),
                                  _InputField(
                                    controller: _postalCodeCtrl,
                                    focusNode: _postalCodeFocus,
                                    textInputAction: TextInputAction.done,
                                    hint: 'e.g. 500081',
                                    keyboardType: TextInputType.number,
                                    icon: Icons.pin_drop_outlined,
                                    onSubmitted: (_) => _onRegisterBusiness(),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 22),

                      // ── Register Submit Button ────────────────────────────
                      BlocBuilder<AuthBloc, AuthState>(
                        builder: (context, state) {
                          final isLoading = state is AuthLoading;
                          return SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: ElevatedButton(
                              onPressed: isLoading
                                  ? null
                                  : (isBusiness
                                      ? _onRegisterBusiness
                                      : _onRegisterPersonal),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shadowColor: Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: isLoading
                                  ? Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.2,
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                                    Colors.white),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        const Text(
                                          'Creating Account...',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    )
                                  : const Text(
                                      'Create Account',
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.3,
                                        color: Colors.white,
                                      ),
                                    ),
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 16),

                      // ── Already have an account? Sign In Link ─────────────
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'Already have an account? ',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              if (Navigator.canPop(context)) {
                                Navigator.of(context).pop();
                              } else {
                                Navigator.of(context).pushReplacement(
                                  FadeScalePageRoute(
                                      page: const LoginScreen()),
                                );
                              }
                            },
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 6),
                              child: Text(
                                'Sign In',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Terms note
                      Center(
                        child: Text(
                          isBusiness
                              ? 'By registering a business account, you agree to our Terms of Service & B2B Wholesale Policy'
                              : 'By creating an account, you agree to our Terms & Privacy Policy',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF94A3B8),
                            height: 1.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel({required this.text});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontWeight: FontWeight.w700,
        color: Color(0xFF1E293B),
        fontSize: 13,
      ),
    );
  }
}

class _InputField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData? icon;
  final bool obscureText;
  final Widget? suffixIcon;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onSubmitted;

  const _InputField({
    required this.controller,
    required this.hint,
    this.icon,
    this.obscureText = false,
    this.suffixIcon,
    this.focusNode,
    this.textInputAction,
    this.keyboardType,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      obscureText: obscureText,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: Color(0xFF1E293B),
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(
          color: Color(0xFF94A3B8),
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        prefixIcon: icon != null
            ? Icon(icon, color: const Color(0xFF64748B), size: 20)
            : null,
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding:
            const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
        ),
        isDense: true,
      ),
    );
  }
}
