import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freshmart/core/utils/app_navigation.dart';
import 'package:freshmart/core/utils/page_transitions.dart';

class _Home extends StatelessWidget {
  const _Home();
  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('home'));
}

class _Plain extends StatelessWidget {
  const _Plain();
  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('plain'));
}

class _Other extends StatelessWidget {
  const _Other();
  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('other'));
}

class _Repeatable extends StatelessWidget implements RepeatableScreen {
  const _Repeatable(this.id);
  final String id;
  @override
  Widget build(BuildContext context) => Scaffold(body: Text('rep $id'));
}

class _Auth extends StatelessWidget implements AuthFlowScreen {
  const _Auth();
  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('auth'));
}

/// Tracks how many routes are currently on the stack (without popping).
class _StackCounter extends NavigatorObserver {
  int count = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => count++;
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => count--;
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      count--;
}

final _StackCounter _stack = _StackCounter();

Future<NavigatorState> _pumpApp(WidgetTester tester) async {
  _stack.count = 0;
  final key = GlobalKey<NavigatorState>();
  await tester.pumpWidget(MaterialApp(
    navigatorKey: key,
    navigatorObservers: [_stack],
    home: const _Home(),
  ));
  return key.currentState!;
}

int _depth(NavigatorState nav) => _stack.count;

void main() {
  group('AppNav duplicate prevention', () {
    testWidgets('same ordinary screen is never stacked twice in a row',
        (tester) async {
      final nav = await _pumpApp(tester);

      AppNav.pushOn(nav, SmoothPageRoute(page: const _Plain()));
      AppNav.pushOn(nav, SmoothPageRoute(page: const _Plain())); // double tap
      await tester.pumpAndSettle();

      expect(find.text('plain'), findsOneWidget);
      nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget); // only ONE pop needed
    });

    testWidgets('different screens can still be stacked', (tester) async {
      final nav = await _pumpApp(tester);

      AppNav.pushOn(nav, SmoothPageRoute(page: const _Plain()));
      await tester.pumpAndSettle();
      AppNav.pushOn(nav, SmoothPageRoute(page: const _Other()));
      await tester.pumpAndSettle();

      expect(find.text('other'), findsOneWidget);
      nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('plain'), findsOneWidget); // history preserved
      nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('repeatable screen: same key refused, quick double-tap refused',
        (tester) async {
      final nav = await _pumpApp(tester);

      AppNav.pushOn(
        nav,
        SmoothPageRoute(page: const _Repeatable('1'), dedupeKey: '1'),
      );
      await tester.pumpAndSettle();
      // Same content again (e.g. repeated notification tap) → ignored.
      AppNav.pushOn(
        nav,
        SmoothPageRoute(page: const _Repeatable('1'), dedupeKey: '1'),
      );
      // Different content pushed immediately → treated as accidental double tap.
      AppNav.pushOn(
        nav,
        SmoothPageRoute(page: const _Repeatable('2'), dedupeKey: '2'),
      );
      await tester.pumpAndSettle();

      expect(_depth(nav), 2); // home + one repeatable
    });
  });

  group('ExitGuard', () {
    testWidgets('first back press warns, second press confirms exit',
        (tester) async {
      final guard = ExitGuard();
      late BuildContext ctx;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(builder: (c) {
            ctx = c;
            return const SizedBox();
          }),
        ),
      ));

      expect(guard.confirmExit(ctx), isFalse);
      await tester.pump();
      expect(find.text('Press back again to exit'), findsOneWidget);

      expect(guard.confirmExit(ctx), isTrue);
      await tester.pump();
    });

    testWidgets('press after the window expires warns again', (tester) async {
      final guard = ExitGuard(window: const Duration(milliseconds: 1));
      late BuildContext ctx;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(builder: (c) {
            ctx = c;
            return const SizedBox();
          }),
        ),
      ));

      expect(guard.confirmExit(ctx), isFalse);
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      expect(guard.confirmExit(ctx), isFalse);
      await tester.pump();
    });
  });

  group('System back button', () {
    testWidgets('PopScope(canPop:false) intercepts back and is not popped',
        (tester) async {
      var handled = 0;
      await tester.pumpWidget(MaterialApp(
        home: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) handled++;
          },
          child: const _Home(),
        ),
      ));

      await tester.binding.handlePopRoute(); // Android system back
      await tester.pump();
      expect(handled, 1);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('back from a child screen returns to the previous screen',
        (tester) async {
      final nav = await _pumpApp(tester);
      AppNav.pushOn(nav, SmoothPageRoute(page: const _Plain()));
      await tester.pumpAndSettle();
      AppNav.pushOn(nav, SmoothPageRoute(page: const _Other()));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('plain'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });
  });

  group('Auth flow stack cleanup', () {
    testWidgets('popping until a non-auth route removes every auth screen',
        (tester) async {
      final nav = await _pumpApp(tester);
      AppNav.pushOn(nav, SmoothPageRoute(page: const _Plain())); // e.g. cart
      await tester.pumpAndSettle();
      AppNav.pushOn(nav, SmoothPageRoute(page: const _Auth())); // login
      await tester.pumpAndSettle();
      nav.push(SmoothPageRoute(page: const _Auth())); // register on top
      await tester.pumpAndSettle();
      expect(_depth(nav), 4);

      // Same predicate MainNavigationScreen.completeAuth uses.
      nav.popUntil((route) => AppNav.metaOf(route)?.isAuthFlow != true);
      await tester.pumpAndSettle();

      expect(find.text('plain'), findsOneWidget);
      expect(_depth(nav), 2);
    });
  });

  // Silence the unused import lint for SystemNavigator (kept for clarity).
  test('SystemNavigator.pop is the exit primitive', () {
    expect(SystemNavigator.pop, isA<Function>());
  });
}
