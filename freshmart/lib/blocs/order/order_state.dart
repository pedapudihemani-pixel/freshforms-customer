import 'package:equatable/equatable.dart';
import '../../data/models/order_model.dart';

abstract class OrderState extends Equatable {
  const OrderState();
  @override
  List<Object?> get props => [];
}

class OrderInitial extends OrderState {}

class OrderPlacing extends OrderState {}

class OrderPlacedSuccess extends OrderState {
  final OrderModel order;
  const OrderPlacedSuccess(this.order);
  @override
  List<Object?> get props => [order];
}

class OrdersLoaded extends OrderState {
  final List<OrderModel> orders;
  final OrderModel? activeOrder;

  const OrdersLoaded({
    required this.orders,
    this.activeOrder,
  });

  OrdersLoaded copyWith({
    List<OrderModel>? orders,
    OrderModel? activeOrder,
  }) {
    return OrdersLoaded(
      orders: orders ?? this.orders,
      activeOrder: activeOrder ?? this.activeOrder,
    );
  }

  @override
  List<Object?> get props => [orders, activeOrder];
}

class OrderError extends OrderState {
  final String message;
  const OrderError(this.message);
  @override
  List<Object?> get props => [message];
}

/// Failure of a tracking / cancel request (not order placement).
class OrderActionFailed extends OrderError {
  const OrderActionFailed(super.message);
}
