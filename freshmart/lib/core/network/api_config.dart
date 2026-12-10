/// Central API configuration.
///
/// Override the base URL at build/run time with:
///   flutter run --dart-define=API_BASE_URL=https://api.example.com/api/v1
class ApiConfig {
  ApiConfig._();

  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Base URL including the `/api/v1` prefix.
  ///
  /// Defaults to `http://localhost:3000/api/v1` (works on Web and on physical
  /// Android devices via `adb reverse tcp:3000 tcp:3000`), and automatically
  /// falls back to the PC's LAN IPs or Android emulator `10.0.2.2`.
  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) return _envBaseUrl;
    return 'http://localhost:3000/api/v1';
  }

  /// Candidate backend URLs probed automatically on Android (USB adb reverse,
  /// Wi-Fi LAN, Hotspot LAN, and Android Emulator).
  static const List<String> candidateBaseUrls = [
    'http://localhost:3000/api/v1',
    'http://192.168.1.47:3000/api/v1',
    'http://192.168.1.35:3000/api/v1',
    'http://192.168.218.2:3000/api/v1',
    'http://192.168.218.37:3000/api/v1',
    'http://10.0.2.2:3000/api/v1',
  ];

  static const Duration connectTimeout = Duration(seconds: 8);
  static const Duration receiveTimeout = Duration(seconds: 30);

  /// Account type sent to the auth endpoints for this (customer) app.
  static const String accountType = 'CUSTOMER';

  /// Google Maps API key for Maps SDK, Geocoding, and Directions.
  static const String googleMapsApiKey = String.fromEnvironment(
    'GOOGLE_MAPS_API_KEY',
    defaultValue: 'AIzaSyAih6HI6R7RKWLQDz7pM1cFUdFt0pc1ya8',
  );

  /// Resolves relative paths like `/uploads/profile-...` to an absolute URL
  /// using the current backend base URL host and port.
  static String resolveImageUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return '';
    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('data:')) {
      return trimmed;
    }
    final uri = Uri.tryParse(baseUrl);
    if (uri != null) {
      final origin =
          '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
      if (uri.host != 'localhost' && uri.host != '127.0.0.1') {
        if (trimmed.startsWith('http://localhost:3000') ||
            trimmed.startsWith('http://127.0.0.1:3000')) {
          final rel = trimmed.replaceFirst(
              RegExp(r'^http:\/\/(localhost|127\.0\.0\.1):3000'), '');
          return '$origin$rel';
        }
      }
      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        return trimmed;
      }
      final path = trimmed.startsWith('/') ? trimmed : '/$trimmed';
      return '$origin$path';
    }
    return trimmed;
  }

  /// Real-time WebSocket URL for order chat gateway.
  static String get wsChatUrl {
    final base = baseUrl;
    final wsScheme = base.startsWith('https') ? 'wss' : 'ws';
    final uri = Uri.parse(base);
    final hostPort = uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
    return '$wsScheme://$hostPort/ws/chat';
  }
}

/// Auth endpoint paths (relative to [ApiConfig.baseUrl]).
class AuthEndpoints {
  AuthEndpoints._();

  static const String register = '/auth/register';
  static const String login = '/auth/login';
  static const String refreshToken = '/auth/refresh-token';
  static const String refresh = '/auth/refresh';
  static const String logout = '/auth/logout';
  static const String forgotPassword = '/auth/forgot-password';
  static const String resetPassword = '/auth/reset-password';
  static const String changePassword = '/auth/change-password';
  static const String profile = '/auth/profile';
  static const String profileImage = '/auth/profile/image';

  /// Endpoints that must never trigger the refresh-token flow.
  static const Set<String> noRefresh = {
    register,
    login,
    refreshToken,
    refresh,
    forgotPassword,
    resetPassword,
    BusinessEndpoints.register,
    BusinessEndpoints.login,
    BusinessEndpoints.forgotPassword,
    BusinessEndpoints.resetPassword,
  };
}

/// Catalog endpoint paths (relative to [ApiConfig.baseUrl]).
class CatalogEndpoints {
  CatalogEndpoints._();

  static const String banners = '/banners';
  static String banner(String id) => '/banners/$id';
  static const String search = '/search';

