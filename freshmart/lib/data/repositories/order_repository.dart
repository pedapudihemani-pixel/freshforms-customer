import '../../core/network/api_client.dart';
import '../../core/network/api_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/token_storage.dart';
import '../models/address_model.dart';
import '../models/cart_item_model.dart';
import '../models/delivery_slot_model.dart';
import '../models/order_model.dart';
import '../models/paginated_result.dart';
import '../models/product_model.dart';
import 'cart_repository.dart';

/// Customer orders, delivery slots, and payments.
class OrderRepository {
  OrderRepository({ApiClient? client}) : _client = client ?? ApiClient.instance;
  final ApiClient _client;

  /// Tracks order IDs whose backend transaction rolled back on `POST /orders`
  /// (`Order "<id>" not found.`) so subsequent polling does not spam 404s.
  static final Set<String> _uncommittedOrderIds = <String>{};

  /// Cached delivery slots by ID from `GET /delivery-slots?includeInactive=true`.
  static final Map<String, DeliverySlotModel> _slotsById =
      <String, DeliverySlotModel>{};

  /// Looks up a delivery slot name by its ID.
  static String? slotNameForId(String id) => _slotsById[id]?.name;

  /// Maps the checkout UI's payment label to the API enum.
  static String paymentMethodFor(String display) {
    final d = display.toLowerCase();
    if (d.contains('upi')) return 'UPI';
    if (d.contains('card')) return 'CARD';
    if (d.contains('net')) return 'NETBANKING';
    if (d.contains('wallet')) return 'WALLET';
    return 'COD';
  }

  /// GET /store-settings
  Future<Map<String, dynamic>> getStoreSettings() async {
    final res = await _client.get(
      CustomerEndpoints.storeSettings,
      auth: false,
    );
    return res.dataMap;
  }

  /// GET /delivery-slots?includeInactive=true
  Future<List<DeliverySlotModel>> getDeliverySlots({
    bool includeInactive = true,
  }) async {
    final res = await _client.get(
      CustomerEndpoints.deliverySlots,
      auth: false,
      query: {'includeInactive': includeInactive},
    );
    final list = res.data is List
        ? res.data as List
        : (res.data is Map && (res.data as Map)['items'] is List
            ? (res.data as Map)['items'] as List
            : const []);
    final slots = list
        .whereType<Map>()
        .map((m) => DeliverySlotModel.fromJson(Map<String, dynamic>.from(m)))
        .where((s) => includeInactive || s.isActive)
        .toList();
    for (final s in slots) {
      if (s.id.isNotEmpty) {
        _slotsById[s.id] = s;
      }
    }
    return slots;
  }

  /// POST /payments
  Future<Map<String, dynamic>> initiatePayment({
    required String orderId,
    required String method,
  }) async {
    final res = await _client.post(
      CustomerEndpoints.payments,
      data: {
        'orderId': orderId,
        'method': method,
      },
    );
    return res.dataMap;
  }

  /// POST /payments/razorpay/create-order
  Future<Map<String, dynamic>> createRazorpayOrder({
    required String orderId,
  }) async {
    final res = await _client.post(
      CustomerEndpoints.razorpayCreateOrder,
      data: {'orderId': orderId},
    );
    return res.dataMap;
  }

