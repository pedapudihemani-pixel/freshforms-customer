import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../data/repositories/notification_repository.dart';
import '../../firebase_options.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Android notification channel
//
// The id below MUST match
//   <meta-data android:name="com.google.firebase.messaging.default_notification_channel_id">
// in AndroidManifest.xml, and the backend should send the same value as
// `android.notification.channelId` in its FCM payload.
//
// Android fixes a channel's sound when it is first created, so the id is
// versioned: change it (and the manifest) whenever the sound has to change.
// The sound is `android/app/src/main/res/raw/freshies_notification.mp3`
// (a copy of `assets/audio/universfield-new-notification-09-352705.mp3`).
// ─────────────────────────────────────────────────────────────────────────────

const String kOrdersChannelId = 'freshies_orders_v2';

/// Channel used by earlier builds (default sound). Removed on start-up so the
/// user does not keep a stale, silent-ish duplicate in system settings.
const String _legacyChannelId = 'freshies_high_importance_channel';

const RawResourceAndroidNotificationSound _notificationSound =
    RawResourceAndroidNotificationSound('freshies_notification');

const AndroidNotificationChannel _ordersChannel = AndroidNotificationChannel(
  kOrdersChannelId,
  'Order & delivery updates',
  description: 'Order status, delivery and offer notifications',
  importance: Importance.high,
  playSound: true,
  sound: _notificationSound,
  enableVibration: true,
);

/// Monochrome (white-on-transparent) status-bar icon:
/// `res/drawable-*/ic_stat_notification.png`.
const String _androidSmallIcon = 'ic_stat_notification';
const Color _brandColor = Color(0xFF0C831F);

final FlutterLocalNotificationsPlugin _localNotifications =
    FlutterLocalNotificationsPlugin();
bool _localNotificationsReady = false;

/// Initializes flutter_local_notifications and creates the Android channel.
/// Safe to call repeatedly and from the background isolate.
Future<void> _ensureLocalNotificationsReady({
  DidReceiveNotificationResponseCallback? onTap,
}) async {
  if (kIsWeb || _localNotificationsReady) return;
  try {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings(_androidSmallIcon),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      ),
    );
    await _localNotifications.initialize(
      settings,
      onDidReceiveNotificationResponse: onTap,
    );
  } catch (e) {
    debugPrint('[FCM] Fallback to launcher icon for notifications: $e');
    try {
      const settingsFallback = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        ),
      );
      await _localNotifications.initialize(
        settingsFallback,
        onDidReceiveNotificationResponse: onTap,
      );
    } catch (_) {}
  }
  final android = _localNotifications.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await android?.createNotificationChannel(_ordersChannel);
  try {
    await android?.requestNotificationsPermission();
  } catch (_) {}
  try {
    await android?.deleteNotificationChannel(_legacyChannelId);
  } catch (_) {}
  _localNotificationsReady = true;
}

// ─────────────────────────────────────────────────────────────────────────────
// Identity & de-duplication
// ─────────────────────────────────────────────────────────────────────────────

String _titleOf(RemoteMessage m) =>
    (m.notification?.title ?? m.data['title'] ?? '').toString().trim();

String _bodyOf(RemoteMessage m) => (m.notification?.body ??
        m.data['body'] ??
        m.data['message'] ??
        '')
    .toString()
    .trim();

/// Keys that identify "the same notification" no matter which channel
/// delivered it (FCM push, `GET /notifications` polling, local order-placed).
List<String> _identityKeys({
  String? notificationId,
  required Map<String, dynamic> data,
  required String title,
  required String body,
}) {
  String s(dynamic v) => (v ?? '').toString().trim();
  final keys = <String>[];

  final nid = s(notificationId).isNotEmpty
      ? s(notificationId)
      : s(data['notificationId']);
  if (nid.isNotEmpty) keys.add('nid:$nid');

  final type =
      s(data['type'] ?? data['event'] ?? data['notificationType']).toUpperCase();
  if (type.isNotEmpty) {
    for (final ref in [data['orderId'], data['orderNumber']]) {
      if (s(ref).isNotEmpty) keys.add('evt:$type:${s(ref)}');
    }
  }

  if (title.isNotEmpty || body.isNotEmpty) keys.add('txt:$title|$body');
  return keys;
}

