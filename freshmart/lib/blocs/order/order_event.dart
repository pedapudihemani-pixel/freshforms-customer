import 'package:equatable/equatable.dart';
import '../../data/models/address_model.dart';
import '../../data/models/cart_item_model.dart';
import '../../data/models/order_model.dart';

abstract class OrderEvent extends Equatable {
  const OrderEvent();
  @override
  List<Object?> get props => [];
}

class LoadOrdersEvent extends OrderEvent {}

class PlaceOrderEvent extends OrderEvent {
  final List<CartItemModel> items;
  final AddressModel address;
  final String paymentMethod;
  final double subtotal;
  final double discount;
  final double deliveryFee;
  final double handlingFee;
  final double total;

  /// Coupon applied in the cart (sent to POST /orders).
  final String? couponCode;

  /// Optional delivery slot UUID selected at checkout.
  final String? deliverySlotId;

  const PlaceOrderEvent({
    required this.items,
    required this.address,
    required this.paymentMethod,
    required this.subtotal,
    required this.discount,
    required this.deliveryFee,
    required this.handlingFee,
    required this.total,
    this.couponCode,
    this.deliverySlotId,
  });

  @override
  List<Object?> get props => [
        items,
        address,
        paymentMethod,
        subtotal,
        discount,
        deliveryFee,
        handlingFee,
        total,
        couponCode,
        deliverySlotId,
      ];
}

class AdvanceOrderStatusEvent extends OrderEvent {
  final String orderId;
  final bool isManualStep;
  const AdvanceOrderStatusEvent(this.orderId, {this.isManualStep = false});
  @override
  List<Object?> get props => [orderId, isManualStep];
}

class CancelOrderEvent extends OrderEvent {
  final String orderId;
  final String reason;
  const CancelOrderEvent(
    this.orderId, {
    this.reason = 'Customer requested order cancellation before dispatch',
  });
  @override
  List<Object?> get props => [orderId, reason];
}

/// Clears orders on logout.
class ResetOrdersEvent extends OrderEvent {}

class UpdateOrderEvent extends OrderEvent {
  final OrderModel order;
  const UpdateOrderEvent(this.order);

  @override
  List<Object?> get props => [order];
}
