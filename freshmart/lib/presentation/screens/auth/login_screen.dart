import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../blocs/auth/auth_bloc.dart';
import '../../../blocs/auth/auth_event.dart';
import '../../../blocs/auth/auth_state.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_navigation.dart';
import '../../../core/utils/app_ui.dart';
import '../../../core/utils/page_transitions.dart';
import '../main_navigation_screen.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

// ─── Ball animation constants (mirrored from splash_screen.dart) ──────────────

// Logo image aspect: 1254 × 1254 (circular Freshies Farms emblem)
const double _logoAspect = 1.0;

// Landing spots as fractions of the circular logo arc (F, R, E, S, H, I)
const List<Offset> _pts = [
  Offset(0.185, 0.355),
  Offset(0.235, 0.265),
  Offset(0.305, 0.200),
  Offset(0.385, 0.165),
  Offset(0.455, 0.155),
  Offset(0.505, 0.155),
];
const double _ballR = 0.0136; // ball radius as fraction of logo width

// Timeline (ms)
const double _totalMs = 6400;
const double _logoFadeAt = 500;
const double _heroAt = 1500;
const double _heroMs = 3510;
const double _celebrateAt = _heroAt + _heroMs; // 5010

// Hero ball motion
const double _fallMs = 700;
const double _relaxMs = 90;
const double _finalRelaxMs = 110;
const List<double> _hopMs = [420, 380, 400, 400, 650];
const List<double> _hopH = [0.20, 0.10, 0.13, 0.10, 0.28];
const List<double> _landAt = [700, 1210, 1680, 2170, 2660];

const List<Color> _ballCols = [
  Color(0xFF0F9D4A),
  Color(0xFF8BC34A),
  Color(0xFFF5D90A),
  Color(0xFF0F7A3D),
  Color(0xFFC6E03A),
];

double _lerp(double a, double b, double t) => a + (b - a) * t;

// ─── LoginScreen ─────────────────────────────────────────────────────────────

class LoginScreen extends StatefulWidget implements AuthFlowScreen {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _usernameFocus = FocusNode();
  final _passwordFocus = FocusNode();
  bool _obscurePassword = true;

  // Business login state
  bool _isBusinessMode = false;
  final _bizIdentifierCtrl =
      TextEditingController(text: 'business@freshies.com');
  final _bizPasswordCtrl =
      TextEditingController(text: 'Business@Freshies123!');
  final _bizIdentifierFocus = FocusNode();
  final _bizPasswordFocus = FocusNode();

  // Page-enter animation
  late final AnimationController _animCtrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  // Ball animation — master timeline (runs once, same as splash)
  late final AnimationController _ballCtrl;

  // Idle float (starts after ball animation completes)
  late final AnimationController _floatCtrl;

  // Spark data for the "i" celebration
  late final List<_LoginSpark> _sparks;

  // Pop painters for grocery emojis on each letter
  static const _popEmoji = ['🍎', '🥕', '🍅', '🍋', '🍌'];
  List<TextPainter> _popTp = [];
  double _lastLogoW = 0;

  bool _ballDone = false;
  final ExitGuard _exitGuard = ExitGuard();

