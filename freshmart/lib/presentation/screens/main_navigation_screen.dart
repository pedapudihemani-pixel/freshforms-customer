import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../blocs/auth/auth_bloc.dart';
import '../../blocs/auth/auth_state.dart';
import '../../blocs/cart/cart_bloc.dart';
import '../../blocs/cart/cart_state.dart';
import '../../blocs/order/order_bloc.dart';
import '../../blocs/order/order_event.dart';
import '../../core/services/firebase_notification_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/app_navigation.dart';
import '../../core/utils/page_transitions.dart';
import '../widgets/auth/login_prompt_sheet.dart';
import '../widgets/floating_cart_bar.dart';
import '../widgets/profile_drawer.dart';
import 'cart/cart_screen.dart';
import 'category/categories_screen.dart';
import 'home/home_screen.dart';
import 'order/my_orders_screen.dart';

// ─── Nav item model ───────────────────────────────────────────────────────────

class _CurvedNavItem {
  final IconData activeIcon;
  final IconData inactiveIcon;
  final String label;

  const _CurvedNavItem({
    required this.activeIcon,
    required this.inactiveIcon,
    required this.label,
  });
}

const _kCurvedNavItems = [
  _CurvedNavItem(
    activeIcon: Icons.home_rounded,
    inactiveIcon: Icons.home_outlined,
    label: 'Home',
  ),
  _CurvedNavItem(
    activeIcon: Icons.grid_view_rounded,
    inactiveIcon: Icons.grid_view_outlined,
    label: 'Categories',
  ),
  _CurvedNavItem(
    activeIcon: Icons.receipt_long_rounded,
    inactiveIcon: Icons.receipt_long_outlined,
    label: 'Orders',
  ),
  _CurvedNavItem(
    activeIcon: Icons.shopping_bag_rounded,
    inactiveIcon: Icons.shopping_bag_outlined,
    label: 'Cart',
  ),
];

// ─── Main Navigation Screen ───────────────────────────────────────────────────

class MainNavigationScreen extends StatefulWidget {
  final int initialIndex;
  const MainNavigationScreen({super.key, this.initialIndex = 0});

  /// The dashboard instance currently alive in the navigation stack (if any).
  static _MainNavigationScreenState? _active;

  /// `true` while the dashboard is part of the navigation stack (it is not
  /// after a logout / session expiry, which leaves only the Login screen).
  static bool get isActive => _active != null;

  static bool _isMainRoute(Route<dynamic> route) =>
      AppNav.metaOf(route)?.pageType == MainNavigationScreen;

  /// Returns to the dashboard's Home tab, discarding every screen pushed on
  /// top of it (cart, checkout, order success, …). Rebuilds the dashboard only
  /// when it is no longer in the stack.
  static void goHome(BuildContext context) {
    final nav = Navigator.of(context);
    final active = _active;
    if (active != null) {
      nav.popUntil((route) => _isMainRoute(route) || route.isFirst);
      active._selectScreen(0);
    } else {
      nav.pushAndRemoveUntil(
        FadeScalePageRoute(page: const MainNavigationScreen(initialIndex: 0)),
        (route) => false,
      );
    }
  }

  /// Opens [route] directly above the dashboard (Home tab) and removes every
  /// screen in between, so pressing back from [route] lands on the dashboard.
  static void openOverDashboard<T extends Object?>(
    BuildContext context,
    Route<T> route,
  ) {
    final nav = Navigator.of(context);
    final active = _active;
    if (active != null) {
      active._selectScreen(0);
      nav.pushAndRemoveUntil<T>(
        route,
        (r) => _isMainRoute(r) || r.isFirst,
      );
    } else {
      nav.pushAndRemoveUntil(
        FadeScalePageRoute(page: const MainNavigationScreen(initialIndex: 0)),
        (r) => false,
      );
      nav.push<T>(route);
    }
  }

  static bool _authNavPending = false;

  /// Called once the user is authenticated from Login / Register / Forgot
  /// password. Removes all auth screens from the back stack: when the
  /// dashboard is still underneath the user simply returns to where they
  /// were, otherwise a fresh dashboard becomes the root.
  ///
  /// Idempotent within a frame – several auth screens listen to the same
  /// auth state and each calls this.
  static void completeAuth(BuildContext context) {
    if (_authNavPending) return;
    _authNavPending = true;
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _authNavPending = false);