  static const String categories = '/categories';
  static String category(String id) => '/categories/$id';
  static String categorySubcategories(String id) =>
      '/categories/$id/subcategories';
  static const String allSubcategories = '/subcategories';
  static String subcategories(String id) => '/subcategories/$id';

  static const String products = '/products';
  static String product(String id) => '/products/$id';

  static const String units = '/units';
  static String unit(String id) => '/units/$id';

  /// Max `limit` accepted by GET /products.
  static const int maxPageSize = 100;
}

/// Customer endpoints (relative to [ApiConfig.baseUrl]). All require auth.
class CustomerEndpoints {
  CustomerEndpoints._();

  static const String storeSettings = '/store-settings';

  static String user(String id) => '/users/$id';
  static String customer(String id) => '/customers/$id';
  static const String myCustomerOrders = '/customers/me/orders';
  static String customerOrders(String id) => '/customers/$id/orders';

  static const String addresses = '/addresses';
  static String address(String id) => '/addresses/$id';
  static String addressDefault(String id) => '/addresses/$id/default';

  static const String cart = '/cart';
  static const String cartItems = '/cart/items';
  static String cartItem(String id) => '/cart/items/$id';

  static const String wishlist = '/wishlist';
  static String wishlistToggle(String productId) =>
      '/wishlist/toggle/$productId';
  static String wishlistRemove(String productId) => '/wishlist/$productId';
  static String wishlistCheck(String productId) => '/wishlist/check/$productId';

  static const String deliverySlots = '/delivery-slots';
  static const String coupons = '/coupons';
  static String coupon(String id) => '/coupons/$id';
  static const String validateCoupon = '/coupons/validate';

  static const String orders = '/orders';
  static const String myOrders = '/orders/my-orders';
  static String order(String id) => '/orders/$id';
  static String orderItems(String id) => '/orders/$id/items';
  static String orderStatus(String id) => '/orders/$id/status';
  static String cancelOrder(String id) => '/orders/$id/cancel';
  static String orderTracking(String id) => '/orders/$id/tracking';
  static String cancelledItemsSummary(dynamic orderId) =>
      '/orders/$orderId/cancelled-items';
  static String orderPriceSummary(dynamic orderId) =>
      '/orders/$orderId/price-summary';
  static String cancelOrderItem(dynamic orderId, dynamic itemId) =>
      '/orders/$orderId/items/$itemId/cancel';

  /// Lightweight { orderId, orderNumber, deliveryOtp, status } for the
  /// customer's 4-digit delivery OTP badge.
  static String orderOtp(String id) => '/orders/$id/otp';
  static String orderStatusHistory(String id) => '/orders/$id/status-history';

  static const String deliveryAssignments = '/delivery-assignments';
  static const String myDeliveryAssignments =
      '/delivery-assignments/my-assignments';
  static String deliveryAssignment(String id) => '/delivery-assignments/$id';
  static const String deliveryPersonnel = '/delivery-personnel';
  static String deliveryPerson(String id) => '/delivery-personnel/$id';

  static const String payments = '/payments';
  static String payment(String id) => '/payments/$id';
  static const String razorpayCreateOrder = '/payments/razorpay/create-order';
  static const String razorpayVerify = '/payments/razorpay/verify';

  static const String notifications = '/notifications';
  static const String notificationsSend = '/notifications/send';
  static const String notificationDeviceToken = '/notifications/device-token';
  static const String notificationDeviceTokens = '/notifications/device-tokens';
  static String notification(String id) => '/notifications/$id';
  static String notificationRead(String id) => '/notifications/$id/read';
  static const String notificationsReadAll = '/notifications/read-all';

  // ── Order-Linked Chat (Customer <-> Delivery Partner) ────────────────────
  static String orderChatRoom(String orderId) => ChatEndpoints.orderRoom(orderId);
  static String orderChatMessages(String orderId) =>
      ChatEndpoints.orderMessages(orderId);
  static String orderChatReadAll(String orderId) =>
      ChatEndpoints.orderReadAll(orderId);
  static String orderChatUnreadCount(String orderId) =>
      ChatEndpoints.orderUnreadCount(orderId);
  static String markChatMessageRead(String messageId) =>
      ChatEndpoints.markMessageRead(messageId);
  static String editChatMessage(String messageId) =>
      ChatEndpoints.editMessage(messageId);
  static String deleteChatMessage(String messageId) =>
      ChatEndpoints.deleteMessage(messageId);
  static String clearOrderChatMessages(String orderId) =>
      ChatEndpoints.clearOrderMessages(orderId);
}