  @override
  void initState() {
    super.initState();

    // Page-enter slide + fade
    _animCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 550));
    _fade = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic));
    _animCtrl.forward();

    // Ball master timeline (same 6400 ms as splash)
    _ballCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6400),
    )..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) {
          setState(() => _ballDone = true);
          _floatCtrl.repeat(reverse: true);
        }
      });

    // Idle float (starts only after ball sequence finishes)
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );

    // Fixed sparks for celebration ring
    final rnd = math.Random(42);
    _sparks = List.generate(
        12,
        (i) => _LoginSpark(
              angle: i / 12 * 2 * math.pi,
              distFrac: 0.07 + rnd.nextDouble() * 0.06,
              sizeFrac: 0.5 + rnd.nextDouble() * 0.5,
              color: _ballCols[i % 5],
            ));

    // Precache logo then start ball animation
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      precacheImage(const AssetImage(AppAssets.logoSplash), context)
          .catchError((_) {})
          .whenComplete(() {
        if (mounted) _ballCtrl.forward();
      });
      _usernameFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    _bizIdentifierCtrl.dispose();
    _bizPasswordCtrl.dispose();
    _bizIdentifierFocus.dispose();
    _bizPasswordFocus.dispose();
    _animCtrl.dispose();
    _ballCtrl.dispose();
    _floatCtrl.dispose();
    for (final t in _popTp) {
      t.dispose();
    }
    super.dispose();
  }

  // Lazily create / recreate pop TextPainters when logo width changes
  void _ensurePopPainters(double logoW) {
    if ((logoW - _lastLogoW).abs() < 0.5 && _popTp.isNotEmpty) return;
    for (final t in _popTp) {
      t.dispose();
    }
    _lastLogoW = logoW;
    _popTp = _popEmoji.map((e) => _makeLoginTp(e, logoW * 0.06)).toList();
  }

  void _onLogin() {
    FocusScope.of(context).unfocus();
    if (_isBusinessMode) {
      final identifier = _bizIdentifierCtrl.text.trim();
      final password = _bizPasswordCtrl.text;
      if (identifier.isEmpty || password.isEmpty) {
        AppSnackBar.error(
            context, 'Please enter your business email/phone and password');
        return;
      }
      context.read<AuthBloc>().add(
            LoginBusinessEvent(identifier: identifier, password: password),
          );
    } else {
      final username = _usernameCtrl.text.trim();
      final password = _passwordCtrl.text;
      if (username.isEmpty || password.isEmpty) {
        AppSnackBar.error(context, 'Please enter your username and password');
        return;
      }
      context.read<AuthBloc>().add(
            LoginWithCredentialsEvent(username: username, password: password),
          );
    }
  }

  // ── Logo widget with full ball animation ────────────────────────────────────
  Widget _buildLogoArea() {
    return LayoutBuilder(builder: (context, box) {
      // Fit the circular logo into the horizontal space (82 px on login)
      final logoW = math.min(box.maxWidth, 82.0);
      final logoH = logoW / _logoAspect;
      _ensurePopPainters(logoW);

      return AnimatedBuilder(
        animation: Listenable.merge([_ballCtrl, _floatCtrl]),
        builder: (context, _) {
          final ms = _ballCtrl.value * _totalMs;

          // Idle float offset (only active after ball sequence)
          double floatDy = 0;
          if (_ballDone && _floatCtrl.isAnimating) {
            final pe = Curves.easeInOut.transform(_floatCtrl.value);
            floatDy = pe < 0.5
                ? _lerp(0, -7, pe / 0.5)
                : _lerp(-7, 0, (pe - 0.5) / 0.5);
          }

          // Logo fade-in (same as splash: starts at 500 ms)
          final fe = Curves.easeOut
              .transform(((ms - _logoFadeAt) / 700).clamp(0.0, 1.0));

          // Pulse when ball lands on the "i"
          double pulse = 1.0;
          final pp = (ms - _celebrateAt) / 550;
          if (pp > 0 && pp < 1) {
            final pe = Curves.easeOut.transform(pp);
            pulse = pe < 0.5
                ? _lerp(1.0, 1.05, pe / 0.5)
                : _lerp(1.05, 1.0, (pe - 0.5) / 0.5);
          }

          Widget logoImg = Image.asset(
            AppAssets.logo,
            width: logoW,
            height: logoH,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Center(
              child: Icon(Icons.shopping_basket_rounded,
                  size: 58, color: AppColors.primary),
            ),
          );

          // Shine sweep after celebration (same as splash)
          final sp = (ms - _celebrateAt - 300) / 1000;
          if (sp > 0 && sp < 1) {
            final bx = _lerp(-logoW, 2 * logoW, Curves.easeInOut.transform(sp));
            logoImg = ShaderMask(
              blendMode: BlendMode.srcATop,
              shaderCallback: (r) {
                final c = Offset(bx, r.height / 2);
                final d = const Offset(0.966, 0.259) * (logoW * 0.2);
                return ui.Gradient.linear(
                  c - d,
                  c + d,
                  [
                    Colors.white.withOpacity(0.0),
                    Colors.white.withOpacity(0.75),
                    Colors.white.withOpacity(0.0),
                  ],
                  const [0.0, 0.5, 1.0],
                );
              },
              child: logoImg,
            );
          }

          return SizedBox(
            width: logoW,
            height: logoH, // no extra gap between logo and brand name
            child: Transform.translate(
              offset: Offset(0, floatDy),
              child: Transform.scale(
                scale: pulse,
                child: SizedBox(
                  width: logoW,
                  height: logoH,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Logo image (fades + scales in)
                      Opacity(
                        opacity: fe,
                        child: Transform.scale(
                          scale: 0.9 + 0.1 * fe,
                          child: logoImg,
                        ),
                      ),
                      // Ball + pop-outs + celebration FX
                      CustomPaint(
                        size: Size(logoW, logoH),
                        painter: _LogoLoginFxPainter(
                          ms: ms,
                          popTp: _popTp,
                          sparks: _sparks,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    // After a logout / session expiry Login is the only route in the stack.
    // Back must not silently kill the app there, so it asks for a second press.
    final isRootRoute = ModalRoute.of(context)?.isFirst ?? false;

    return PopScope(
      canPop: !isRootRoute,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _exitGuard.confirmExit(context)) {
          ExitGuard.exitApp();
        }
      },
      child: BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is AuthenticatedState) {
          // Removes Login / Register / Forgot-password from the back stack.
          MainNavigationScreen.completeAuth(context);
          return;
        }
        // The Register screen shows its own success / error messages while it
        // is on top – avoid showing every message twice.
        final topType =
            AppNav.metaOf(AppNav.topRoute(Navigator.of(context)))?.pageType;
        final registerOnTop = topType == RegisterScreen;
        if (state is RegistrationSuccessState) {
          if (!registerOnTop) AppSnackBar.success(context, state.message);
        } else if (state is PasswordResetRequestedState) {
          AppSnackBar.success(context, state.message);
        } else if (state is PasswordResetSuccessState) {
          AppSnackBar.success(context, state.message);
        } else if (state is AuthErrorState) {
          if (!registerOnTop) AppSnackBar.error(context, state.message);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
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
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: 30,),
                      // ── Logo ball animation + brand name ──────────────
                      Center(
                        child: Column(
                          children: [
                            _buildLogoArea(),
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
                            const SizedBox(height: 4),
                            Text(
                              'Fresh groceries delivered to your doorstep in 10-20 mins',
                              style: AppTextStyles.bodySmall.copyWith(
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 18),

                      // ── Account Type Buttons (Personal vs Business) ─────────
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFFE2E8F0),
                            width: 1,
                          ),
                        ),
                        padding: const EdgeInsets.all(4),
                        child: Row(
                          children: [
                            // ── Button 1: Personal ───────────────────────────
                            Expanded(
                              child: InkWell(
                                onTap: () {
                                  if (_isBusinessMode) {
                                    setState(() => _isBusinessMode = false);
                                  }
                                },
                                borderRadius: BorderRadius.circular(9),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 10),
                                  decoration: BoxDecoration(
                                    color: !_isBusinessMode
                                        ? AppColors.primary
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(9),
                                    boxShadow: !_isBusinessMode
                                        ? [
                                            BoxShadow(
                                              color: AppColors.primary
                                                  .withOpacity(0.3),
                                              blurRadius: 6,
                                              offset: const Offset(0, 2),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.person_rounded,
                                        size: 18,
                                        color: !_isBusinessMode
                                            ? Colors.white
                                            : const Color(0xFF64748B),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Personal',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: !_isBusinessMode
                                              ? Colors.white
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            const SizedBox(width: 4),

                            // ── Button 2: Business ───────────────────────────
                            Expanded(
                              child: InkWell(
                                onTap: () {
                                  if (!_isBusinessMode) {
                                    setState(() => _isBusinessMode = true);
                                  }
                                },
                                borderRadius: BorderRadius.circular(9),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 10),
                                  decoration: BoxDecoration(
                                    color: _isBusinessMode
                                        ? AppColors.primary
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(9),
                                    boxShadow: _isBusinessMode
                                        ? [
                                            BoxShadow(
                                              color: AppColors.primary
                                                  .withOpacity(0.3),
                                              blurRadius: 6,
                                              offset: const Offset(0, 2),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.storefront_rounded,
                                        size: 18,
                                        color: _isBusinessMode
                                            ? Colors.white
                                            : const Color(0xFF64748B),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Business',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: _isBusinessMode
                                              ? Colors.white
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: _isBusinessMode
                                              ? Colors.white.withOpacity(0.25)
                                              : const Color(0xFFCBD5E1),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          'B2B',
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                            color: _isBusinessMode
                                                ? Colors.white
                                                : const Color(0xFF475569),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 18),

                      if (!_isBusinessMode) ...[
                        // ── Personal Login Form ─────────────────────────────
                        Text(
                          'Welcome back',
                          style: AppTextStyles.heading2.copyWith(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Please sign in to continue',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: const Color(0xFF64748B),
                            fontSize: 13,
                          ),
                        ),

                        const SizedBox(height: 18),

                        // ── Username ──────────────────────────────────────
                        const _FieldLabel(text: 'Username'),
                        const SizedBox(height: 6),
                        _InputField(
                          controller: _usernameCtrl,
                          focusNode: _usernameFocus,
                          autofocus: true,
                          textInputAction: TextInputAction.next,
                          hint: 'Enter your username or email',
                          icon: Icons.person_outline_rounded,
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) {
                            FocusScope.of(context).requestFocus(_passwordFocus);
                          },
                        ),

                        const SizedBox(height: 14),

                        // ── Password ──────────────────────────────────────
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const _FieldLabel(text: 'Password'),
                            InkWell(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  FadeScalePageRoute(
                                    page: ForgotPasswordScreen(
                                      initialIdentifier:
                                          _usernameCtrl.text.trim(),
                                    ),
                                  ),
                                );
                              },
                              child: const Text(
                                'Forgot Password?',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        _InputField(
                          controller: _passwordCtrl,
                          focusNode: _passwordFocus,
                          textInputAction: TextInputAction.done,
                          hint: 'Enter your password',
                          icon: Icons.lock_outline_rounded,
                          obscureText: _obscurePassword,
                          onSubmitted: (_) => _onLogin(),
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

                        const SizedBox(height: 22),

                        // ── Login Button ──────────────────────────────────
                        _LoginButton(onPressed: _onLogin),

                        const SizedBox(height: 16),

                        // ── Register Link ─────────────────────────────────
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'Don\'t have an account? ',
                              style: TextStyle(
                                fontSize: 13.5,
                                color: Color(0xFF64748B),
                              ),
                            ),
                            InkWell(
                              borderRadius: BorderRadius.circular(4),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  FadeScalePageRoute(
                                      page: const RegisterScreen(
                                          initialAccountType: 'personal')),
                                );
                              },
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 4),
                                child: Text(
                                  'Create Account',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        // ── Business Login Form ─────────────────────────────
                        Text(
                          'Business Account Login',
                          style: AppTextStyles.heading2.copyWith(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'B2B Wholesale rates, Bulk Ordering & GST billing',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: const Color(0xFF64748B),
                            fontSize: 13,
                          ),
                        ),

                        const SizedBox(height: 18),

                        const _FieldLabel(text: 'Business Email / Mobile Number'),
                        const SizedBox(height: 6),
                        _InputField(
                          controller: _bizIdentifierCtrl,
                          focusNode: _bizIdentifierFocus,
                          textInputAction: TextInputAction.next,
                          hint: 'business@freshies.com or +919876543220',
                          icon: Icons.business_center_rounded,
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) {
                            FocusScope.of(context)
                                .requestFocus(_bizPasswordFocus);
                          },
                        ),

                        const SizedBox(height: 14),

                        // ── Password & Forgot Password ────────────────────
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const _FieldLabel(text: 'Password'),
                            InkWell(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  FadeScalePageRoute(
                                    page: ForgotPasswordScreen(
                                      initialIdentifier:
                                          _bizIdentifierCtrl.text.trim(),
                                      isBusiness: true,
                                    ),
                                  ),
                                );
                              },
                              child: const Text(
                                'Forgot Password?',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        _InputField(
                          controller: _bizPasswordCtrl,
                          focusNode: _bizPasswordFocus,
                          textInputAction: TextInputAction.done,
                          hint: 'Enter your password',
                          icon: Icons.lock_outline_rounded,
                          obscureText: _obscurePassword,
                          onSubmitted: (_) => _onLogin(),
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

                        const SizedBox(height: 22),

                        // ── Business Login Button ───────────────────────────
                        _LoginButton(
                          onPressed: _onLogin,
                          label: 'Sign In',
                        ),

                        const SizedBox(height: 16),

                        // ── Register Business Link ──────────────────────────
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'Don\'t have an account? ',
                              style: TextStyle(
                                fontSize: 13.5,
                                color: Color(0xFF64748B),
                              ),
                            ),
                            InkWell(
                              borderRadius: BorderRadius.circular(4),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  FadeScalePageRoute(
                                    page: const RegisterScreen(
                                        initialAccountType: 'business'),
                                  ),
                                );
                              },
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 4),
                                child: Text(
                                  'Create Account',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 16),

                      // ── Terms Note ─────────────────────────────────────
                      const Center(
                        child: Text(
                          'By signing in, you agree to our Terms of Service & Privacy Policy',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF94A3B8),
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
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

// ─── Ball animation data ──────────────────────────────────────────────────────

class _LoginSpark {
  final double angle, distFrac, sizeFrac;
  final Color color;
  const _LoginSpark({
    required this.angle,
    required this.distFrac,
    required this.sizeFrac,
    required this.color,
  });
}

class _LoginHs {
  final double x, y, sx, sy;
  const _LoginHs(this.x, this.y, this.sx, this.sy);
}

TextPainter _makeLoginTp(String s, double fs) => TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontSize: fs)),
      textDirection: TextDirection.ltr,
    )..layout();

void _drawLoginEmoji(Canvas c, TextPainter tp, double x, double y, double sc,
    double rot, double op) {
  if (op <= 0) return;
  c.save();
  c.translate(x, y);
  c.rotate(rot);
  c.scale(sc);
  final off = Offset(-tp.width / 2, -tp.height / 2);
  if (op < 0.999) {
    c.saveLayer(
      Rect.fromLTWH(off.dx - 4, off.dy - 4, tp.width + 8, tp.height + 8),
      Paint()..color = Colors.white.withOpacity(op),
    );
    tp.paint(c, off);
    c.restore();
  } else {
    tp.paint(c, off);
  }
  c.restore();
}

// ─── Logo FX painter — ball drop → hop letters → celebrate ───────────────────

class _LogoLoginFxPainter extends CustomPainter {
  final double ms;
  final List<TextPainter> popTp;
  final List<_LoginSpark> sparks;

  const _LogoLoginFxPainter({
    required this.ms,
    required this.popTp,
    required this.sparks,
  });

  static _LoginHs _relax(Offset p, double u, double r) => _LoginHs(
      p.dx, p.dy + r * 0.35 * (1 - u), _lerp(1.35, 1, u), _lerp(0.7, 1, u));

  static _LoginHs _heroState(
      double tl, List<Offset> p, double w, double h, double r) {
    final f0 = Offset(p[0].dx - w * 0.06, -h * 0.55);

    // Ball falling to F
    if (tl < _fallMs) {
      final u = tl / _fallMs;
      return _LoginHs(
          _lerp(f0.dx, p[0].dx, u), _lerp(f0.dy, p[0].dy, u * u), 1, 1);
    }

    var t = tl - _fallMs;
    for (var k = 0; k < 5; k++) {
      // Relax on landing
      if (t < _relaxMs) return _relax(p[k], t / _relaxMs, r);
      t -= _relaxMs;
      // Hop to next letter
      if (t < _hopMs[k]) {
        final u = t / _hopMs[k];
        final s = math.sin(u * math.pi);
        return _LoginHs(
          _lerp(p[k].dx, p[k + 1].dx, u),
          _lerp(p[k].dy, p[k + 1].dy, u) - h * _hopH[k] * 4 * u * (1 - u),
          1 - 0.08 * s,
          1 + 0.12 * s,
        );
      }
      t -= _hopMs[k];
    }
    // Final relax on "i"
    if (t < _finalRelaxMs) return _relax(p[5], t / _finalRelaxMs, r);
    return _LoginHs(p[5].dx, p[5].dy, 1, 1);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, r = _ballR * w;
    final p = _pts.map((e) => Offset(e.dx * w, e.dy * h)).toList();

    // ── Hero ball ──────────────────────────────────────────────────────────
    final tl = ms - _heroAt;
    if (tl >= 0) {
      final s = _heroState(tl, p, w, h, r);
      final ballPaint = Paint()
        ..shader = ui.Gradient.radial(
          Offset(-0.3 * r, -0.4 * r),
          1.91 * r,
          const [Color(0xFFFFF9B0), Color(0xFFF7DC1C), Color(0xFFE0B800)],
          const [0.0, 0.55, 1.0],
        );
      final fade = (tl / 120).clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(s.x, s.y);
      canvas.scale(s.sx, s.sy);
      if (fade < 1) {
        canvas.saveLayer(
          Rect.fromCircle(center: Offset.zero, radius: r + 2),
          Paint()..color = Colors.white.withOpacity(fade),
        );
        canvas.drawCircle(Offset.zero, r, ballPaint);
        canvas.restore();
      } else {
        canvas.drawCircle(Offset.zero, r, ballPaint);
      }
      canvas.restore();
    }

    // ── Grocery pop-outs on each letter the ball lands on ──────────────────
    if (popTp.length == 5) {
      for (var k = 0; k < 5; k++) {
        final pr = (ms - _heroAt - _landAt[k]) / 1100;
        if (pr <= 0 || pr >= 1) continue;
        final pe = Curves.easeOut.transform(pr);
        final sg = k.isOdd ? 1.0 : -1.0;
        final a = p[k];
        double x, y, sc, rot, op;
        if (pe < 0.5) {
          final u = pe / 0.5;
          x = a.dx + sg * w * 0.03 * u;
          y = a.dy - h * 0.22 * u;
          sc = _lerp(0.2, 1.2, u);
          rot = sg * 20 * u;
          op = u;
        } else {
          final u = (pe - 0.5) / 0.5;
          x = _lerp(a.dx + sg * w * 0.03, a.dx + sg * w * 0.05, u);
          y = _lerp(a.dy - h * 0.22, a.dy - h * 0.12, u);
          sc = _lerp(1.2, 0.8, u);
          rot = _lerp(sg * 20, sg * 40, u);
          op = 1 - u;
        }
        _drawLoginEmoji(canvas, popTp[k], x, y, sc, rot * math.pi / 180, op);
      }
    }

    // ── Celebration on the "i": rings + sparkles ───────────────────────────
    final tc = ms - _celebrateAt;
    if (tc > 0) {
      final d = p[5];

      // Two expanding rings
      for (var i = 0; i < 2; i++) {
        final pr = (tc - i * 200) / 900;
        if (pr <= 0 || pr >= 1) continue;
        final pe = Curves.easeOut.transform(pr);
        final sc = _lerp(1, 5, pe);
        canvas.drawCircle(
          d,
          (r - 1) * sc,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * sc
            ..color = const Color(0xFFF5D90A).withOpacity(_lerp(0.9, 0.0, pe)),
        );
      }

      // Sparkle burst
      final pr = tc / 800;
      if (pr < 1) {
        final pe = const Cubic(0.2, 0.8, 0.3, 1.0).transform(pr);
        for (final sp in sparks) {
          final dist = w * sp.distFrac * pe;
          final pos = d + Offset(math.cos(sp.angle), math.sin(sp.angle)) * dist;
          canvas.drawCircle(
            pos,
            r * sp.sizeFrac / 2 * _lerp(1, 0.2, pe),
            Paint()..color = sp.color.withOpacity(1 - pe),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LogoLoginFxPainter old) =>
      old.ms != ms || old.popTp != popTp;
}

// ─── Small UI helpers ─────────────────────────────────────────────────────────

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel({required this.text});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTextStyles.bodySmall.copyWith(
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
        fontSize: 13,
      ),
    );
  }
}

class _InputField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool obscureText;
  final Widget? suffixIcon;
  final ValueChanged<String>? onChanged;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  const _InputField({
    required this.controller,
    required this.hint,
    required this.icon,
    this.obscureText = false,
    this.suffixIcon,
    this.onChanged,
    this.focusNode,
    this.textInputAction,
    this.onSubmitted,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      obscureText: obscureText,
      onChanged: onChanged,
      style: const TextStyle(
        fontSize: 14.5,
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
        prefixIcon: Icon(icon, color: const Color(0xFF64748B), size: 20),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding:
            const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(5),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0), width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(5),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
        ),
        isDense: true,
      ),
    );
  }
}

// ─── Login Button ─────────────────────────────────────────────────────────────

class _LoginButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String label;

  const _LoginButton({
    required this.onPressed,
    this.label = 'Sign In',
  });

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthState>(
      builder: (_, authState) {
        final isLoading = authState is AuthLoading;
        return SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: isLoading ? null : onPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5)),
            ),
            child: isLoading
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Signing In...',
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Colors.white),
                      ),
                    ],
                  )
                : Text(
                    label,
                    style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                        color: Colors.white),
                  ),
          ),
        );
      },
    );
  }
}

// ─── End of login_screen.dart ────────────────────────────────────────────────
