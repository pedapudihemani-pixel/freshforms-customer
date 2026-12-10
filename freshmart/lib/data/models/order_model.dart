import 'package:equatable/equatable.dart';
import 'address_model.dart';
import 'cart_item_model.dart';
import 'product_model.dart';

enum OrderStatus {
  placed,
  confirmed,
  preparing,
  outForDelivery,
  delivered,
  cancelled;

  String get displayName {
    switch (this) {
      case OrderStatus.placed:
        return 'Order Placed';
      case OrderStatus.confirmed:
        return 'Confirmed';
      case OrderStatus.preparing:
        return 'Preparing Items';
      case OrderStatus.outForDelivery:
        return 'Out for Delivery';
      case OrderStatus.delivered:
        return 'Delivered';
      case OrderStatus.cancelled:
        return 'Cancelled';
    }
  }

  int get stepIndex {
    switch (this) {
      case OrderStatus.placed:
        return 0;
      case OrderStatus.confirmed:
        return 1;
      case OrderStatus.preparing:
        return 2;
      case OrderStatus.outForDelivery:
        return 3;
      case OrderStatus.delivered:
        return 4;
      case OrderStatus.cancelled:
        return -1;
    }
  }

  /// Maps backend order statuses to the app's tracking steps.
  static OrderStatus fromApi(String? raw) {
    switch ((raw ?? '').toUpperCase()) {
      case 'PENDING':
      case 'PLACED':
        return OrderStatus.placed;
      case 'CONFIRMED':
        return OrderStatus.confirmed;
      case 'PROCESSING':
      case 'PREPARING':
      case 'PACKED':
      case 'READY_FOR_PICKUP':
      case 'ASSIGNED':
        return OrderStatus.preparing;
      case 'PICKED_UP':
      case 'OUT_FOR_DELIVERY':
      case 'IN_TRANSIT':
        return OrderStatus.outForDelivery;
      case 'DELIVERED':
      case 'COMPLETED':
        return OrderStatus.delivered;
      case 'CANCELLED':
      case 'CANCELED':
      case 'FAILED_DELIVERY':
      case 'RETURNED':
      case 'REFUNDED':
        return OrderStatus.cancelled;
      default:
        return OrderStatus.placed;
    }
  }

  /// Maps app [OrderStatus] to the backend status enum for `PATCH /orders/{id}/status`.
  String get toApiStatus {
    switch (this) {
      case OrderStatus.placed:
        return 'PENDING';
      case OrderStatus.confirmed:
        return 'CONFIRMED';
      case OrderStatus.preparing:
        return 'PROCESSING';
      case OrderStatus.outForDelivery:
        return 'OUT_FOR_DELIVERY';
      case OrderStatus.delivered:
        return 'DELIVERED';
      case OrderStatus.cancelled:
        return 'CANCELLED';
    }
  }
}

class OrderModel extends Equatable {
  final String id;
  final List<CartItemModel> items;
  final double subtotal;
  final double discount;
  final double deliveryFee;
  final double handlingFee;
  final double total;
  final AddressModel address;
  final String paymentMethod; // "UPI", "Cash on Delivery", "Card"
  final OrderStatus status;
  final DateTime createdAt;
  final String estimatedDeliveryTime; // e.g. "12-18 mins"
  final String deliveryPartnerName;
  final String deliveryPartnerPhone;
  final String deliveryPartnerVehicle;
  final String deliveryPartnerPhoto;

  // ── Fields populated from the backend ─────────────────────────────────────
  /// Server ID used for API calls (`id` holds the display order number).
  final String remoteId;
  final String statusRaw;
  final String paymentStatus;
  final double tax;
  final List<Map<String, dynamic>> statusHistory;
  final Map<String, dynamic> tracking;

  /// 4-digit code the customer tells the delivery partner at the door
  /// (deliveryOtp from POST /orders, GET /orders/my-orders, GET /orders/:id).
  final String deliveryOtp;

