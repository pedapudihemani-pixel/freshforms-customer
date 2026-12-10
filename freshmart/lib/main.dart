import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_maps_flutter_android/google_maps_flutter_android.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'blocs/address/address_bloc.dart';
import 'blocs/address/address_event.dart';
import 'blocs/address/address_state.dart';
import 'blocs/auth/auth_bloc.dart';
import 'blocs/auth/auth_event.dart';
import 'blocs/auth/auth_state.dart';
import 'blocs/cart/cart_bloc.dart';
import 'blocs/cart/cart_event.dart';
import 'blocs/cart/cart_state.dart';
import 'blocs/notification/notification_bloc.dart';
import 'blocs/notification/notification_event.dart';
import 'blocs/notification/notification_state.dart';
import 'blocs/order/order_bloc.dart';
import 'blocs/order/order_event.dart';
import 'blocs/order/order_state.dart';
import 'blocs/product/product_bloc.dart';
import 'blocs/product/product_event.dart';
import 'blocs/product/product_state.dart';
import 'core/constants/app_constants.dart';
import 'core/services/firebase_notification_service.dart';
import 'core/services/google_maps_service.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/app_navigation.dart';
import 'core/utils/app_ui.dart';
import 'core/utils/currency_formatter.dart';
import 'core/utils/page_transitions.dart';
import 'data/models/product_model.dart';
import 'data/repositories/order_repository.dart';
import 'data/repositories/store_settings_repository.dart';
import 'presentation/screens/auth/login_screen.dart';
import 'presentation/screens/notifications/notifications_screen.dart';
import 'presentation/screens/order/chat/order_chat_screen.dart';
import 'presentation/screens/order/track_order_screen.dart';
import 'presentation/screens/splash/splash_screen.dart';

/// Used to navigate from outside the widget tree (e.g. session expiry / push tap).
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  // Google Maps (Android): use Hybrid Composition + the latest renderer.
  // The default TextureView mode renders a blank map on some devices
  // (notably Samsung/Impeller).
  final mapsImpl = GoogleMapsFlutterPlatform.instance;
  if (mapsImpl is GoogleMapsFlutterAndroid) {
    mapsImpl.useAndroidViewSurface = true;
    unawaited(
      mapsImpl
          .initializeWithRenderer(AndroidMapRenderer.latest)
          .catchError((_) => AndroidMapRenderer.platformDefault),
    );
  }
  // Decide early whether Google base tiles are available (else use OSM).
  unawaited(GoogleMapsService.instance.shouldUseOsmFallback());

  // Initialize Firebase Core & Cloud Messaging (non-blocking if offline).
  unawaited(FirebaseNotificationService.instance.initialize());

  // Delivery charge / free-delivery threshold / tax rate (non-blocking).
  StoreSettingsRepository.instance.load();

  runApp(const FreshiesFarmsApp());
}

/// Finds a catalog product by id (used to enrich cart / order items).
ProductModel? _catalogProduct(BuildContext context, String productId) {
  final state = context.read<ProductBloc>().state;
  if (state is! ProductLoaded) return null;
  final match = state.allProducts.where((p) => p.id == productId);
  return match.isNotEmpty ? match.first : null;
}

class FreshiesFarmsApp extends StatefulWidget {
  const FreshiesFarmsApp({super.key});

  @override
  State<FreshiesFarmsApp> createState() => _FreshiesFarmsAppState();
}

class _FreshiesFarmsAppState extends State<FreshiesFarmsApp> {
  StreamSubscription? _fcmForegroundSub;
  StreamSubscription? _fcmTapSub;

