import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freshmart/blocs/address/address_bloc.dart';
import 'package:freshmart/blocs/auth/auth_bloc.dart';
import 'package:freshmart/blocs/cart/cart_bloc.dart';
import 'package:freshmart/blocs/notification/notification_bloc.dart';
import 'package:freshmart/blocs/order/order_bloc.dart';
import 'package:freshmart/blocs/product/product_bloc.dart';
import 'package:freshmart/core/utils/app_navigation.dart';
import 'package:freshmart/core/utils/page_transitions.dart';
import 'package:freshmart/presentation/screens/main_navigation_screen.dart';

class _Child extends StatelessWidget {
  const _Child();
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Text('child-screen')));
}

const _hint = 'Press back again to exit';

Future<GlobalKey<NavigatorState>> _pumpDashboard(WidgetTester tester) async {
  final navKey = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>(create: (_) => AuthBloc()),
        BlocProvider<ProductBloc>(create: (_) => ProductBloc()),
        BlocProvider<CartBloc>(create: (_) => CartBloc()),
        BlocProvider<AddressBloc>(create: (_) => AddressBloc()),
        BlocProvider<OrderBloc>(create: (_) => OrderBloc()),
        BlocProvider<NotificationBloc>(create: (_) => NotificationBloc()),
      ],
      child: MaterialApp(
        navigatorKey: navKey,
        home: const MainNavigationScreen(),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  return navKey;
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute(); // Android system back button
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 3));
}

void main() {
  late int exitCalls;

  setUp(() {
    exitCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') exitCalls++;
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('Dashboard: 1st back warns, 2nd back (within 2s) exits',
      (tester) async {
    await _pumpDashboard(tester);

    await _back(tester);
    expect(find.text(_hint), findsOneWidget);
    expect(exitCalls, 0, reason: 'first back must NOT close the app');

    await _back(tester);
    expect(exitCalls, 1, reason: 'second back within 2s closes the app');

    await _disposeApp(tester);
  });

  testWidgets('Dashboard: back from another tab goes to Home, not exit',
      (tester) async {
    await _pumpDashboard(tester);

    await tester.tap(find.text('Categories').last);
    await tester.pump(const Duration(milliseconds: 400));

    await _back(tester); // Categories → Home
    expect(find.text(_hint), findsNothing,
        reason: 'back on a non-home tab only switches to Home');
    expect(exitCalls, 0);

    await _back(tester); // now on Home → warning
    expect(find.text(_hint), findsOneWidget);
    expect(exitCalls, 0);

    await _disposeApp(tester);
  });

  testWidgets('Child screen: back pops it and the exit hint is NOT shown',
      (tester) async {
    final navKey = await _pumpDashboard(tester);

    AppNav.pushOn(navKey.currentState!, SmoothPageRoute(page: const _Child()));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('child-screen'), findsOneWidget);

    await _back(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('child-screen'), findsNothing);
    expect(find.text(_hint), findsNothing,
        reason: 'exit behaviour belongs to the Dashboard only');
    expect(exitCalls, 0);

    await _disposeApp(tester);
  });

  testWidgets('Dashboard: back closes an open drawer first', (tester) async {
    await _pumpDashboard(tester);

    final scaffold = tester.state<ScaffoldState>(find.byType(Scaffold).first);
    scaffold.openDrawer();
    await tester.pump(const Duration(milliseconds: 400));
    expect(scaffold.isDrawerOpen, isTrue);

    await _back(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect(scaffold.isDrawerOpen, isFalse);
    expect(find.text(_hint), findsNothing);
    expect(exitCalls, 0);

    await _disposeApp(tester);
  });
}
