import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Route metadata
// Every route created by the transition classes below carries a [RouteMeta]
// (in `RouteSettings.arguments`) so navigation helpers can recognise which
// screen a route shows without importing the screens themselves.
// ─────────────────────────────────────────────────────────────────────────────

/// Marker for screens that may legitimately be stacked on top of themselves
/// (e.g. product details → another product). Without this marker a screen can
/// never be pushed twice in a row.
abstract interface class RepeatableScreen {}

/// Marker for the Login / Register / Forgot-password screens. After a
/// successful sign-in all of them are removed from the back stack.
abstract interface class AuthFlowScreen {}

@immutable
class RouteMeta {
  const RouteMeta({
    required this.pageType,
    this.allowRepeat = false,
    this.isAuthFlow = false,
    this.key,
  });

  final Type pageType;
  final bool allowRepeat;
  final bool isAuthFlow;

  /// Optional identity of a parameterised screen (e.g. an order id) used to
  /// refuse pushing the very same content twice.
  final Object? key;
}

RouteSettings _settingsFor(Widget page, Object? dedupeKey) => RouteSettings(
      name: page.runtimeType.toString(),
      arguments: RouteMeta(
        pageType: page.runtimeType,
        allowRepeat: page is RepeatableScreen,
        isAuthFlow: page is AuthFlowScreen,
        key: dedupeKey,
      ),
    );

// ─────────────────────────────────────────────────────────────────────────────
// SmoothPageRoute — Shared X-Axis slide (Swiggy forward navigation)
// Right → Left with MD3 easing curve, simultaneous fade+slide
// ─────────────────────────────────────────────────────────────────────────────

class SmoothPageRoute<T> extends PageRouteBuilder<T> {
  final Widget page;
  final Duration duration;

  SmoothPageRoute({
    required this.page,
    this.duration = const Duration(milliseconds: 280),
    Object? dedupeKey,
  }) : super(
          settings: _settingsFor(page, dedupeKey),
          pageBuilder: (context, animation, secondaryAnimation) => page,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.08, 0),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
          transitionDuration: duration,
          reverseTransitionDuration: duration,
        );
}

// ─────────────────────────────────────────────────────────────────────────────
// FadeScalePageRoute — Fade + scale pop-in for modals/dialog-style screens
// ─────────────────────────────────────────────────────────────────────────────

class FadeScalePageRoute<T> extends PageRouteBuilder<T> {
  final Widget page;

  FadeScalePageRoute({required this.page, Object? dedupeKey})
      : super(
          settings: _settingsFor(page, dedupeKey),
          pageBuilder: (c, a, s) => page,
          transitionsBuilder: (c, a, s, ch) {
            final curve = Curves.easeOutCubic;
            final scale = Tween<double>(begin: 0.94, end: 1.0).animate(
              CurvedAnimation(parent: a, curve: curve),
            );
            return FadeTransition(
              opacity: CurvedAnimation(parent: a, curve: curve),
              child: ScaleTransition(scale: scale, child: ch),
            );
          },
          transitionDuration: const Duration(milliseconds: 300),
          barrierDismissible: false,
          opaque: true,
        );
}

// ─────────────────────────────────────────────────────────────────────────────
// SmoothFadeRoute — Minimal fade (Hero transition screens: Product Details)
// Lightweight to let Hero animations do the heavy lifting
// ─────────────────────────────────────────────────────────────────────────────

class SmoothFadeRoute<T> extends PageRouteBuilder<T> {
  final Widget page;

  SmoothFadeRoute({required this.page})
      : super(
          settings: _settingsFor(page, null),
          pageBuilder: (context, animation, secondaryAnimation) => page,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: const Cubic(0.2, 0, 0, 1),
              ),
              child: child,
            );
          },
          transitionDuration: const Duration(milliseconds: 260),
          reverseTransitionDuration: const Duration(milliseconds: 220),
        );
}
