import 'package:equatable/equatable.dart';
import 'product_model.dart';

class CartItemModel extends Equatable {
  final ProductModel product;
  final int quantity;

  /// Server cart item id (null for guest / not-yet-synced items).
  final String? id;

  /// Whether this item was cancelled by store/admin (e.g. out of stock).
  final bool isCancelled;
  final String status;
  final String? cancelReason;
  final DateTime? cancelledAt;

  const CartItemModel({
    required this.product,
    required this.quantity,
    this.id,
    this.isCancelled = false,
    this.status = 'ACTIVE',
    this.cancelReason,
    this.cancelledAt,
  });

  double get totalPrice => product.price * quantity;
  double get totalOriginalPrice => product.originalPrice * quantity;
  double get totalSavings => totalOriginalPrice - totalPrice;

  CartItemModel copyWith({
    ProductModel? product,
    int? quantity,
    String? id,
    bool? isCancelled,
    String? status,
    String? cancelReason,
    DateTime? cancelledAt,
  }) {
    return CartItemModel(
      product: product ?? this.product,
      quantity: quantity ?? this.quantity,
      id: id ?? this.id,
      isCancelled: isCancelled ?? this.isCancelled,
      status: status ?? this.status,
      cancelReason: cancelReason ?? this.cancelReason,
      cancelledAt: cancelledAt ?? this.cancelledAt,
    );
  }

  @override
  List<Object?> get props => [
        product,
        quantity,
        id,
        isCancelled,
        status,
        cancelReason,
        cancelledAt,
      ];
}
