import '../../core/network/api_client.dart';
import '../../core/network/api_config.dart';
import '../models/cart_item_model.dart';
import '../models/coupon_model.dart';
import '../models/product_model.dart';

/// Server cart snapshot (GET /cart and every cart mutation response).
class ServerCart {
  final List<CartItemModel> items;
  final double subtotal;
  final double discount;
  final double deliveryCharge;
  final double tax;
  final double total;

  const ServerCart({
    required this.items,
    required this.subtotal,
    required this.discount,
    required this.deliveryCharge,
    required this.tax,
    required this.total,
  });

  static const empty = ServerCart(
      items: [], subtotal: 0, discount: 0, deliveryCharge: 0, tax: 0, total: 0);
}

typedef ProductLookup = ProductModel? Function(String productId);

/// Cart + coupon validation (all endpoints require auth).
class CartRepository {
  CartRepository({ApiClient? client}) : _client = client ?? ApiClient.instance;
  final ApiClient _client;

  ServerCart _parse(ApiResponse res, ProductLookup? lookup) {
    final data = res.dataMap;
    double n(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
    String s(dynamic v) => v == null ? '' : v.toString();

    final rawItems = data['items'] is List
        ? (data['items'] as List).whereType<Map>()
        : const Iterable<Map>.empty();

    final items = rawItems.map((raw) {
      final it = Map<String, dynamic>.from(raw);
      final productId = s(it['productId']);
      final unitPrice = n(it['unitPrice']);
      final stock = n(it['availableStock']).toInt();
      final known = lookup?.call(productId);
      final product = (known ??
              ProductModel(
                id: productId,
                name: s(it['productName']),
                categoryId: '',
                subcategory: '',
                price: unitPrice,
                originalPrice: unitPrice,
                unit: '',
                description: '',
                imageUrl: s(it['imageUrl']),
                slug: s(it['productSlug']),
              ))
          .copyWith(
        // Server price/stock are authoritative for the cart.
        price: unitPrice > 0 ? unitPrice : null,
        stockCount: it['availableStock'] != null ? stock : null,
        inStock: it['availableStock'] != null ? stock > 0 : null,
      );
      return CartItemModel(
        id: s(it['id']),
        product: product,
        quantity: n(it['quantity']).toInt(),
      );
    }).toList();

    return ServerCart(
      items: items,
      subtotal: n(data['subtotal']),
      discount: n(data['discount']),
      deliveryCharge: n(data['deliveryCharge']),
      tax: n(data['tax']),
      total: n(data['total']),
    );
  }

  /// GET /cart
  Future<ServerCart> getCart({ProductLookup? lookup}) async =>
      _parse(await _client.get(CustomerEndpoints.cart), lookup);

  /// POST /cart/items
  Future<ServerCart> addItem(String productId, int quantity,
          {ProductLookup? lookup}) async =>
      _parse(
          await _client.post(CustomerEndpoints.cartItems,
              data: {'productId': productId, 'quantity': quantity}),
          lookup);

  /// PATCH /cart/items/{id}
  Future<ServerCart> updateItem(String itemId, int quantity,
          {ProductLookup? lookup}) async =>
      _parse(
          await _client.patch(CustomerEndpoints.cartItem(itemId),
              data: {'quantity': quantity}),
          lookup);

  /// DELETE /cart/items/{id}
  Future<ServerCart> removeItem(String itemId, {ProductLookup? lookup}) async {
    final res = await _client.delete(CustomerEndpoints.cartItem(itemId));
    // Some backends return the updated cart, others nothing.
    if (res.data is Map && (res.data as Map)['items'] is List) {
      return _parse(res, lookup);
    }
    return getCart(lookup: lookup);
  }

  /// DELETE /cart, verified. The backend currently reports success without
  /// emptying the cart, so any remaining items are removed one by one.
  Future<ServerCart> clear({ProductLookup? lookup}) async {
    try {
      await _client.delete(CustomerEndpoints.cart);
    } catch (_) {
      // Fall through to per-item removal.
    }
    var cart = await getCart(lookup: lookup);
    for (final item in List<CartItemModel>.from(cart.items)) {
      if (item.id != null) cart = await removeItem(item.id!, lookup: lookup);
    }
    return cart;
  }

  /// Makes the server cart match [local] exactly (used before checkout and
  /// when a guest cart is merged after login with [merge] = true).
  Future<ServerCart> syncFrom(List<CartItemModel> local,
      {bool merge = false, ProductLookup? lookup}) async {
    var server = await getCart(lookup: lookup);
    final byProduct = {for (final i in server.items) i.product.id: i};

    for (final item in local) {
      final existing = byProduct.remove(item.product.id);
      if (existing == null) {
        server = await addItem(item.product.id, item.quantity, lookup: lookup);
      } else {
        final target =
            merge ? existing.quantity + item.quantity : item.quantity;
        if (target != existing.quantity && existing.id != null) {
          server = await updateItem(existing.id!, target, lookup: lookup);
        }
      }
    }
    if (!merge) {
      for (final extra in byProduct.values) {
        if (extra.id != null) {
          server = await removeItem(extra.id!, lookup: lookup);
        }
      }
    }
    return server;
  }

  /// GET /coupons?page=1&limit=20&sortOrder=DESC
  Future<List<CouponModel>> getCoupons({
    int page = 1,
    int limit = 20,
    String sortOrder = 'DESC',
  }) async {
    final res = await _client.get(
      CustomerEndpoints.coupons,
      query: {
        'page': page,
        'limit': limit,
        'sortOrder': sortOrder,
      },
    );
    final list = res.data is List
        ? res.data as List
        : (res.data is Map && (res.data as Map)['items'] is List
            ? (res.data as Map)['items'] as List
            : const []);
    return list
        .whereType<Map>()
        .map((m) => CouponModel.fromJson(Map<String, dynamic>.from(m)))
        .where((c) => c.isActive && c.code.isNotEmpty)
        .toList();
  }

  /// POST /coupons/validate
  Future<CouponModel> validateCoupon(CouponModel coupon, double orderAmount) async {
    final res = await _client.post(CustomerEndpoints.validateCoupon,
        data: {'code': coupon.code, 'orderAmount': orderAmount});
    return CouponModel.fromValidation(res.dataMap, coupon);
  }
}