  // ── Partial / Single Item Cancellation & Recalculation Fields ───────────
  final bool hasCancelledItems;
  final double originalTotalAmount;
  final double cancelledItemsAmount;
  final int activeItemsCount;
  final int cancelledItemsCount;
  final Map<String, dynamic>? codSummary;
  final Map<String, dynamic>? refundSummary;
  final Map<String, dynamic>? priceAdjustmentSummary;

  List<CartItemModel> get activeItems =>
      items.where((i) => !i.isCancelled).toList();
  List<CartItemModel> get cancelledItems =>
      items.where((i) => i.isCancelled).toList();

  /// Server ID when available, otherwise the display id.
  String get apiId => remoteId.isNotEmpty ? remoteId : id;

  /// Backend statuses that mean the delivery partner already has the order.
  static const Set<String> _pickedUpStatuses = {
    'PICKED_UP',
    'OUT_FOR_DELIVERY',
    'IN_TRANSIT',
    'NEAR_DESTINATION',
    'ARRIVING',
    'NEARBY',
    'DELIVERED',
    'COMPLETED',
  };

  /// 	rue once the delivery partner has picked the order up (current status,
  /// the status history, or the delivery assignment says so).
  bool get isPickedUp {
    if (status == OrderStatus.outForDelivery ||
        status == OrderStatus.delivered) {
      return true;
    }
    bool hit(Object? v) =>
        _pickedUpStatuses.contains((v ?? '').toString().trim().toUpperCase());
    if (hit(statusRaw)) return true;
    for (final entry in statusHistory) {
      if (hit(entry['toStatus']) || hit(entry['status'])) return true;
    }
    if (hit(tracking['status']) || hit(tracking['assignmentStatus'])) {
      return true;
    }
    final assignment = tracking['deliveryAssignment'];
    if (assignment is Map && hit(assignment['status'])) return true;
    return false;
  }

  /// Customers may cancel only before pickup (and only while the order is
  /// still open). The backend remains the final authority on the rule.
  bool get canCancel =>
      status != OrderStatus.cancelled &&
      status != OrderStatus.delivered &&
      !isPickedUp;

  /// The OTP is only useful while the order is still on its way.
  bool get showsDeliveryOtp =>
      status != OrderStatus.cancelled &&
      status != OrderStatus.delivered;

  const OrderModel({
    required this.id,
    required this.items,
    required this.subtotal,
    required this.discount,
    required this.deliveryFee,
    required this.handlingFee,
    required this.total,
    required this.address,
    required this.paymentMethod,
    required this.status,
    required this.createdAt,
    this.estimatedDeliveryTime = '',
    this.deliveryPartnerName = '',
    this.deliveryPartnerPhone = '',
    this.deliveryPartnerVehicle = '',
    this.deliveryPartnerPhoto = '',
    this.remoteId = '',
    this.statusRaw = '',
    this.paymentStatus = '',
    this.tax = 0,
    this.statusHistory = const [],
    this.tracking = const {},
    this.deliveryOtp = '',
    this.hasCancelledItems = false,
    this.originalTotalAmount = 0,
    this.cancelledItemsAmount = 0,
    this.activeItemsCount = 0,
    this.cancelledItemsCount = 0,
    this.codSummary,
    this.refundSummary,
    this.priceAdjustmentSummary,
  });

  static String paymentDisplayName(String raw) {
    switch (raw.toUpperCase()) {
      case 'COD':
        return 'Cash on Delivery';
      case 'UPI':
        return 'UPI';
      case 'CARD':
        return 'Credit/Debit Card';
      case 'NETBANKING':
        return 'Net Banking';
      case 'WALLET':
        return 'Wallet';
      default:
        return raw;
    }
  }

