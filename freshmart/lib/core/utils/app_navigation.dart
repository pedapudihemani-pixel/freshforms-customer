import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_ui.dart';
import 'page_transitions.dart';

/// Thin helpers on top of the app's existing imperative [Navigator] usage.
///
/// * [push] / [pushOn] refuse to stack the same screen twice in a row (rapid
///   double-taps, repeated notification taps, …).
/// * [ExitGuard] implements the "press back again to exit" behaviour used on
///   the Dashboard and on a root-level Login screen.
class AppNav {
  AppNav._();

  static final Map<Type, DateTime> _lastPush = <Type, DateTime>{};

  /// Rapid repeated pushes of a [RepeatableScreen] inside this window are
  /// treated as an accidental double-tap.
  static const Duration _repeatWindow = Duration(milliseconds: 700);

  /// Pushes [route] unless the same screen is already on top of the stack.
  static Future<T?> push<T extends Object?>(
    BuildContext context,
    Route<T> route,
  ) =>
      pushOn(Navigator.of(context), route);

  /// Same as [push] for code that only has a [NavigatorState] (e.g. push
  /// notification taps handled outside the widget tree).
  static Future<T?> pushOn<T extends Object?>(
    NavigatorState nav,
    Route<T> route,
  ) {
    final meta = metaOf(route);
    if (meta != null && _isDuplicate(nav, meta)) {
      return Future<T?>.value(null);
    }
    if (meta != null) _lastPush[meta.pageType] = DateTime.now();
    return nav.push<T>(route);
  }

  /// The [RouteMeta] of [route], when it was created by the app's route
  /// classes.
  static RouteMeta? metaOf(Route<dynamic>? route) {
    final args = route?.settings.arguments;
    return args is RouteMeta ? args : null;
  }

  /// The route currently on top of [nav] (without popping anything).
  static Route<dynamic>? topRoute(NavigatorState nav) {
    Route<dynamic>? top;
    nav.popUntil((route) {
      top = route;
      return true;
    });
    return top;
  }

  static bool _isDuplicate(NavigatorState nav, RouteMeta incoming) {
    final top = metaOf(topRoute(nav));
    if (top == null || top.pageType != incoming.pageType) return false;

    // Ordinary screens can never be stacked on themselves.
    if (!incoming.allowRepeat) return true;

    // Parameterised screens: refuse identical content, or an accidental
    // double-tap pushed within a few hundred milliseconds.
    if (incoming.key != null && incoming.key == top.key) return true;
    final last = _lastPush[incoming.pageType];
    return last != null && DateTime.now().difference(last) < _repeatWindow;
  }
}

/// "Press back again to exit" helper.
///
/// ```dart
/// if (_exitGuard.confirmExit(context)) SystemNavigator.pop();
/// ```
class ExitGuard {
  ExitGuard({this.window = const Duration(seconds: 2)});

  final Duration window;
  DateTime? _lastBackPress;

  /// Returns `true` when this is the second back press inside [window] (the
  /// app should exit now). Otherwise shows the hint and returns `false`.
  bool confirmExit(BuildContext context) {
    final now = DateTime.now();
    final last = _lastBackPress;
    if (last != null && now.difference(last) < window) {
      _lastBackPress = null;
      ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
      return true;
    }
    _lastBackPress = now;
    AppSnackBar.show(
      context,
      message: 'Press back again to exit',
      duration: window,
    );
    return false;
  }

  /// Closes the app (second back press confirmed).
  static Future<void> exitApp() => SystemNavigator.pop();
}