    final nav = Navigator.of(context);
    if (_active != null) {
      nav.popUntil((route) => AppNav.metaOf(route)?.isAuthFlow != true);
    } else {
      nav.pushAndRemoveUntil(
        FadeScalePageRoute(page: const MainNavigationScreen(initialIndex: 0)),
        (route) => false,
      );
    }
  }

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with SingleTickerProviderStateMixin {
  late int _currentIndex;
  final ExitGuard _exitGuard = ExitGuard();

  // Animation controller for the gliding notch position
  late final AnimationController _notchController;
  late Animation<double> _notchAnimation;
  double _prevIndex = 0.0;

  final List<Widget> _screens = const [
    HomeScreen(),
    CategoriesScreen(),
    MyOrdersScreen(isRootTab: true),
    CartScreen(isRootTab: true),
  ];

  @override
  void initState() {
    super.initState();
    MainNavigationScreen._active = this;
    _currentIndex = widget.initialIndex.clamp(0, 3);
    _prevIndex = _currentIndex.toDouble();

    _notchController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _notchAnimation = Tween<double>(begin: _prevIndex, end: _prevIndex).animate(
      CurvedAnimation(parent: _notchController, curve: Curves.easeInOutCubic),
    );

    // Dashboard is visible → pending push-notification taps may navigate now.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FirebaseNotificationService.instance.markAppShellReady();
    });
  }

  @override
  void dispose() {
    if (identical(MainNavigationScreen._active, this)) {
      MainNavigationScreen._active = null;
    }
    _notchController.dispose();
    super.dispose();
  }

  /// Android system back on the dashboard:
  ///  1. close an open drawer,
  ///  2. return from Categories / Orders / Cart to the Home tab,
  ///  3. on Home require a second press within 2 s to exit.
  void _handleBack() {
    // An open Drawer registers a local-history entry on this route; popping
    // removes it (closing the drawer) without leaving the dashboard.
    final route = ModalRoute.of(context);
    if (route != null && route.willHandlePopInternally) {
      Navigator.of(context).pop();
      return;
    }
    if (_currentIndex != 0) {
      _selectScreen(0);
      return;
    }
    if (_exitGuard.confirmExit(context)) {
      ExitGuard.exitApp();
    }
  }

  void _selectScreen(int newIndex) {
    if (newIndex == _currentIndex) return;

    // Auth guard for Cart tab (index 3)
    if (newIndex == 3) {
      final authState = context.read<AuthBloc>().state;
      if (authState is! AuthenticatedState) {
        showLoginRequiredSheet(
          context,
          title: 'Please sign in to continue',
          subtitle: 'Sign in to explore fresh products.',
        );
        return;
      }
    }

    if (newIndex == 2) {
      context.read<OrderBloc>().add(LoadOrdersEvent());
    }

    HapticFeedback.lightImpact();

    _notchAnimation = Tween<double>(
      begin: _currentIndex.toDouble(),
      end: newIndex.toDouble(),
    ).animate(
      CurvedAnimation(parent: _notchController, curve: Curves.easeInOutCubic),
    );

    _notchController.forward(from: 0.0);

    setState(() {
      _currentIndex = newIndex;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        drawer: const ProfileDrawer(),
        body: Stack(
          children: [
            IndexedStack(
              index: _currentIndex,
              children: _screens,
            ),
            if (_currentIndex != 3)
              const Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: FloatingCartBar(),
              ),
          ],
        ),
        bottomNavigationBar: AnimatedBuilder(
          animation: _notchAnimation,
          builder: (context, _) {
            return _CurvedBottomNav(
              activeIndex: _currentIndex,
              animatedIndex: _notchAnimation.value,
              onTap: _selectScreen,
            );
          },
        ),
      ),
    );
  }
}

// ─── Curved Bottom Navigation Bar ─────────────────────────────────────────────

class _CurvedBottomNav extends StatelessWidget {
  final int activeIndex;
  final double animatedIndex;
  final ValueChanged<int> onTap;