  /// Parses an order from the /orders endpoints.
  ///
  /// [productLookup] enriches order items with catalog data (mrp, unit…).
  /// [fallbackAddress] / [fallbackItems] are used when the response omits
  /// them (e.g. the create-order response).
  factory OrderModel.fromJson(
    Map<String, dynamic> json, {
    ProductModel? Function(String productId)? productLookup,
    String? Function(String slotId)? slotLookup,
    AddressModel? fallbackAddress,
    List<CartItemModel>? latestItems,
    List<CartItemModel>? fallbackItems,
    String? fallbackId,
    String? fallbackEstimatedDeliveryTime,
  }) {
    String s(dynamic v) => v == null ? '' : v.toString();
    double n(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
    Map<String, dynamic>? m(dynamic v) =>
        v is Map ? Map<String, dynamic>.from(v) : null;
    double first(List<String> keys) {
      for (final k in keys) {
        if (json[k] != null) return n(json[k]);
      }
      return 0;
    }

    // Items
    final rawItems = (json['items'] ?? json['orderItems']) is List
        ? ((json['items'] ?? json['orderItems']) as List).whereType<Map>()
        : const Iterable<Map>.empty();
    final items = rawItems.map((raw) {
      final it = Map<String, dynamic>.from(raw);
      final prod = m(it['product']) ?? const <String, dynamic>{};
      final productId = s(it['productId'] ?? prod['id'] ?? it['id']);
      final unitPrice =
          n(it['unitPrice'] ?? it['price'] ?? prod['price'] ?? it['totalPrice']);
      final known = productLookup?.call(productId);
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

    final rawTracking = m(json['tracking']) ?? const <String, dynamic>{};

    // Address (object or snapshot)
    final addrJson = m(json['address']) ??
        m(json['deliveryAddress']) ??
        m(json['shippingAddress']) ??
        m(json['addressSnapshot']) ??
        m(rawTracking['address']) ??
        m(rawTracking['deliveryAddress']);
    double? optDouble(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
    final topLat = optDouble(
      json['deliveryLatitude'] ??
          json['latitude'] ??
          rawTracking['deliveryLatitude'] ??
          rawTracking['customerLatitude'],
    );
    final topLng = optDouble(
      json['deliveryLongitude'] ??
          json['longitude'] ??
          rawTracking['deliveryLongitude'] ??
          rawTracking['customerLongitude'],
    );
    AddressModel address = addrJson != null
        ? AddressModel.fromJson(addrJson)
        : fallbackAddress ??
            AddressModel(
              id: s(json['addressId'] ?? rawTracking['addressId']),
              title: 'Delivery Address',
              recipientName: s(json['recipientName'] ?? json['customerName']),
              phone: s(json['recipientPhone'] ?? json['customerPhone']),
              houseNumber: s(json['addressLine1']),
              streetAddress:
                  s(json['addressLine2'] ?? json['deliveryAddressText']),
              city: s(json['city']),
              postalCode: s(json['postalCode']),
              state: s(json['state']),
              latitude: topLat,
              longitude: topLng,
            );
    if ((address.latitude == null || address.longitude == null) &&
        topLat != null &&
        topLng != null) {
      address = address.copyWith(latitude: topLat, longitude: topLng);
    }
    if (address.id.isEmpty &&
        s(json['addressId'] ?? rawTracking['addressId']).isNotEmpty) {
      address = address.copyWith(
        id: s(json['addressId'] ?? rawTracking['addressId']),
      );
    }

    // Delivery partner (from tracking / assignment if present)
    final partner = m(json['deliveryPartner']) ??
        m(json['deliveryPersonnel']) ??
        m(m(json['deliveryAssignment'])?['deliveryPersonnel']) ??
        m(m(json['deliveryAssignment'])?['driver']) ??
        m(json['driver']) ??
        m(rawTracking['deliveryPartner']) ??
        m(rawTracking['deliveryPersonnel']) ??
        m(rawTracking['driver']) ??
        m(m(rawTracking['deliveryAssignment'])?['deliveryPersonnel']) ??
        m(m(rawTracking['deliveryAssignment'])?['driver']);

    final partnerName = partner != null
        ? [s(partner['firstName']), s(partner['lastName'])]
            .where((x) => x.isNotEmpty)
            .join(' ')
            .ifEmpty(s(partner['name'] ??
                partner['fullName'] ??
                partner['driverName'] ??
                partner['deliveryPersonnelName']))
        : s(json['driverName'] ??
            json['deliveryPersonnelName'] ??
            json['deliveryPartnerName'] ??
            m(json['deliveryAssignment'])?['driverName'] ??
            m(json['deliveryAssignment'])?['deliveryPersonnelName'] ??
            rawTracking['driverName'] ??
            rawTracking['deliveryPersonnelName'] ??
            rawTracking['deliveryPartnerName'] ??
            rawTracking['personnelName']);

    final partnerPhone = partner != null
        ? s(partner['phone'] ?? partner['mobile'] ?? partner['contactNumber'])
        : s(json['driverPhone'] ??
            json['deliveryPersonnelPhone'] ??
            json['deliveryPartnerPhone'] ??
            m(json['deliveryAssignment'])?['driverPhone'] ??
            m(json['deliveryAssignment'])?['deliveryPersonnelPhone'] ??
            rawTracking['driverPhone'] ??
            rawTracking['deliveryPersonnelPhone'] ??
            rawTracking['deliveryPartnerPhone'] ??
            rawTracking['phone']);

    final partnerVehicle = partner != null
        ? [s(partner['vehicleType']), s(partner['vehicleNumber'])]
            .where((x) => x.isNotEmpty)
            .join(' • ')
            .ifEmpty(s(partner['vehicle'] ?? partner['driverVehicle']))
        : s(json['driverVehicle'] ??
            json['vehicle'] ??
            json['deliveryPartnerVehicle'] ??
            m(json['deliveryAssignment'])?['driverVehicle'] ??
            rawTracking['driverVehicle'] ??
            rawTracking['vehicleNumber'] ??
            rawTracking['vehicleType'] ??
            rawTracking['vehicle']);

    final rawPhoto = json['driverProfileImage'] ??
        json['deliveryPersonnelProfileImage'] ??
        m(json['driver'])?['profileImage'] ??
        m(json['deliveryPersonnel'])?['profileImage'] ??
        m(json['deliveryAssignment'])?['driverProfileImage'] ??
        m(json['deliveryAssignment'])?['deliveryPersonnelProfileImage'] ??
        m(m(json['deliveryAssignment'])?['driver'])?['profileImage'] ??
        m(m(json['deliveryAssignment'])?['deliveryPersonnel'])?['profileImage'] ??
        rawTracking['driverProfileImage'] ??
        rawTracking['deliveryPersonnelProfileImage'] ??
        m(rawTracking['driver'])?['profileImage'] ??
        m(rawTracking['deliveryPersonnel'])?['profileImage'] ??
        m(rawTracking['deliveryAssignment'])?['driverProfileImage'] ??
        m(rawTracking['deliveryAssignment'])?['deliveryPersonnelProfileImage'] ??
        m(m(rawTracking['deliveryAssignment'])?['driver'])?['profileImage'] ??
        m(m(rawTracking['deliveryAssignment'])?['deliveryPersonnel'])?['profileImage'] ??
        m(rawTracking['driverLocation'])?['profileImage'] ??
        (partner != null
            ? (partner['profileImage'] ??
                partner['driverProfileImage'] ??
                partner['deliveryPersonnelProfileImage'] ??
                partner['avatarUrl'] ??
                partner['photoUrl'] ??
                partner['imageUrl'] ??
                partner['avatar'] ??
                partner['photo'])
            : null) ??
        rawTracking['driverPhoto'] ??
        rawTracking['deliveryPartnerPhoto'] ??
        rawTracking['avatarUrl'] ??
        json['deliveryPartnerPhoto'] ??
        json['driverPhoto'];

    final partnerPhoto = s(rawPhoto);

    final createdAt =
        DateTime.tryParse(s(json['createdAt'] ?? json['placedAt']))?.toLocal() ??
            DateTime.now();
    final slotMap = m(json['deliverySlot']) ?? m(rawTracking['deliverySlot']);
    final slotIdRaw = s(
      json['deliverySlotId'] ??
          rawTracking['deliverySlotId'] ??
          slotMap?['id'],
    );
    final resolvedSlotName =
        slotIdRaw.isNotEmpty ? (slotLookup?.call(slotIdRaw) ?? '') : '';
    final slotLabel = slotMap != null
        ? s(slotMap['name']).ifEmpty(
            [s(slotMap['startTime']), s(slotMap['endTime'])]
                .where((x) => x.isNotEmpty)
                .join(' - '),
          )
        : s(json['deliverySlotName'] ?? rawTracking['deliverySlotName'])
            .ifEmpty(resolvedSlotName);
    final eta = DateTime.tryParse(s(json['estimatedDeliveryAt'] ??
        json['estimatedDeliveryTime'] ??
        rawTracking['estimatedDeliveryAt'] ??
        rawTracking['estimatedDeliveryTime']));
    final etaText = eta != null
        ? '${eta.difference(DateTime.now()).inMinutes.clamp(1, 999)} mins'
        : s(json['estimatedDeliveryTime'] ??
                rawTracking['estimatedDeliveryTime'] ??
                rawTracking['eta'])
            .ifEmpty(slotLabel)
            .ifEmpty(fallbackEstimatedDeliveryTime ?? '');

    final remoteId = s(json['id'] ?? json['orderId']);
    final number = s(json['orderNumber'] ?? json['orderNo'] ?? json['code']);
    final statusRaw =
        s(json['status'] ?? json['orderStatus'] ?? rawTracking['status']);
    final tax = first(['tax', 'taxAmount', 'handlingFee']);
    final resolvedItems = latestItems != null && latestItems.isNotEmpty
        ? latestItems
        : (items.isNotEmpty ? items : (fallbackItems ?? const []));
    final computedItemsSubtotal = resolvedItems.fold<double>(
      0,
      (sum, item) =>
          sum + (item.isCancelled ? 0 : (item.product.price * item.quantity)),
    );
    final parsedSubtotal = first(['subtotal', 'subTotal', 'itemsTotal']);
    final subtotal =
        parsedSubtotal > 0 ? parsedSubtotal : computedItemsSubtotal;
    final discount = first(['discount', 'discountAmount', 'couponDiscount']);
    final deliveryFee = first(['deliveryCharge', 'deliveryFee']);
    final parsedTotal =
        first(['total', 'totalAmount', 'grandTotal', 'payableAmount']);
    final total = parsedTotal > 0
        ? parsedTotal
        : (subtotal - discount + deliveryFee + tax).clamp(0.0, double.infinity);

    final rawHistory = json['statusHistory'] is List
        ? (json['statusHistory'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : const <Map<String, dynamic>>[];

    final hasCancelledItems = json['hasCancelledItems'] == true ||
        items.any((i) => i.isCancelled) ||
        (first(['cancelledItemsAmount', 'cancelledItemsTotal']) > 0);
    final parsedOriginalTotal = first([
      'originalTotalAmount',
      'oldTotalAmount',
      'previousTotalAmount',
      'originalSubtotal',
    ]);
    final originalTotalAmount = parsedOriginalTotal > 0
        ? parsedOriginalTotal
        : (hasCancelledItems
            ? total + first(['cancelledItemsAmount', 'cancelledItemsTotal'])
            : total);
    final cancelledItemsAmount =
        first(['cancelledItemsAmount', 'cancelledItemsTotal']);
    final activeItemsCount = (json['activeItemsCount'] is num)
        ? (json['activeItemsCount'] as num).toInt()
        : items.where((i) => !i.isCancelled).length;
    final cancelledItemsCount = (json['cancelledItemsCount'] is num)
        ? (json['cancelledItemsCount'] as num).toInt()
        : items.where((i) => i.isCancelled).length;
    final codSummary = m(json['codSummary']);
    final refundSummary = m(json['refundSummary']);
    final priceAdjustmentSummary = m(json['priceAdjustmentSummary']);

    final displayId = number.isNotEmpty
        ? number
        : (fallbackId != null && fallbackId.isNotEmpty ? fallbackId : remoteId);

    return OrderModel(
      id: displayId,
      remoteId: remoteId,
      items: resolvedItems,
      subtotal: subtotal,
      discount: discount,
      deliveryFee: deliveryFee,
      handlingFee: tax,
      tax: tax,
      total: total,
      address: address,
      paymentMethod: paymentDisplayName(s(json['paymentMethod'])),
      paymentStatus: s(json['paymentStatus']),
      status: OrderStatus.fromApi(statusRaw),
      statusRaw: statusRaw,
      createdAt: createdAt,
      estimatedDeliveryTime: etaText,
      deliveryPartnerName: partnerName,
      deliveryPartnerPhone: partnerPhone,
      deliveryPartnerVehicle: partnerVehicle,
      deliveryPartnerPhoto: partnerPhoto,
      statusHistory: rawHistory,
      tracking: rawTracking,
      deliveryOtp: _clean4DigitPin(
        json['deliveryOtp'] ??
            json['delivery_otp'] ??
            json['otp'] ??
            json['deliveryPin'] ??
            json['pin'] ??
            rawTracking['deliveryOtp'] ??
            rawTracking['otp'],
      ),
      hasCancelledItems: hasCancelledItems,
      originalTotalAmount: originalTotalAmount,
      cancelledItemsAmount: cancelledItemsAmount,
      activeItemsCount: activeItemsCount,
      cancelledItemsCount: cancelledItemsCount,
      codSummary: codSummary,
      refundSummary: refundSummary,
      priceAdjustmentSummary: priceAdjustmentSummary,
    );
  }

  static String _clean4DigitPin(dynamic v) {
    if (v == null) return '';
    final digits = v.toString().replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 4) return digits.substring(0, 4);
    return digits;
  }

  OrderModel copyWith({
    String? id,
    List<CartItemModel>? items,
    double? subtotal,
    double? discount,
    double? deliveryFee,
    double? handlingFee,
    double? total,
    AddressModel? address,
    String? paymentMethod,
    OrderStatus? status,
    DateTime? createdAt,
    String? estimatedDeliveryTime,
    String? deliveryPartnerName,
    String? deliveryPartnerPhone,
    String? deliveryPartnerVehicle,
    String? deliveryPartnerPhoto,
    String? remoteId,
    String? statusRaw,
    String? paymentStatus,
    double? tax,
    List<Map<String, dynamic>>? statusHistory,
    Map<String, dynamic>? tracking,
    String? deliveryOtp,
    bool? hasCancelledItems,
    double? originalTotalAmount,
    double? cancelledItemsAmount,
    int? activeItemsCount,
    int? cancelledItemsCount,
    Map<String, dynamic>? codSummary,
    Map<String, dynamic>? refundSummary,
    Map<String, dynamic>? priceAdjustmentSummary,
  }) {
    return OrderModel(
      id: id ?? this.id,
      items: items ?? this.items,
      subtotal: subtotal ?? this.subtotal,
      discount: discount ?? this.discount,
      deliveryFee: deliveryFee ?? this.deliveryFee,
      handlingFee: handlingFee ?? this.handlingFee,
      total: total ?? this.total,
      address: address ?? this.address,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      estimatedDeliveryTime: estimatedDeliveryTime ?? this.estimatedDeliveryTime,
      deliveryPartnerName: deliveryPartnerName ?? this.deliveryPartnerName,
      deliveryPartnerPhone: deliveryPartnerPhone ?? this.deliveryPartnerPhone,
      deliveryPartnerVehicle: deliveryPartnerVehicle ?? this.deliveryPartnerVehicle,
      deliveryPartnerPhoto: deliveryPartnerPhoto ?? this.deliveryPartnerPhoto,
      remoteId: remoteId ?? this.remoteId,
      statusRaw: statusRaw ?? this.statusRaw,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      tax: tax ?? this.tax,
      statusHistory: statusHistory ?? this.statusHistory,
      tracking: tracking ?? this.tracking,
      deliveryOtp: deliveryOtp ?? this.deliveryOtp,
      hasCancelledItems: hasCancelledItems ?? this.hasCancelledItems,
      originalTotalAmount: originalTotalAmount ?? this.originalTotalAmount,
      cancelledItemsAmount: cancelledItemsAmount ?? this.cancelledItemsAmount,
      activeItemsCount: activeItemsCount ?? this.activeItemsCount,
      cancelledItemsCount: cancelledItemsCount ?? this.cancelledItemsCount,
      codSummary: codSummary ?? this.codSummary,
      refundSummary: refundSummary ?? this.refundSummary,
      priceAdjustmentSummary: priceAdjustmentSummary ?? this.priceAdjustmentSummary,
    );
  }

  @override
  List<Object?> get props => [
        id,
        items,
        subtotal,
        discount,
        deliveryFee,
        handlingFee,
        total,
        address,
        paymentMethod,
        status,
        createdAt,
        estimatedDeliveryTime,
        deliveryPartnerName,
        deliveryPartnerPhone,
        deliveryPartnerVehicle,
        deliveryPartnerPhoto,
        remoteId,
        statusRaw,
        paymentStatus,
        tax,
        statusHistory,
        tracking,
        deliveryOtp,
        hasCancelledItems,
        originalTotalAmount,
        cancelledItemsAmount,
        activeItemsCount,
        cancelledItemsCount,
        codSummary,
        refundSummary,
        priceAdjustmentSummary,
      ];

  Map<String, dynamic> toJson() => {
        'id': remoteId.isNotEmpty ? remoteId : id,
        'orderNumber': id,
        'items': items
            .map((item) => {
                  if (item.id != null && item.id!.isNotEmpty) 'id': item.id,
                  'productId': item.product.id,
                  'productName': item.product.name,
                  'unitPrice': item.product.price,
                  'mrp': item.product.originalPrice,
                  'unit': item.product.unit,
                  'description': item.product.description,
                  'imageUrl': item.product.imageUrl,
                  'categoryId': item.product.categoryId,
                  'quantity': item.quantity,
                  'isCancelled': item.isCancelled,
                  'status': item.status,
                  if (item.cancelReason != null) 'cancelReason': item.cancelReason,
                  if (item.cancelledAt != null)
                    'cancelledAt': item.cancelledAt!.toIso8601String(),
                })
            .toList(),
        'subtotal': subtotal,
        'discount': discount,
        'deliveryCharge': deliveryFee,
        'tax': tax > 0 ? tax : handlingFee,
        'total': total,
        'address': address.toJson(),
        'paymentMethod': paymentMethod,
        'paymentStatus': paymentStatus,
        'status': statusRaw.isNotEmpty ? statusRaw : status.toApiStatus,
        'createdAt': createdAt.toIso8601String(),
        'estimatedDeliveryTime': estimatedDeliveryTime,
        'deliveryPartnerName': deliveryPartnerName,
        'deliveryPartnerPhone': deliveryPartnerPhone,
        'deliveryPartnerVehicle': deliveryPartnerVehicle,
        'deliveryPartnerPhoto': deliveryPartnerPhoto,
        'statusHistory': statusHistory,
        'tracking': tracking,
        'deliveryOtp': deliveryOtp,
        'hasCancelledItems': hasCancelledItems,
        'originalTotalAmount': originalTotalAmount,
        'cancelledItemsAmount': cancelledItemsAmount,
        'activeItemsCount': activeItemsCount,
        'cancelledItemsCount': cancelledItemsCount,
        if (codSummary != null) 'codSummary': codSummary,
        if (refundSummary != null) 'refundSummary': refundSummary,
        if (priceAdjustmentSummary != null)
          'priceAdjustmentSummary': priceAdjustmentSummary,
      };
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