  @override
  void initState() {
    super.initState();

    // A push arrived while the app is open. It is shown as a system
    // notification by FirebaseNotificationService (no duplicate SnackBar);
    // here we only refresh the live order it refers to.
    _fcmForegroundSub =
        FirebaseNotificationService.instance.onForegroundMessage.listen((msg) {
      final ctx = appNavigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      final orderId =
          (msg.data['orderId'] ?? msg.data['orderNumber'] ?? '').toString();
      if (orderId.isNotEmpty) {
        try {
          ctx.read<OrderBloc>().add(AdvanceOrderStatusEvent(orderId));
        } catch (_) {}
      }
    });

    // Navigate to TrackOrderScreen or NotificationsScreen when push is tapped
    // (foreground, background or terminated app).
    _fcmTapSub =
        FirebaseNotificationService.instance.onNotificationTap.listen((msg) async {
      // Don't navigate on top of the splash screen when the tap launched the app.
      await FirebaseNotificationService.instance.appShellReady;
      final nav = appNavigatorKey.currentState;
      if (nav == null) return;
      final type =
          (msg.data['type'] ?? msg.data['click_action'] ?? '').toString().trim();
      final orderId =
          (msg.data['orderId'] ?? msg.data['orderNumber'] ?? '').toString().trim();
      if (orderId.isNotEmpty) {
        if (type == 'ORDER_CHAT_MESSAGE' || msg.data['screen'] == 'CHAT_SCREEN') {
          final senderName =
              (msg.data['senderName'] ?? msg.data['driverName'] ?? '')
                  .toString()
                  .trim();
          AppNav.pushOn(
            nav,
            SmoothPageRoute(
              page: OrderChatScreen(
                orderId: orderId,
                initialDriverName: senderName.isNotEmpty ? senderName : null,
              ),
              dedupeKey: 'chat_$orderId',
            ),
          );
          return;
        }

        try {
          final order = await OrderRepository().getOrder(orderId);
          AppNav.pushOn(
            nav,
            SmoothPageRoute(
              page: TrackOrderScreen(order: order),
              dedupeKey: order.apiId,
            ),
          );
          return;
        } catch (_) {}
      }
      AppNav.pushOn(nav, SmoothPageRoute(page: const NotificationsScreen()));
    });
  }