  /// POST /payments/razorpay/verify
  Future<Map<String, dynamic>> verifyRazorpayPayment({
    required String orderId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) async {
    final res = await _client.post(
      CustomerEndpoints.razorpayVerify,
      data: {
        'orderId': orderId,
        'razorpayOrderId': razorpayOrderId,
        'razorpayPaymentId': razorpayPaymentId,
        'razorpaySignature': razorpaySignature,
      },
    );
    return res.dataMap;
  }

  /// GET /payments/{id}
  Future<Map<String, dynamic>> getPaymentById(String id) async {
    final res = await _client.get(CustomerEndpoints.payment(id));
    return res.dataMap;
  }

  Future<String> _currentUserKey() async {
    final userJson = await TokenStorage.instance.readUserJson();
    final id = (userJson?['id'] ?? '').toString().trim();
    final customerId = (userJson?['customerId'] ?? '').toString().trim();
    final email = (userJson?['email'] ?? '').toString().trim().toLowerCase();
    if (id.isNotEmpty) return id;
    if (customerId.isNotEmpty) return customerId;
    if (email.isNotEmpty) return email;
    return 'default';
  }

  Future<bool> isCurrentUserBusiness() async {
    final userJson = await TokenStorage.instance.readUserJson();
    if (userJson == null) return false;
    final type = (userJson['accountType'] ?? '').toString().toUpperCase();
    final roles = userJson['roles'];
    final isRoleBiz = roles is List &&
        roles.any((r) => r.toString().toUpperCase() == 'BUSINESS');
    final bizId = (userJson['businessAccountId'] ?? '').toString();
    return type == 'BUSINESS' || isRoleBiz || bizId.isNotEmpty;
  }

  bool _sameOrderId(OrderModel a, OrderModel b) {
    final cleanA =
        a.id.replaceFirst(RegExp(r'^ORD-', caseSensitive: false), '');
    final cleanB =
        b.id.replaceFirst(RegExp(r'^ORD-', caseSensitive: false), '');
    if (a.id == b.id) return true;
    if (a.remoteId.isNotEmpty &&
        (a.remoteId == b.remoteId || a.remoteId == b.id || a.remoteId == cleanB)) {
      return true;
    }
    if (b.remoteId.isNotEmpty &&
        (b.remoteId == a.id || b.remoteId == cleanA)) {
      return true;
    }
    if (cleanA.isNotEmpty && cleanA == cleanB) return true;
    return false;
  }

  Future<List<OrderModel>> _readPersistedOrders({
    ProductLookup? lookup,
  }) async {
    final key = await _currentUserKey();
    final rawList = await TokenStorage.instance.readUserOrdersJson(key);
    return rawList
        .map((json) => OrderModel.fromJson(
              json,
              productLookup: lookup,
              slotLookup: slotNameForId,
            ))
        .toList();
  }

  Future<OrderModel?> _findPersistedOrder(
    String id, {
    ProductLookup? lookup,
  }) async {
    final clean = id.replaceFirst(RegExp(r'^ORD-', caseSensitive: false), '');
    final list = await _readPersistedOrders(lookup: lookup);
    for (final o in list) {
      final oClean =
          o.id.replaceFirst(RegExp(r'^ORD-', caseSensitive: false), '');
      if (o.id == id ||
          o.remoteId == id ||
          (clean.isNotEmpty &&
              (o.id == clean || o.remoteId == clean || oClean == clean))) {
        return o;
      }
    }
    return null;
  }

  Future<void> _savePersistedOrder(OrderModel order) async {
    final key = await _currentUserKey();
    final existing = await _readPersistedOrders();
    final updated = <OrderModel>[];
    var replaced = false;
    for (final item in existing) {
      if (_sameOrderId(item, order)) {
        if (!replaced) {
          updated.add(order);
          replaced = true;
        }
      } else {
        updated.add(item);
      }
    }
    if (!replaced) {
      updated.insert(0, order);
    }
    updated.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    await TokenStorage.instance.saveUserOrdersJson(
      key,
      updated.map((o) => o.toJson()).toList(),
    );
  }

  static final Map<String, AddressModel> _addressesById =
      <String, AddressModel>{};

  /// GET /addresses/{id}
  Future<AddressModel?> _getAddressById(String id) async {
    if (id.isEmpty) return null;
    final cached = _addressesById[id];
    if (cached != null) return cached;
    try {
      final res = await _client.get(CustomerEndpoints.address(id));
      if (res.dataMap.isNotEmpty) {
        final addr = AddressModel.fromJson(res.dataMap);
        _addressesById[id] = addr;
        return addr;
      }
    } catch (_) {}
    return null;
  }

  /// POST /orders – the order is built from the server cart, then initiates
  /// payment via POST /payments.
  Future<OrderModel> placeOrder({
    required String addressId,
    required String paymentMethod,
    String? paymentMethodDisplay,
    String? couponCode,
    String? deliverySlotId,
    required String idempotencyKey,
    ProductLookup? lookup,
    AddressModel? fallbackAddress,
    List<CartItemModel>? fallbackItems,
    double fallbackSubtotal = 0,
    double fallbackDiscount = 0,
    double fallbackDeliveryFee = 0,
    double fallbackHandlingFee = 0,
    double fallbackTotal = 0,
  }) async {
    String? slotId = deliverySlotId;
    String slotLabel = '';
    try {
      final slots = await getDeliverySlots();
      if (slotId == null || slotId.isEmpty) {
        if (slots.isNotEmpty) {
          slotId = slots.first.id;
          slotLabel = slots.first.name;
        }
      } else {
        final matched = slots.where((s) => s.id == slotId);
        if (matched.isNotEmpty) {
          slotLabel = matched.first.name;
        }
      }
    } catch (_) {
      // Proceed without deliverySlotId if slots endpoint fails.
    }

    // Fetch current server cart & address from the API before POST /orders
    // (since POST /orders may empty or roll back on the backend).
    ServerCart? serverCart;
    try {
      serverCart = await CartRepository(client: _client).getCart(lookup: lookup);
    } catch (_) {}
    final apiAddress = await _getAddressById(addressId) ?? fallbackAddress;

    final isBusiness = await isCurrentUserBusiness();

    OrderModel order;
    var existsOnServer = true;
    try {
      final ApiResponse res;
      if (isBusiness) {
        final itemsList = (serverCart != null && serverCart.items.isNotEmpty)
            ? serverCart.items
            : (fallbackItems ?? const <CartItemModel>[]);
        final itemsPayload = itemsList.map((it) => {
          'productId': it.product.id,
          'quantity': it.quantity,
        }).toList();

        res = await _client.post(BusinessEndpoints.bulkOrders, data: {
          'items': itemsPayload,
          if (addressId.isNotEmpty) 'addressId': addressId,
          if (slotId != null && slotId.isNotEmpty) 'deliverySlotId': slotId,
          'paymentMethod': paymentMethod,
          if (couponCode != null && couponCode.isNotEmpty)
            'couponCode': couponCode,
          'idempotencyKey': idempotencyKey,
          'orderNotes': 'Business Bulk Order',
        });
      } else {
        res = await _client.post(CustomerEndpoints.orders, data: {
          'addressId': addressId,
          if (slotId != null && slotId.isNotEmpty) 'deliverySlotId': slotId,
          'paymentMethod': paymentMethod,
          if (couponCode != null && couponCode.isNotEmpty)
            'couponCode': couponCode,
          'idempotencyKey': idempotencyKey,
        });
      }
      final data = res.dataMap;
      final Map<String, dynamic> orderJson;
      if (data['order'] is Map) {
        orderJson = Map<String, dynamic>.from(data['order'] as Map);
        if ((orderJson['deliveryOtp'] == null ||
                orderJson['deliveryOtp'].toString().isEmpty) &&
            data['deliveryOtp'] != null) {
          orderJson['deliveryOtp'] = data['deliveryOtp'];
        }
      } else {
        orderJson = data;
      }
      order = OrderModel.fromJson(
        orderJson,
        productLookup: lookup,
        slotLookup: slotNameForId,
        fallbackAddress: apiAddress,
        fallbackItems: (serverCart != null && serverCart.items.isNotEmpty)
            ? serverCart.items
            : fallbackItems,
        fallbackEstimatedDeliveryTime: slotLabel,
      );
      if (order.estimatedDeliveryTime.isEmpty && slotLabel.isNotEmpty) {
        order = order.copyWith(estimatedDeliveryTime: slotLabel);
      }
    } on ApiException catch (e) {
      // The backend's POST /api/v1/orders creates the Order inside a DB
      // transaction and calls getOrderById(id) before commit, returning:
      // `404: Order "<id>" not found.`
      final match = RegExp(
        r'Order\s+"?([0-9a-fA-F\-]+)"?\s+not found',
        caseSensitive: false,
      ).firstMatch(e.message);
      if (match == null) rethrow;

      existsOnServer = false;
      final rawId = match.group(1)!;
      final clean = rawId.replaceAll('-', '');
      final shortCode = clean.length >= 8
          ? 'ORD-${clean.substring(0, 8).toUpperCase()}'
          : 'ORD-$clean';
      _uncommittedOrderIds
        ..add(rawId)
        ..add(shortCode);
      final hasServerCart = serverCart != null && serverCart.items.isNotEmpty;
      final now = DateTime.now();
      order = OrderModel(
        id: shortCode,
        remoteId: rawId,
        items: hasServerCart ? serverCart.items : (fallbackItems ?? const []),
        subtotal: hasServerCart ? serverCart.subtotal : fallbackSubtotal,
        discount: hasServerCart ? serverCart.discount : fallbackDiscount,
        deliveryFee:
            hasServerCart ? serverCart.deliveryCharge : fallbackDeliveryFee,
        handlingFee: hasServerCart ? serverCart.tax : fallbackHandlingFee,
        tax: hasServerCart ? serverCart.tax : fallbackHandlingFee,
        total: hasServerCart ? serverCart.total : fallbackTotal,
        address: apiAddress ??
            AddressModel(
              id: addressId,
              title: '',
              recipientName: '',
              phone: '',
              houseNumber: '',
              streetAddress: '',
              city: '',
              postalCode: '',
            ),
        paymentMethod:
            paymentMethodDisplay != null && paymentMethodDisplay.isNotEmpty
                ? paymentMethodDisplay
                : OrderModel.paymentDisplayName(paymentMethod),
        paymentStatus: paymentMethod == 'COD' ? 'PENDING' : 'PAID',
        status: OrderStatus.placed,
        statusRaw: 'PENDING',
        createdAt: now,
        estimatedDeliveryTime: slotLabel,
        statusHistory: [
          {
            'status': 'PENDING',
            'toStatus': 'PENDING',
            'note': slotLabel.isNotEmpty ? 'Delivery slot: $slotLabel' : '',
            'createdAt': now.toIso8601String(),
          },
        ],
      );
    }

    if (existsOnServer && order.remoteId.isNotEmpty) {
      try {
        await initiatePayment(orderId: order.remoteId, method: paymentMethod);
      } catch (_) {
        // Best-effort payment initiation record.
      }
      try {
        order = await getOrder(
          order.remoteId,
          lookup: lookup,
          previous: order,
        );
      } catch (_) {}
      if (order.deliveryOtp.isEmpty && order.remoteId.isNotEmpty) {
        try {
          final otp = await getDeliveryOtp(order.remoteId);
          if (otp.isNotEmpty) {
            order = order.copyWith(deliveryOtp: otp);
          }
        } catch (_) {}
      }
    }
    await _savePersistedOrder(order);
    return order;
  }

  /// Enriches orders that do not have embedded items or full address by calling
  /// `GET /orders/{id}/items` and `GET /addresses/{addressId}`.
  Future<List<OrderModel>> _enrichOrdersWithItems(
    List<OrderModel> orders, {
    ProductLookup? lookup,
  }) async {
    if (orders.isEmpty) return orders;
    return Future.wait(
      orders.map((order) async {
        OrderModel updated = order;
        if (updated.address.id.isNotEmpty &&
            (updated.address.fullAddress.isEmpty ||
                updated.address.latitude == null ||
                updated.address.longitude == null)) {
          final addr = await _getAddressById(updated.address.id);
          if (addr != null) {
            updated = updated.copyWith(address: addr);
          }
        }
        if (updated.items.isNotEmpty || updated.apiId.isEmpty) return updated;
        final cleanId = updated.apiId
            .replaceFirst(RegExp(r'^ORD-', caseSensitive: false), '');
        if (_uncommittedOrderIds.contains(cleanId) ||
            _uncommittedOrderIds.contains(updated.apiId)) {
          return updated;
        }
        try {
          final items = await getOrderItems(updated.apiId, lookup: lookup);
          if (items.isNotEmpty) {
            updated = updated.copyWith(items: items);
          }
        } catch (_) {}
        return updated;
      }),
    );
  }

  Future<void> _ensureDeliverySlotsLoaded() async {
    if (_slotsById.isNotEmpty) return;
    try {
      await getDeliverySlots(includeInactive: true);
    } catch (_) {}
  }

  /// `GET /customers/me/orders`
  Future<List<OrderModel>> getCustomerOrders({ProductLookup? lookup}) async {
    await _ensureDeliverySlotsLoaded();
    final res = await _client.get(CustomerEndpoints.myCustomerOrders);
    final result = PaginatedResult.fromResponse(
      res.data,
      res.meta,
      (json) => OrderModel.fromJson(
        json,
        productLookup: lookup,
        slotLookup: slotNameForId,
      ),
    );
    return _enrichOrdersWithItems(result.items, lookup: lookup);
  }

  /// `GET /orders/my-orders` (all pages, newest first), with fallback to
  /// `GET /customers/me/orders` and persisted customer orders.
  Future<List<OrderModel>> getMyOrders({
    ProductLookup? lookup,
    int maxPages = 10,
  }) async {
    await _ensureDeliverySlotsLoaded();
    final serverOrders = <OrderModel>[];
    var page = 1;
    try {
      while (true) {
        final res = await _client.get(
          CustomerEndpoints.myOrders,
          query: {
            'page': page,
            'limit': 50,
          },
        );
        final result = PaginatedResult.fromResponse(
          res.data,
          res.meta,
          (json) => OrderModel.fromJson(
            json,
            productLookup: lookup,
            slotLookup: slotNameForId,
          ),
        );
        serverOrders.addAll(result.items);
        if (!result.hasMore || result.items.isEmpty || page >= maxPages) break;
        page++;
      }
    } catch (_) {
      try {
        final res = await _client.get(CustomerEndpoints.myOrders);
        final result = PaginatedResult.fromResponse(
          res.data,
          res.meta,
          (json) => OrderModel.fromJson(
            json,
            productLookup: lookup,
            slotLookup: slotNameForId,
          ),
        );
        serverOrders.addAll(result.items);
      } catch (_) {}
    }

    if (serverOrders.isEmpty) {
      try {
        final customerOrders = await getCustomerOrders(lookup: lookup);
        serverOrders.addAll(customerOrders);
      } catch (_) {}
    }

    final enrichedServer =
        await _enrichOrdersWithItems(serverOrders, lookup: lookup);
    final persisted = await _readPersistedOrders(lookup: lookup);

    final merged = <OrderModel>[...enrichedServer];
    for (final p in persisted) {
      final existsInServer =
          merged.any((s) => _sameOrderId(s, p));
      if (!existsInServer) {
        final cleanId =
            p.id.replaceFirst(RegExp(r'^ORD-', caseSensitive: false), '');
        if (cleanId.isNotEmpty) _uncommittedOrderIds.add(cleanId);
        if (p.remoteId.isNotEmpty) _uncommittedOrderIds.add(p.remoteId);
        _uncommittedOrderIds.add(p.id);
        merged.add(p);
      }
    }

    merged.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (merged.isNotEmpty) {
      final key = await _currentUserKey();
      await TokenStorage.instance.saveUserOrdersJson(
        key,
        merged.map((o) => o.toJson()).toList(),
      );
    }
    return merged;
  }

  /// GET /orders/{id}/items
  Future<List<CartItemModel>> getOrderItems(
    String id, {
    ProductLookup? lookup,
  }) async {
    final res = await _client.get(CustomerEndpoints.orderItems(id));
    final list = res.data is List
        ? res.data as List
        : (res.data is Map && (res.data as Map)['items'] is List
            ? (res.data as Map)['items'] as List
            : const []);
    String s(dynamic v) => v == null ? '' : v.toString();
    double n(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
    Map<String, dynamic>? m(dynamic v) =>
        v is Map ? Map<String, dynamic>.from(v) : null;

    return list.whereType<Map>().map((raw) {
      final it = Map<String, dynamic>.from(raw);
      final prod = m(it['product']) ?? const <String, dynamic>{};
      final productId = s(it['productId'] ?? prod['id'] ?? it['id']);
      final unitPrice =
          n(it['unitPrice'] ?? it['price'] ?? prod['price'] ?? it['totalPrice']);
      final known = lookup?.call(productId);
      final parsedProd = prod.isNotEmpty ? ProductModel.fromJson(prod) : null;
      final product = known ??
          (parsedProd != null && parsedProd.name.isNotEmpty
              ? parsedProd
              : ProductModel(
                  id: productId,
                  name: s(it['productName'] ?? it['name'] ?? prod['name']),
                  categoryId: s(it['categoryId'] ?? prod['categoryId']),
                  subcategory: '',
                  price: unitPrice,
                  originalPrice: n(it['mrp'] ?? prod['mrp']) > 0
                      ? n(it['mrp'] ?? prod['mrp'])
                      : unitPrice,
                  unit: s(it['unit'] ?? prod['unit']),
                  description: s(it['description'] ?? prod['description']),
                  imageUrl: s(it['imageUrl'] ??
                      it['productImage'] ??
                      prod['imageUrl']),
                ));
      final qty = n(it['quantity'] ?? it['qty']).toInt();
      final itemStatus = s(it['status']).toUpperCase();
      final isItemCancelled =
          it['isCancelled'] == true || itemStatus == 'CANCELLED';
      final cancelReason =
          s(it['cancelReason']).isNotEmpty ? s(it['cancelReason']) : null;
      final cancelledAt = it['cancelledAt'] != null
          ? DateTime.tryParse(s(it['cancelledAt']))
          : null;

      return CartItemModel(
        product: unitPrice > 0 ? product.copyWith(price: unitPrice) : product,
        quantity: qty > 0 ? qty : 1,
        id: s(it['id']).isEmpty ? null : s(it['id']),
        isCancelled: isItemCancelled,
        status: isItemCancelled
            ? 'CANCELLED'
            : (itemStatus.isNotEmpty ? itemStatus : 'ACTIVE'),
        cancelReason: cancelReason,
        cancelledAt: cancelledAt,
      );
    }).toList();
  }

  /// GET /orders/{id}/cancelled-items (or /price-summary)
  Future<Map<String, dynamic>> getCancelledItemsSummary(String id) async {
    final res = await _client.get(CustomerEndpoints.cancelledItemsSummary(id));
    return res.dataMap;
  }

  /// GET /orders/{id}/tracking
  Future<Map<String, dynamic>> getOrderTracking(String id) async {
    final res = await _client.get(CustomerEndpoints.orderTracking(id));
    return res.dataMap;
  }

  /// GET /orders/{id}/otp – the order's 4-digit delivery OTP (customer/admin
  /// only). Returns an empty string when the backend has none.
  Future<String> getDeliveryOtp(String id) async {
    final targetId = id.replaceFirst(RegExp(r'^ORD-', caseSensitive: false), '');
    final res = await _client.get(CustomerEndpoints.orderOtp(targetId));
    final raw = (res.dataMap['deliveryOtp'] ?? res.dataMap['otp'] ?? '')
        .toString()
        .replaceAll(RegExp(r'\D'), '');
    return raw.length >= 4 ? raw.substring(0, 4) : raw;
  }

  /// GET /orders/{id}/status-history
  Future<List<Map<String, dynamic>>> getOrderStatusHistory(String id) async {
    final res = await _client.get(CustomerEndpoints.orderStatusHistory(id));
    final list = res.data is List
        ? res.data as List
        : (res.data is Map && (res.data as Map)['history'] is List
            ? (res.data as Map)['history'] as List
            : (res.data is Map && (res.data as Map)['items'] is List
                ? (res.data as Map)['items'] as List
                : const []));
    return list
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
  }

  /// GET /orders/{id} merged with GET /orders/{id}/items,
  /// GET /orders/{id}/tracking, and GET /orders/{id}/status-history.
  Future<OrderModel> getOrder(
    String id, {
    ProductLookup? lookup,
    OrderModel? previous,
  }) async {
    final resolvedPrev =
        previous ?? await _findPersistedOrder(id, lookup: lookup);
    final targetId = (resolvedPrev != null && resolvedPrev.remoteId.isNotEmpty)
        ? resolvedPrev.remoteId
        : id.replaceFirst(RegExp(r'^ORD-', caseSensitive: false), '');

    if (_uncommittedOrderIds.contains(targetId) && resolvedPrev != null) {
      return resolvedPrev;
    }

    await _ensureDeliverySlotsLoaded();

    Map<String, dynamic>? detailMap;
    try {
      final res = await _client.get(CustomerEndpoints.order(targetId));
      detailMap = Map<String, dynamic>.from(res.dataMap);
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        _uncommittedOrderIds.add(targetId);
        if (resolvedPrev != null) return resolvedPrev;
      }
      if (resolvedPrev == null) rethrow;
    } catch (_) {
      if (resolvedPrev != null) return resolvedPrev;
      rethrow;
    }

    final results = await Future.wait<dynamic>([
      getOrderItems(targetId, lookup: lookup)
          .catchError((_) => const <CartItemModel>[]),
      getOrderTracking(targetId)
          .catchError((_) => const <String, dynamic>{}),
      getOrderStatusHistory(targetId)
          .catchError((_) => const <Map<String, dynamic>>[]),
    ]);

    final fetchedItems = results[0] as List<CartItemModel>;
    final tracking = results[1] as Map<String, dynamic>;
    final history = results[2] as List<Map<String, dynamic>>;

    final json = detailMap ?? <String, dynamic>{
      if (resolvedPrev != null) ...{
        'id': resolvedPrev.remoteId.isNotEmpty
            ? resolvedPrev.remoteId
            : targetId,
        'orderNumber': resolvedPrev.id,
        'subtotal': resolvedPrev.subtotal,
        'discount': resolvedPrev.discount,
        'deliveryCharge': resolvedPrev.deliveryFee,
        'tax': resolvedPrev.tax,
        'total': resolvedPrev.total,
        'paymentMethod': resolvedPrev.paymentMethod,
        'paymentStatus': resolvedPrev.paymentStatus,
        'status': resolvedPrev.statusRaw.isNotEmpty
            ? resolvedPrev.statusRaw
            : resolvedPrev.status.toApiStatus,
        'createdAt': resolvedPrev.createdAt.toIso8601String(),
        if (resolvedPrev.deliveryOtp.isNotEmpty)
          'deliveryOtp': resolvedPrev.deliveryOtp,
        if (resolvedPrev.estimatedDeliveryTime.isNotEmpty)
          'estimatedDeliveryTime': resolvedPrev.estimatedDeliveryTime,
      }
    };

    // Merge live delivery tracking info.
    if (tracking.isNotEmpty) {
      json['tracking'] = tracking;
      for (final key in [
        'deliveryPartner',
        'deliveryPersonnel',
        'deliveryAssignment',
        'driver',
        'driverId',
        'driverName',
        'driverPhone',
        'driverEmail',
        'driverProfileImage',
        'driverVehicle',
        'deliveryPersonnelId',
        'deliveryPersonnelName',
        'deliveryPersonnelPhone',
        'deliveryPersonnelProfileImage',
        'driverLocation',
        'estimatedDeliveryAt',
        'estimatedDeliveryTime',
        'address',
        'deliveryAddress',
        'addressId',
      ]) {
        if (json[key] == null && tracking[key] != null) {
          json[key] = tracking[key];
        }
      }
    } else if (resolvedPrev != null && resolvedPrev.tracking.isNotEmpty) {
      json['tracking'] = resolvedPrev.tracking;
    }

    // Enrich delivery assignment / personnel from backend if IDs are provided.
    final assignmentId = (json['deliveryAssignmentId'] ??
            tracking['deliveryAssignmentId'] ??
            (json['deliveryAssignment'] is Map
                ? (json['deliveryAssignment'] as Map)['id']
                : null) ??
            '')
        .toString()
        .trim();
    if (json['deliveryAssignment'] is! Map) {
      final lookupId = assignmentId.isNotEmpty ? assignmentId : targetId;
      if (lookupId.isNotEmpty) {
        try {
          final assignRes = await _client
              .get(CustomerEndpoints.deliveryAssignment(lookupId));
          if (assignRes.dataMap.isNotEmpty) {
            json['deliveryAssignment'] = assignRes.dataMap;
          }
        } catch (_) {}
      }
    }

    final personnelId = (json['deliveryPersonnelId'] ??
            json['deliveryPartnerId'] ??
            json['driverId'] ??
            tracking['deliveryPersonnelId'] ??
            tracking['deliveryPartnerId'] ??
            tracking['driverId'] ??
            (json['deliveryAssignment'] is Map
                ? ((json['deliveryAssignment'] as Map)['deliveryPersonnelId'] ??
                    (json['deliveryAssignment'] as Map)['driverId'])
                : null) ??
            (json['driver'] is Map ? (json['driver'] as Map)['id'] : null) ??
            '')
        .toString()
        .trim();
    final currentPersonPhoto = (json['deliveryPersonnel'] is Map
            ? (json['deliveryPersonnel'] as Map)['profileImage']
            : null) ??
        json['driverProfileImage'] ??
        json['deliveryPersonnelProfileImage'];
    if (personnelId.isNotEmpty &&
        (json['deliveryPersonnel'] is! Map || currentPersonPhoto == null)) {
      try {
        final personRes =
            await _client.get(CustomerEndpoints.deliveryPerson(personnelId));
        if (personRes.dataMap.isNotEmpty) {
          json['deliveryPersonnel'] = personRes.dataMap;
        }
      } catch (_) {}
    }

    // Resolve full delivery address from GET /addresses/{addressId} when needed.
    AddressModel? resolvedAddress = resolvedPrev?.address;
    final addrId = (json['addressId'] ??
            tracking['addressId'] ??
            resolvedPrev?.address.id ??
            '')
        .toString()
        .trim();
    final hasEmbeddedCoords = json['address'] is Map &&
        (json['address'] as Map)['latitude'] != null &&
        (json['address'] as Map)['longitude'] != null;
    if (addrId.isNotEmpty &&
        !hasEmbeddedCoords &&
        (resolvedAddress == null ||
            resolvedAddress.latitude == null ||
            resolvedAddress.longitude == null ||
            resolvedAddress.fullAddress.isEmpty)) {
      final fetchedAddr = await _getAddressById(addrId);
      if (fetchedAddr != null) {
        resolvedAddress = fetchedAddr;
        if (json['address'] is! Map) {
          json['address'] = fetchedAddr.toJson();
        }
      }
    }

    // Merge latest status from GET /orders/{id}/status-history when present.
    if (history.isNotEmpty) {
      json['statusHistory'] = history;
      final latest = history.last;
      final latestStatus =
          (latest['toStatus'] ?? latest['status'] ?? '').toString();
      if (latestStatus.isNotEmpty &&
          (json['status'] == null || json['status'].toString().isEmpty)) {
        json['status'] = latestStatus;
      }
    } else if (resolvedPrev != null && resolvedPrev.statusHistory.isNotEmpty) {
      json['statusHistory'] = resolvedPrev.statusHistory;
    }

    final result = OrderModel.fromJson(
      json,
      productLookup: lookup,
      slotLookup: slotNameForId,
      fallbackAddress: resolvedAddress,
      latestItems: fetchedItems.isNotEmpty ? fetchedItems : null,
      fallbackItems: resolvedPrev?.items,
      fallbackId: resolvedPrev?.id,
      fallbackEstimatedDeliveryTime: resolvedPrev?.estimatedDeliveryTime,
    );
    await _savePersistedOrder(result);
    return result;
  }

  /// `POST /orders/{id}/cancel`
  Future<OrderModel?> cancelOrder(
    String id, {
    String reason = 'Customer requested order cancellation before dispatch',
    ProductLookup? lookup,
    OrderModel? previous,
  }) async {
    final existing = previous ?? await _findPersistedOrder(id, lookup: lookup);
    final targetId = (existing != null && existing.remoteId.isNotEmpty)
        ? existing.remoteId
        : id.replaceFirst(RegExp(r'^ORD-', caseSensitive: false), '');

    try {
      await _client.post(
        CustomerEndpoints.cancelOrder(targetId),
        data: {'reason': reason},
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        _uncommittedOrderIds.add(targetId);
      } else {
        rethrow;
      }
    }

    if (existing != null) {
      final nowIso = DateTime.now().toIso8601String();
      final cancelled = existing.copyWith(
        status: OrderStatus.cancelled,
        statusRaw: 'CANCELLED',
        statusHistory: [
          ...existing.statusHistory,
          {
            'status': 'CANCELLED',
            'toStatus': 'CANCELLED',
            'reason': reason,
            'note': reason,
            'createdAt': nowIso,
          },
        ],
        tracking: {
          ...existing.tracking,
          'status': 'CANCELLED',
          'cancelReason': reason,
          'reason': reason,
        },
      );
      await _savePersistedOrder(cancelled);
      return cancelled;
    }
    return null;
  }
}