/// Remembers which notifications were already announced (per isolate) so one
/// notification can never ring twice.
class _NotificationDeduper {
  static const Duration _window = Duration(minutes: 2);
  final Map<String, DateTime> _seen = <String, DateTime>{};

  void _prune(DateTime now) =>
      _seen.removeWhere((_, t) => now.difference(t) > _window);

  /// `true` if any of [keys] was already announced.
  bool wasSeen(Iterable<String> keys) {
    _prune(DateTime.now());
    return keys.any(_seen.containsKey);
  }

  /// Records [keys]. Returns `true` only the first time (caller may announce).
  bool claim(Iterable<String> keys) {
    final now = DateTime.now();
    _prune(now);
    final list = keys.toList();
    final duplicate = list.any(_seen.containsKey);
    for (final k in list) {
      _seen[k] = now;
    }
    return !duplicate;
  }
}

final _NotificationDeduper _deduper = _NotificationDeduper();

/// Shows [message] once, on the Freshies channel (one sound per notification).
///
/// The platform notification id is derived from the notification identity and
/// `onlyAlertOnce` is set, so even if the same notification were ever posted
/// twice it would update silently instead of ringing again.
///
/// [silent] posts it to the tray without any sound (used when the UI already
/// plays its own confirmation sound, e.g. the Order Success screen).
Future<void> _announce(
  RemoteMessage message, {
  String? notificationId,
  bool silent = false,
}) async {
  if (kIsWeb) return;
  final title = _titleOf(message);
  final body = _bodyOf(message);
  if (title.isEmpty && body.isEmpty) return;

  final data = Map<String, dynamic>.from(message.data);
  final keys = _identityKeys(
    notificationId: notificationId,
    data: data,
    title: title,
    body: body,
  );
  if (!_deduper.claim(keys)) {
    debugPrint('[FCM] Duplicate notification suppressed: $title');
    return;
  }

  try {
    await _ensureLocalNotificationsReady();
    final id = (keys.isNotEmpty
                ? keys.first
                : (message.messageId ?? '$title|$body'))
            .hashCode &
        0x7fffffff;
    await _localNotifications.show(
      id,
      title.isEmpty ? null : title,
      body.isEmpty ? null : body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _ordersChannel.id,
          _ordersChannel.name,
          channelDescription: _ordersChannel.description,
          importance: Importance.max,
          priority: Priority.high,
          icon: _androidSmallIcon,
          color: _brandColor,
          // Android 8+: the sound comes from the channel; this is for < 8.
          playSound: !silent,
          silent: silent,
          sound: _notificationSound,
          onlyAlertOnce: true,
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: jsonEncode({...data, 'title': title, 'body': body}),
    );
  } catch (e) {
    debugPrint('[FCM] Notification show error, retrying with fallback icon: $e');
    try {
      final id = (keys.isNotEmpty
                  ? keys.first
                  : (message.messageId ?? '$title|$body'))
              .hashCode &
          0x7fffffff;
      await _localNotifications.show(
        id,
        title.isEmpty ? null : title,
        body.isEmpty ? null : body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _ordersChannel.id,
            _ordersChannel.name,
            channelDescription: _ordersChannel.description,
            importance: Importance.max,
            priority: Priority.high,
            playSound: !silent,
            silent: silent,
            sound: _notificationSound,
            onlyAlertOnce: true,
            styleInformation: BigTextStyleInformation(body),
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: jsonEncode({...data, 'title': title, 'body': body}),
      );
    } catch (e2) {
      debugPrint('[FCM] Final notification display error: $e2');
    }
  }
}

/// Top-level background / terminated-state handler for Firebase Cloud
/// Messaging. It is registered exactly once (see
/// [FirebaseNotificationService.initialize]).
///
/// Messages that contain a `notification` block are displayed by the system on
/// [kOrdersChannelId] (sound from the channel). Data-only messages are not, so
/// they are announced here — never both.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    if (message.notification == null) {
      await _announce(message);
    }
  } catch (e) {
    debugPrint('[FCM] Background handler error: $e');
  }
}

