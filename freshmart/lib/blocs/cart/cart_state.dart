import 'package:equatable/equatable.dart';
import '../../data/models/cart_item_model.dart';
import '../../data/models/coupon_model.dart';
import '../../data/repositories/store_settings_repository.dart';

/// Totals calculated by the server (GET /cart). Null for guest carts.
class CartTotals extends Equatable {
  final double subtotal;
  final double discount;
  final double deliveryCharge;
  final double tax;
  final double total;

  const CartTotals({
    required this.subtotal,
    required this.discount,
    required this.deliveryCharge,
    required this.tax,
    required this.total,
  });

  @override
  List<Object?> get props => [subtotal, discount, deliveryCharge, tax, total];
}

class CartState extends Equatable {
  final List<CartItemModel> items;
  final CouponModel? appliedCoupon;
  final List<CouponModel> availableCoupons;
  final bool isLoadingCoupons;
  final String deliveryInstruction;
  final String? errorMessage;

  /// Server-calculated totals for the current [items] (logged-in users).
  final CartTotals? serverTotals;

  /// True while a cart request is in flight.
  final bool isSyncing;

  const CartState({
    this.items = const [],
    this.appliedCoupon,
    this.availableCoupons = const [],
    this.isLoadingCoupons = false,
    this.deliveryInstruction = '',
    this.errorMessage,
    this.serverTotals,
    this.isSyncing = false,
  });

  int get totalItemCount =>
      items.fold(0, (sum, item) => sum + item.quantity);

  double get subtotal =>
      items.fold(0.0, (sum, item) => sum + item.totalPrice);

  double get originalSubtotal =>
      items.fold(0.0, (sum, item) => sum + item.totalOriginalPrice);

  double get productSavings => originalSubtotal - subtotal;

  double get couponDiscount {
    if (appliedCoupon == null) return 0.0;
    // Uses the validated coupon's rules so it stays correct as the cart
    // changes; falls back to the server-validated amount.
    return appliedCoupon!.calculateDiscount(subtotal);
  }

  /// Server totals are used only when they match the items on screen.
  CartTotals? get _totals =>
      (serverTotals != null && (serverTotals!.subtotal - subtotal).abs() < 0.01)
          ? serverTotals
          : null;

  double get deliveryFee {
    if (subtotal == 0) return 0.0;
    if (_totals != null) return _totals!.deliveryCharge;
    final settings = StoreSettingsRepository.instance.current;
    if (subtotal >= settings.freeDeliveryThreshold) return 0.0;
    if (appliedCoupon?.code == 'FREEDEL') return 0.0;
    return settings.defaultDeliveryCharge;
  }

  /// Shown in the existing "Handling & Packaging" bill row. With the API
  /// this is the server-calculated tax (the backend has no handling fee).
  double get handlingFee {
    if (subtotal == 0) return 0.0;
    if (_totals != null) return _totals!.tax;
    final settings = StoreSettingsRepository.instance.current;
    return subtotal * settings.taxRatePercent / 100.0;
  }

  double get grandTotal {
    if (subtotal == 0) return 0.0;
    final base = _totals != null
        ? _totals!.total - _totals!.discount
        : subtotal + deliveryFee + handlingFee;
    final total = base - couponDiscount;
    return total > 0 ? total : 0.0;
  }

  double get totalSavings => productSavings + couponDiscount;

  bool hasItem(String productId) {
    return items.any((item) => item.product.id == productId);
  }

  int getQuantity(String productId) {
    final match = items.where((item) => item.product.id == productId);
    return match.isNotEmpty ? match.first.quantity : 0;
  }

  CartState copyWith({
    List<CartItemModel>? items,
    CouponModel? appliedCoupon,
    bool clearCoupon = false,
    List<CouponModel>? availableCoupons,
    bool? isLoadingCoupons,
    String? deliveryInstruction,
    String? errorMessage,
    CartTotals? serverTotals,
    bool clearServerTotals = false,
    bool? isSyncing,
  }) {
    return CartState(
      items: items ?? this.items,
      appliedCoupon: clearCoupon ? null : (appliedCoupon ?? this.appliedCoupon),
      availableCoupons: availableCoupons ?? this.availableCoupons,
      isLoadingCoupons: isLoadingCoupons ?? this.isLoadingCoupons,
      deliveryInstruction: deliveryInstruction ?? this.deliveryInstruction,
      errorMessage: errorMessage,
      serverTotals:
          clearServerTotals ? null : (serverTotals ?? this.serverTotals),
      isSyncing: isSyncing ?? this.isSyncing,
    );
  }

  @override
  List<Object?> get props => [
        items,
        appliedCoupon,
        availableCoupons,
        isLoadingCoupons,
        deliveryInstruction,
        errorMessage,
        serverTotals,
        isSyncing,
      ];
}
