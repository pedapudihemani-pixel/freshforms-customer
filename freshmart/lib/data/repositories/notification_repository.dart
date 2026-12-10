import 'package:flutter/foundation.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_config.dart';
import '../../core/network/token_storage.dart';
import '../models/notification_model.dart';
import '../models/paginated_result.dart';

/// Current user's notifications & Firebase Cloud Messaging (FCM) device token APIs.
///
/// Endpoints:
/// - `GET    /api/v1/notifications`
/// - `POST   /api/v1/notifications`
/// - `POST   /api/v1/notifications/send`
/// - `POST   /api/v1/notifications/device-token`
/// - `DELETE /api/v1/notifications/device-token`
/// - `GET    /api/v1/notifications/device-tokens`
/// - `PATCH  /api/v1/notifications/{id}/read`
/// - `PATCH  /api/v1/notifications/read-all`
/// - `DELETE /api/v1/notifications/{id}`
class NotificationRepository {
  NotificationRepository({ApiClient? client})
      : _client = client ?? ApiClient.instance;
  final ApiClient _client;

  /// Resolves the platform enum (`ANDROID`, `IOS`, or `WEB`) expected by
  /// `POST /api/v1/notifications/device-token`.
  static String get currentDeviceType {
    if (kIsWeb) return 'WEB';
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'IOS';
    return 'ANDROID';
  }

  /// `GET /api/v1/notifications` — Get current user notifications (newest first).
  Future<PaginatedResult<NotificationModel>> getNotifications({
    int page = 1,
    int limit = 20,
    bool unreadOnly = false,
    String? search,
    String? sortBy,
    String? sortOrder,
  }) async {
    final res = await _client.get(
      CustomerEndpoints.notifications,
      query: {
        'page': page,
        'limit': limit,
        if (unreadOnly) 'unreadOnly': true,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (sortBy != null && sortBy.trim().isNotEmpty) 'sortBy': sortBy.trim(),
        if (sortOrder != null && sortOrder.trim().isNotEmpty)
          'sortOrder': sortOrder.trim(),
      },
    );
    return PaginatedResult.fromResponse(
      res.data,
      res.meta,
      NotificationModel.fromJson,
    );
  }

  /// `GET /api/v1/notifications/{id}`
  Future<NotificationModel?> getNotificationById(String id) async {
    if (id.isEmpty) return null;
    final res = await _client.get(CustomerEndpoints.notification(id));
    if (res.dataMap.isNotEmpty) {
      return NotificationModel.fromJson(res.dataMap);
    }
    return null;
  }

  /// Unread count via `GET /api/v1/notifications?unreadOnly=true` (uses `meta.total`).
  Future<int> getUnreadCount() async {
    final result = await getNotifications(limit: 1, unreadOnly: true);
    return result.total;
  }

  /// `POST /api/v1/notifications` (with alias `POST /api/v1/notifications/send`) —
  /// Send or broadcast notification.
  Future<Map<String, dynamic>> sendNotification({
    String? userId,
    String? target,
    required String title,
    required String body,
    String type = 'SYSTEM',
    Map<String, dynamic>? metadata,
  }) async {
    final payload = <String, dynamic>{
      if (userId != null && userId.trim().isNotEmpty) 'userId': userId.trim(),
      if (target != null && target.trim().isNotEmpty) 'target': target.trim(),
      'title': title.trim(),
      'body': body.trim(),
      'type': type.trim().isNotEmpty ? type.trim() : 'SYSTEM',
      if (metadata != null && metadata.isNotEmpty) 'metadata': metadata,
    };

    try {
      final res = await _client.post(
        CustomerEndpoints.notifications,
        data: payload,
      );
      return res.dataMap;
    } catch (_) {
      final res = await _client.post(
        CustomerEndpoints.notificationsSend,
        data: payload,
      );
      return res.dataMap;
    }
  }

  /// `POST /api/v1/notifications/device-token` — Register or update FCM device
  /// token for authenticated user:
  /// ```json
  /// {
  ///   "token": "fcm_token_d8a9s7d98a7sd98a7sd...",
  ///   "deviceType": "ANDROID"
  /// }
  /// ```
  Future<Map<String, dynamic>?> registerDeviceToken(
    String fcmToken, {
    String? deviceType,
  }) async {
    final token = fcmToken.trim();
    if (token.isEmpty) return null;

    final tokens = await TokenStorage.instance.readTokens();
    if (tokens == null || !tokens.isValid) return null;

    final resolvedType =
        (deviceType != null && deviceType.trim().isNotEmpty)
            ? deviceType.trim().toUpperCase()
            : currentDeviceType;

    final res = await _client.post(
      CustomerEndpoints.notificationDeviceToken,
      data: {
        'token': token,
        'deviceType': resolvedType,
      },
    );
    return res.dataMap;
  }

  /// `GET /api/v1/notifications/device-tokens` — Get registered FCM device tokens
  /// for the authenticated user.
  Future<List<Map<String, dynamic>>> getDeviceTokens() async {
    final tokens = await TokenStorage.instance.readTokens();
    if (tokens == null || !tokens.isValid) return const [];

    final res = await _client.get(CustomerEndpoints.notificationDeviceTokens);
    final list = res.data is List
        ? res.data as List
        : (res.data is Map && (res.data as Map)['items'] is List
            ? (res.data as Map)['items'] as List
            : const []);
    return list
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
  }

  /// `DELETE /api/v1/notifications/device-token` — Remove FCM device token on logout.
  Future<void> removeDeviceToken({
    required String fcmToken,
    String? accessToken,
  }) async {
    final token = fcmToken.trim();
    if (token.isEmpty) return;

    final headers = (accessToken != null && accessToken.trim().isNotEmpty)
        ? <String, String>{'Authorization': 'Bearer ${accessToken.trim()}'}
        : null;

    await _client.delete(
      CustomerEndpoints.notificationDeviceToken,
      auth: headers == null,
      headers: headers,
      query: {'token': token},
      data: {'token': token},
    );
  }

  /// `PATCH /api/v1/notifications/{id}/read` — Mark notification as read.
  Future<void> markAsRead(String id) =>
      _client.patch(CustomerEndpoints.notificationRead(id));

  /// `PATCH /api/v1/notifications/read-all` — Mark all notifications as read.
  Future<void> markAllAsRead() =>
      _client.patch(CustomerEndpoints.notificationsReadAll);

  /// `DELETE /api/v1/notifications/{id}` — Delete notification.
  Future<void> deleteNotification(String id) =>
      _client.delete(CustomerEndpoints.notification(id));
}
