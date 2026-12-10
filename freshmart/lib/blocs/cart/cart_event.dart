import 'package:equatable/equatable.dart';
import '../../data/models/coupon_model.dart';
import '../../data/models/product_model.dart';

abstract class CartEvent extends Equatable {
  const CartEvent();
  @override
  List<Object?> get props => [];
}

class AddToCartEvent extends CartEvent {
  final ProductModel product;
  final int quantity;
  const AddToCartEvent(this.product, {this.quantity = 1});
  @override
  List<Object?> get props => [product, quantity];
}

class UpdateQuantityEvent extends CartEvent {
  final String productId;
  final int quantity;
  const UpdateQuantityEvent(this.productId, this.quantity);
  @override
  List<Object?> get props => [productId, quantity];
}

class RemoveFromCartEvent extends CartEvent {
  final String productId;
  const RemoveFromCartEvent(this.productId);
  @override
  List<Object?> get props => [productId];
}

class ApplyCouponEvent extends CartEvent {
  final CouponModel coupon;
  const ApplyCouponEvent(this.coupon);
  @override
  List<Object?> get props => [coupon];
}

class RemoveCouponEvent extends CartEvent {}

class SetDeliveryInstructionEvent extends CartEvent {
  final String instruction;
  const SetDeliveryInstructionEvent(this.instruction);
  @override
  List<Object?> get props => [instruction];
}

class ClearCartEvent extends CartEvent {}

/// Loads the server cart after login. When [mergeLocal] is true, items added
/// as a guest are merged into the server cart first.
class LoadCartEvent extends CartEvent {
  final bool mergeLocal;
  const LoadCartEvent({this.mergeLocal = false});
  @override
  List<Object?> get props => [mergeLocal];
}

/// Loads available coupons from GET /coupons?page=1&limit=20&sortOrder=DESC.
class LoadCouponsEvent extends CartEvent {
  const LoadCouponsEvent();
}

/// Clears the local cart on logout (does not touch the server cart).
class ResetCartEvent extends CartEvent {}