/// Centralized Order-Linked Chat Endpoints (shared between Customer and Delivery Partner apps)
class ChatEndpoints {
  ChatEndpoints._();

  static String _clean(String id) {
    var cleaned = id.trim();
    while (cleaned.startsWith('#')) {
      cleaned = cleaned.substring(1).trim();
    }
    return Uri.encodeComponent(cleaned);
  }

  // GET
  static String orderRoom(String orderId) =>
      '/chat/orders/${_clean(orderId)}/room';
  static String orderMessages(String orderId) =>
      '/chat/orders/${_clean(orderId)}/messages';
  static String orderUnreadCount(String orderId) =>
      '/chat/orders/${_clean(orderId)}/unread-count';

  // POST
  static String sendMessage(String orderId) =>
      '/chat/orders/${_clean(orderId)}/messages';

  // EDIT (PATCH / PUT)
  static String editMessage(String messageId) =>
      '/chat/messages/${_clean(messageId)}';
  static String editOrderMessage(String orderId, String messageId) =>
      '/chat/orders/${_clean(orderId)}/messages/${_clean(messageId)}';
  static String markMessageRead(String messageId) =>
      '/chat/messages/${_clean(messageId)}/read';
  static String orderReadAll(String orderId) =>
      '/chat/orders/${_clean(orderId)}/read-all';

  // DELETE
  static String deleteMessage(String messageId) =>
      '/chat/messages/${_clean(messageId)}';
  static String deleteOrderMessage(String orderId, String messageId) =>
      '/chat/orders/${_clean(orderId)}/messages/${_clean(messageId)}';
  static String clearOrderMessages(String orderId) =>
      '/chat/orders/${_clean(orderId)}/messages';
}

/// Business Account & Bulk Order Endpoints (/api/v1/business)
class BusinessEndpoints {
  BusinessEndpoints._();

  // 1. Business List & Categories (Public)
  static const String businessList = '/business/list';
  static const String businessCategories = '/business/categories';
  static String businessListDetail(dynamic id) => '/business/list/$id';

  // 2. Business Auth & Profile
  static const String register = '/business/register';
  static const String login = '/business/login';
  static const String profile = '/business/profile';
  static const String dashboard = '/business/dashboard';
  static const String forgotPassword = '/business/forgot-password';
  static const String resetPassword = '/business/reset-password';
  static const String changePassword = '/business/change-password';

  // 3. Bulk Products & Bulk Orders
  static const String bulkProducts = '/business/products';
  static const String bulkOrders = '/business/orders';
  static String bulkOrderDetail(dynamic id) => '/business/orders/$id';
  static String cancelBulkOrder(dynamic id) => '/business/orders/$id/cancel';
}

/// Helper Endpoints for Order Item Cancellation & Automatic Recalculation
class OrderItemCancelEndpoints {
  OrderItemCancelEndpoints._();

  static String get baseUrl => ApiConfig.baseUrl;

  // 1. Customer App: Order Details (includes oldTotalAmount, cancelledItemsAmount, totalAmount, cancelledItems, codSummary, refundSummary)
  static String orderDetails(dynamic orderId) => '$baseUrl/orders/$orderId';

  // 2. Customer App: Dedicated Cancelled Items & Price Adjustment Summary
  static String cancelledItemsSummary(dynamic orderId) =>
      '$baseUrl/orders/$orderId/cancelled-items';
  static String orderPriceSummary(dynamic orderId) =>
      '$baseUrl/orders/$orderId/price-summary';

  // 3. Customer App: Order Items List (each item has isCancelled, status, cancelReason)
  static String orderItems(dynamic orderId) => '$baseUrl/orders/$orderId/items';

  // 4. Admin / Store: Cancel a Single Unavailable Item in an Order
  static String cancelOrderItem(dynamic orderId, dynamic itemId) =>
      '$baseUrl/orders/$orderId/items/$itemId/cancel';
}