  @override
  void dispose() {
    _fcmForegroundSub?.cancel();
    _fcmTapSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>(
          create: (_) => AuthBloc()..add(CheckAuthStatusEvent()),
        ),
        BlocProvider<ProductBloc>(
          create: (_) => ProductBloc()..add(LoadProductsEvent()),
        ),
        BlocProvider<CartBloc>(
          create: (ctx) => CartBloc(
            productLookup: (id) => _catalogProduct(ctx, id),
          ),
        ),
        BlocProvider<AddressBloc>(
          create: (_) => AddressBloc()..add(LoadAddressesEvent()),
        ),
        BlocProvider<OrderBloc>(
          create: (ctx) => OrderBloc(
            productLookup: (id) => _catalogProduct(ctx, id),
          )..add(LoadOrdersEvent()),
        ),
        BlocProvider<NotificationBloc>(
          create: (_) => NotificationBloc()..add(StartNotificationsEvent()),
        ),
      ],
      child: MultiBlocListener(
        listeners: [
          // Login → load the customer's cart, addresses, orders, and sync FCM token.
          // Logout → clear them.
          BlocListener<AuthBloc, AuthState>(
            listenWhen: (prev, current) =>
                (prev is AuthenticatedState) != (current is AuthenticatedState),
            listener: (context, state) {
              if (state is AuthenticatedState) {
                context
                    .read<CartBloc>()
                    .add(const LoadCartEvent(mergeLocal: true));
                context.read<AddressBloc>().add(LoadAddressesEvent());
                context.read<OrderBloc>().add(LoadOrdersEvent());
                context
                    .read<NotificationBloc>()
                    .add(StartNotificationsEvent());
                // Reload products so business accounts get wholesale pricing
                // and retail accounts get retail pricing immediately upon login.
                context.read<ProductBloc>().add(LoadProductsEvent());
                context.read<ProductBloc>().add(LoadWishlistEvent());
              } else if (state is UnauthenticatedState) {
                context.read<CartBloc>().add(ResetCartEvent());
                context.read<AddressBloc>().add(ResetAddressesEvent());
                context.read<OrderBloc>().add(ResetOrdersEvent());
                context
                    .read<NotificationBloc>()
                    .add(ResetNotificationsEvent());
                context.read<ProductBloc>().add(ClearWishlistEvent());
                // Restore default retail products on logout
                context.read<ProductBloc>().add(LoadProductsEvent());
              }
            },
          ),
          // Cart sync errors (e.g. out of stock) from any screen.
          BlocListener<CartBloc, CartState>(
            listenWhen: (prev, current) =>
                current.errorMessage != null &&
                prev.errorMessage != current.errorMessage,
            listener: (_, state) {
              final ctx = appNavigatorKey.currentContext;
              if (ctx != null) AppSnackBar.error(ctx, state.errorMessage!);
            },
          ),
          // Address API errors.
          BlocListener<AddressBloc, AddressState>(
            listenWhen: (prev, current) =>
                current is AddressLoaded &&
                current.errorMessage != null &&
                (prev is! AddressLoaded ||
                    prev.errorMessage != current.errorMessage),
            listener: (_, state) {
              final ctx = appNavigatorKey.currentContext;
              if (ctx != null && state is AddressLoaded) {
                AppSnackBar.error(ctx, state.errorMessage!);
              }
            },
          ),
          // Order tracking / cancel / history errors & instant notification refresh.
          BlocListener<OrderBloc, OrderState>(
            listener: (context, state) {
              if (state is OrderActionFailed) {
                final ctx = appNavigatorKey.currentContext;
                if (ctx != null) {
                  AppSnackBar.error(ctx, state.message);
                }
              } else if (state is OrderPlacedSuccess) {
                // System push-style "Order placed" notification (no SnackBar —
                // the Order Success screen is the in-app confirmation).
                FirebaseNotificationService.instance.showOrderPlacedNotification(
                  orderId: state.order.apiId,
                  orderLabel: state.order.id,
                  amountText: CurrencyFormatter.format(state.order.total),
                  deliveryOtp: state.order.deliveryOtp,
                );
                // Immediately fetch the ORDER_PLACED notification created by POST /orders
                context.read<NotificationBloc>().add(LoadNotificationsEvent());
              }
            },
          ),
          // Real-time incoming backend notifications (ORDER_PLACED, ORDER_CANCELLED, etc.)
          BlocListener<NotificationBloc, NotificationState>(
            listenWhen: (prev, curr) =>
                curr.latestIncomingNotification != null &&
                curr.latestIncomingNotification?.id !=
                    prev.latestIncomingNotification?.id,
            listener: (context, state) {
              final incoming = state.latestIncomingNotification;
              final ctx = appNavigatorKey.currentContext;
              if (incoming == null || ctx == null || !ctx.mounted) return;
              final title = incoming.title.trim();
              final body = incoming.body.trim();
              final orderId = incoming.orderId;
              if (orderId != null && orderId.isNotEmpty) {
                context.read<OrderBloc>().add(AdvanceOrderStatusEvent(orderId));
              }
              // Show as a system (push-style) notification instead of a
              // SnackBar. Duplicates of FCM pushes / "order placed" are
              // filtered inside the service.
              FirebaseNotificationService.instance.showStatusNotification(
                id: incoming.id,
                title: title,
                body: body,
                data: {
                  ...incoming.metadata,
                  'type': incoming.type,
                  if (orderId != null) 'orderId': orderId,
                },
              );
            },
          ),
          BlocListener<AuthBloc, AuthState>(
            listenWhen: (_, current) => current is SessionExpiredState,
            listener: (_, state) {
              final nav = appNavigatorKey.currentState;
              if (nav == null) return;
              nav.pushAndRemoveUntil(
                FadeScalePageRoute(page: const LoginScreen()),
                (route) => false,
              );
              final ctx = appNavigatorKey.currentContext;
              if (ctx != null && state is SessionExpiredState) {
                AppSnackBar.warning(ctx, state.message);
              }
            },
          ),
          // Catalog (categories / products) API errors.
          BlocListener<ProductBloc, ProductState>(
            listenWhen: (prev, current) =>
                current is ProductLoaded &&
                current.errorMessage != null &&
                (prev is! ProductLoaded ||
                    prev.errorMessage != current.errorMessage),
            listener: (_, state) {
              final ctx = appNavigatorKey.currentContext;
              if (ctx != null && state is ProductLoaded) {
                AppSnackBar.error(ctx, state.errorMessage!);
              }
            },
          ),
        ],
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          home: SplashScreen(),
        ),
      ),
    );
  }
}