  const _CurvedBottomNav({
    required this.activeIndex,
    required this.animatedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final totalBarHeight = 64.0 + bottomPadding;

    return BlocBuilder<CartBloc, CartState>(
      builder: (context, cartState) {
        final cartCount = cartState.totalItemCount;

        return SizedBox(
          height: totalBarHeight + 16, // Extra headroom for the floating circle
          child: LayoutBuilder(
            builder: (context, constraints) {
              final totalWidth = constraints.maxWidth;
              final itemWidth = totalWidth / 4;
              final circleCenterX = (animatedIndex + 0.5) * itemWidth;

              return Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomCenter,
                children: [
                  // ─── Curved White Bar with Scoop Notch ──────────────────────
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: CustomPaint(
                      painter: _CurvedNotchPainter(
                        notchCenterX: circleCenterX,
                        barHeight: totalBarHeight,
                      ),
                      child: SizedBox(
                        height: totalBarHeight,
                        child: SafeArea(
                          top: false,
                          child: SizedBox(
                            height: 64,
                            child: Row(
                              children: List.generate(4, (index) {
                                final item = _kCurvedNavItems[index];
                                final isSelected = activeIndex == index;

                                return Expanded(
                                  child: GestureDetector(
                                    onTap: () => onTap(index),
                                    behavior: HitTestBehavior.opaque,
                                    child: Center(
                                      child: isSelected
                                          ? Padding(
                                              padding: const EdgeInsets.only(top: 30, bottom: 2),
                                              child: Text(
                                                item.label,
                                                style: const TextStyle(
                                                  fontFamily: 'Manrope',
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: AppColors.primary,
                                                ),
                                              ),
                                            )
                                          : Column(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Stack(
                                                  clipBehavior: Clip.none,
                                                  children: [
                                                    Icon(
                                                      item.inactiveIcon,
                                                      size: 22,
                                                      color: const Color(0xFF64748B),
                                                    ),
                                                    // Inactive Cart count badge
                                                    if (index == 3 && cartCount > 0)
                                                      Positioned(
                                                        right: -5,
                                                        top: -3,
                                                        child: Container(
                                                          padding: const EdgeInsets.all(2.5),
                                                          decoration: BoxDecoration(
                                                            color: AppColors.error,
                                                            shape: BoxShape.circle,
                                                            border: Border.all(
                                                              color: Colors.white,
                                                              width: 1.2,
                                                            ),
                                                          ),
                                                          constraints: const BoxConstraints(
                                                            minWidth: 14,
                                                            minHeight: 14,
                                                          ),
                                                          child: Text(
                                                            '$cartCount',
                                                            style: const TextStyle(
                                                              color: Colors.white,
                                                              fontSize: 7.5,
                                                              fontWeight: FontWeight.w900,
                                                            ),
                                                            textAlign: TextAlign.center,
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  item.label,
                                                  style: const TextStyle(
                                                    fontFamily: 'Manrope',
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w600,
                                                    color: Color(0xFF64748B),
                                                  ),
                                                ),
                                              ],
                                            ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // ─── Elevated Circular Floating Button ──────────────────────
                  Positioned(
                    bottom: totalBarHeight - 24, // Sits in the scooped notch
                    left: circleCenterX - 27,
                    child: GestureDetector(
                      onTap: () => onTap(activeIndex),
                      child: Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFF1F5F9),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                            BoxShadow(
                              color: AppColors.primary.withOpacity(0.20),
                              blurRadius: 14,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            Icon(
                              _kCurvedNavItems[activeIndex].activeIcon,
                              color: AppColors.primary,
                              size: 26,
                            ),
                            // Active Cart count badge
                            if (activeIndex == 3 && cartCount > 0)
                              Positioned(
                                right: 0,
                                top: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    color: AppColors.error,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 1.5,
                                    ),
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 16,
                                    minHeight: 16,
                                  ),
                                  child: Text(
                                    '$cartCount',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 8,
                                      fontWeight: FontWeight.w900,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

// ─── Smooth Curved Scoop Notch Custom Painter ─────────────────────────────────

class _CurvedNotchPainter extends CustomPainter {
  final double notchCenterX;
  final double barHeight;

  _CurvedNotchPainter({
    required this.notchCenterX,
    required this.barHeight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const notchRadius = 32.0;
    const depth = 28.0;
    final cx = notchCenterX;

    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.06)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);

    final path = Path();

    // Start at top-left
    path.moveTo(0, 0);

    // Left line to notch start
    final leftStart = cx - notchRadius - 16;
    path.lineTo(leftStart, 0);

    // Smooth cubic bezier down into the notch
    path.cubicTo(
      cx - notchRadius - 6,
      0,
      cx - notchRadius,
      depth * 0.65,
      cx - notchRadius * 0.5,
      depth,
    );

    // Notch basin bottom arc
    path.cubicTo(
      cx - notchRadius * 0.25,
      depth * 1.08,
      cx + notchRadius * 0.25,
      depth * 1.08,
      cx + notchRadius * 0.5,
      depth,
    );

    // Smooth cubic bezier back up to the bar
    path.cubicTo(
      cx + notchRadius,
      depth * 0.65,
      cx + notchRadius + 6,
      0,
      cx + notchRadius + 16,
      0,
    );

    // Right line to top-right
    path.lineTo(size.width, 0);
    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();

    // Draw soft shadow first, then solid white body
    canvas.drawPath(path, shadowPaint);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CurvedNotchPainter oldDelegate) {
    return oldDelegate.notchCenterX != notchCenterX ||
        oldDelegate.barHeight != barHeight;
  }
}