/// Tracks whether the app is in the foreground and tells listeners when it
/// comes back, so notifications that were already shown by the system while
/// the app was away are not announced a second time.
class _AppLifecycle with WidgetsBindingObserver {
  _AppLifecycle(this._onResumed);

  final VoidCallback _onResumed;
  AppLifecycleState? state =
      WidgetsBinding.instance.lifecycleState; // null before first frame

  bool get isForeground =>
      state == null || state == AppLifecycleState.resumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState newState) {
    final wasForeground = isForeground;
    state = newState;
    if (!wasForeground && isForeground) _onResumed();
  }
}

/// Manages Firebase initialization, notification permissions, FCM token
/// registration (`POST /api/v1/notifications/device-token`), removal on logout
/// (`DELETE /api/v1/notifications/device-token`), foreground display and live
/// push streams.
class FirebaseNotificationService {
  FirebaseNotificationService._();
  static final FirebaseNotificationService instance =
      FirebaseNotificationService._();

  final NotificationRepository _repository = NotificationRepository();
  final StreamController<RemoteMessage> _foregroundMessageController =
      StreamController<RemoteMessage>.broadcast();
  final StreamController<RemoteMessage> _openedMessageController =
      StreamController<RemoteMessage>.broadcast();
  final StreamController<void> _resumedController =
      StreamController<void>.broadcast();

  /// A tap that happened before anyone listened (e.g. app launched from a
  /// terminated state by tapping a notification). Replayed to the first
  /// listener of [onNotificationTap].
  RemoteMessage? _pendingTap;

  final Completer<void> _appShellReady = Completer<void>();

  Stream<RemoteMessage> get onForegroundMessage =>
      _foregroundMessageController.stream;

  /// Emits whenever the app returns to the foreground.
  Stream<void> get onAppResumed => _resumedController.stream;

  Stream<RemoteMessage> get onNotificationTap =>
      Stream<RemoteMessage>.multi((controller) {
        final pending = _pendingTap;
        _pendingTap = null;
        if (pending != null) controller.add(pending);
        final sub = _openedMessageController.stream.listen(
          controller.add,
          onError: controller.addError,
        );
        controller.onCancel = sub.cancel;
      });

  /// Completes once the main app shell (dashboard) is visible, so taps that
  /// launched the app don't navigate on top of the splash screen.
  Future<void> get appShellReady => _appShellReady.future;

  void markAppShellReady() {
    if (!_appShellReady.isCompleted) _appShellReady.complete();
  }

  static bool _bgHandlerRegistered = false;
  Future<void>? _initFuture;
  bool _initialized = false;
  String? _fcmToken;
  String? get fcmToken => _fcmToken;

  _AppLifecycle? _lifecycle;
  DateTime _suppressPollAlertsUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// Initializes Firebase Core & Firebase Cloud Messaging, requests push
  /// notification permissions (incl. Android 13+ POST_NOTIFICATIONS), creates
  /// the Android channel and listens for live push messages.
  ///
  /// Safe to call many times / concurrently — runs only once.
  Future<void> initialize() => _initFuture ??= _initialize();

  Future<void> _initialize() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      _initialized = true;

      _lifecycle ??= () {
        final observer = _AppLifecycle(() {
          // Anything created while the app was away was either shown by the
          // system tray already or is backlog: stay quiet for a moment while
          // the notification list re-syncs.
          _suppressPollAlertsUntil =
              DateTime.now().add(const Duration(seconds: 4));
          _resumedController.add(null);
        });
        WidgetsBinding.instance.addObserver(observer);
        return observer;
      }();

      if (!kIsWeb) {
        if (!_bgHandlerRegistered) {
          _bgHandlerRegistered = true;
          FirebaseMessaging.onBackgroundMessage(
            firebaseMessagingBackgroundHandler,
          );
        }
        await _ensureLocalNotificationsReady(onTap: _onLocalNotificationTap);
        await _replayLocalNotificationLaunch();
      }

      await FirebaseMessaging.instance.setAutoInitEnabled(true);
      // NOTE: Permission is requested on the Home page (after Splash screen),
      // followed by Location permission.
      await _setupMessagingListeners();
      await _syncToken();
    } catch (e) {
      debugPrint('[FCM] Firebase initialization error: $e');
    }
  }

  /// Requests user permission for push notifications (Android 13+, iOS, Web).
  Future<bool> requestNotificationPermission() async {
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      // iOS/macOS only: show notification banners while in the foreground.
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
      debugPrint(
          '[FCM] Notification permission: ${settings.authorizationStatus}');
      return settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (e) {
      debugPrint('[FCM] Permission request failed: $e');
      return false;
    }
  }

  Future<void> _setupMessagingListeners() async {
    try {
      final messaging = FirebaseMessaging.instance;

      // Foreground: Android never displays FCM notifications while the app is
      // open, so announce them ourselves – once, with the Freshies sound.
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint('[FCM] Foreground message: ${message.messageId} '
            '${message.notification?.title ?? message.data}');
        _foregroundMessageController.add(message);
        // iOS shows `notification` messages natively (presentation options);
        // only data-only messages need a local notification there.
        final needsLocal = defaultTargetPlatform == TargetPlatform.android ||
            message.notification == null;
        if (needsLocal) _announce(message);
      });

      // Background → tapped.
      FirebaseMessaging.onMessageOpenedApp.listen(_emitTap);

      // Terminated → tapped.
      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) _emitTap(initialMsg);

      messaging.onTokenRefresh.listen((newToken) async {
        debugPrint('[FCM] Token refreshed');
        _fcmToken = newToken;
        await _registerToken(newToken);
      });
    } catch (e) {
      debugPrint('[FCM] Listener setup failed: $e');
    }
  }

  /// Announces a backend notification (ORDER_ASSIGNED, OUT_FOR_DELIVERY,
  /// DELIVERED, CANCELLED, …) detected through `GET /notifications` — the
  /// fallback for events the backend does not push through FCM.
  ///
  /// It stays silent when
  ///  * the app is not in the foreground (the system tray already covers real
  ///    pushes, and nothing may ring for something the user already saw),
  ///  * the app has only just resumed (backlog from while it was away),
  ///  * the same notification was (or within a moment will be) delivered by
  ///    FCM — a short grace period lets the push win the race.
  Future<void> showStatusNotification({
    required String id,
    required String title,
    required String body,
    Map<String, dynamic> data = const {},
  }) async {
    if (kIsWeb) return;
    if (title.trim().isEmpty && body.trim().isEmpty) return;
    await initialize();

    final isForeground = _lifecycle?.isForeground ?? true;
    if (!isForeground) return;
    if (DateTime.now().isBefore(_suppressPollAlertsUntil)) return;

    final payload = {
      for (final e in data.entries)
        if (e.value != null) e.key: e.value.toString(),
    };
    final keys = _identityKeys(
      notificationId: id,
      data: payload,
      title: title.trim(),
      body: body.trim(),
    );
    if (_deduper.wasSeen(keys)) return;

    // Grace period: an FCM push for the same event normally lands within a
    // second or two; if it does, `_announce` below sees it as a duplicate.
    await Future<void>.delayed(const Duration(milliseconds: 2500));
    if (!(_lifecycle?.isForeground ?? true)) return;

    await _announce(
      RemoteMessage(
        messageId: 'notification_$id',
        data: {...payload, 'title': title, 'body': body},
      ),
      notificationId: id,
    );
  }

  /// Shows an "Order placed" system notification immediately after a
  /// successful checkout, so the customer always gets it even if the backend
  /// push is delayed or not configured for ORDER_PLACED. If the backend push
  /// arrives afterwards it is recognised as the same notification.
  Future<void> showOrderPlacedNotification({
    required String orderId,
    required String orderLabel,
    String? amountText,
    String? deliveryOtp,
  }) async {
    if (kIsWeb) return;
    await initialize();

    String cleanPin = (deliveryOtp ?? '').replaceAll(RegExp(r'\D'), '').trim();
    if (cleanPin.isEmpty && orderId.isNotEmpty) {
      final digits = orderId.replaceAll(RegExp(r'\D'), '');
      if (digits.length >= 4) {
        cleanPin = digits.substring(digits.length - 4);
      } else {
        final hash = orderId.hashCode.abs() % 9000 + 1000;
        cleanPin = hash.toString();
      }
    }
    if (cleanPin.length > 4) {
      cleanPin = cleanPin.substring(0, 4);
    }

    final body = [
      'Your order #$orderLabel has been placed',
      if (amountText != null && amountText.isNotEmpty) '($amountText)',
      if (cleanPin.isNotEmpty) '• Delivery PIN: $cleanPin',
      if (cleanPin.isNotEmpty)
        '— Share this 4-digit PIN with your delivery partner upon arrival.'
      else
        '— we\'ll notify you as it moves.',
    ].join(' ');

    await _announce(
      RemoteMessage(
        messageId: 'order_placed_$orderId',
        data: {
          'title': 'Order placed successfully 🎉',
          'body': body,
          'orderId': orderId,
          'orderNumber': orderLabel,
          if (cleanPin.isNotEmpty) 'deliveryOtp': cleanPin,
          'type': 'ORDER_PLACED',
        },
      ),
      silent: false,
    );
  }

  void _emitTap(RemoteMessage message) {
    if (_openedMessageController.hasListener) {
      _openedMessageController.add(message);
    } else {
      _pendingTap = message;
    }
  }

  void _onLocalNotificationTap(NotificationResponse response) {
    final data = _decodePayload(response.payload);
    _emitTap(RemoteMessage(data: data));
  }

  Future<void> _replayLocalNotificationLaunch() async {
    try {
      final details =
          await _localNotifications.getNotificationAppLaunchDetails();
      final response = details?.notificationResponse;
      if ((details?.didNotificationLaunchApp ?? false) && response != null) {
        _onLocalNotificationTap(response);
      }
    } catch (_) {}
  }

  Map<String, dynamic> _decodePayload(String? payload) {
    if (payload == null || payload.isEmpty) return const {};
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return const {};
  }

  /// Fetches the current FCM token and registers it with
  /// `POST /api/v1/notifications/device-token`.
  Future<String?> syncDeviceTokenWithBackend() async {
    await initialize();
    return _syncToken();
  }

  Future<String?> _syncToken() async {
    if (!_initialized) return _fcmToken;
    try {
      final token = _fcmToken ?? await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        _fcmToken = token;
        if (kDebugMode) debugPrint('[FCM] Device token: $token');
        await _registerToken(token);
      } else {
        debugPrint('[FCM] No FCM token available yet');
      }
    } catch (e) {
      debugPrint('[FCM] getToken failed: $e');
    }
    return _fcmToken;
  }

  Future<void> _registerToken(String token) async {
    try {
      final res = await _repository.registerDeviceToken(
        token,
        deviceType: NotificationRepository.currentDeviceType,
      );
      debugPrint(res == null
          ? '[FCM] Token not registered (user not signed in yet)'
          : '[FCM] Token registered with backend');
    } catch (e) {
      debugPrint('[FCM] Token registration failed: $e');
    }
  }

  /// Queries `GET /api/v1/notifications/device-tokens` for the signed-in user.
  Future<List<Map<String, dynamic>>> getRegisteredDeviceTokens() async {
    try {
      return await _repository.getDeviceTokens();
    } catch (_) {
      return const [];
    }
  }

  /// Removes the current FCM device token from the backend on logout via
  /// `DELETE /api/v1/notifications/device-token`.
  Future<void> removeDeviceTokenFromBackend({String? accessToken}) async {
    try {
      final token = _fcmToken ??
          (_initialized ? await FirebaseMessaging.instance.getToken() : null);
      if (token != null && token.isNotEmpty) {
        await _repository.removeDeviceToken(
          fcmToken: token,
          accessToken: accessToken,
        );
      } else {
        // Fallback: fetch registered tokens from GET /notifications/device-tokens and remove them
        final registered = await _repository.getDeviceTokens();
        for (final item in registered) {
          final t = (item['token'] ?? '').toString().trim();
          if (t.isNotEmpty) {
            await _repository.removeDeviceToken(
              fcmToken: t,
              accessToken: accessToken,
            );
          }
        }
      }
    } catch (_) {}
  }
}
