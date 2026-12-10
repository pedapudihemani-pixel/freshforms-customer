import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/token_storage.dart';
import '../../data/models/order_model.dart';
import '../../data/repositories/cart_repository.dart';
import '../../data/repositories/order_repository.dart';
import 'order_event.dart';
import 'order_state.dart';

class OrderBloc extends Bloc<OrderEvent, OrderState> {
  OrderBloc({
    OrderRepository? repository,
    CartRepository? cartRepository,
    ProductLookup? productLookup,
  })  : _repository = repository ?? OrderRepository(),
        _cartRepository = cartRepository ?? CartRepository(),
        _lookup = productLookup,
        super(OrderInitial()) {
    on<LoadOrdersEvent>(_onLoadOrders);
    on<PlaceOrderEvent>(_onPlaceOrder);
    on<AdvanceOrderStatusEvent>(_onAdvanceOrderStatus);
    on<CancelOrderEvent>(_onCancelOrder);
    on<ResetOrdersEvent>(_onResetOrders);
    on<UpdateOrderEvent>(_onUpdateOrder);
  }

  final OrderRepository _repository;
  final CartRepository _cartRepository;
  final ProductLookup? _lookup;
  final List<OrderModel> _orders = [];
  final List<OrderModel> _sessionOrders = [];

  void _mergeWithSessionOrders(List<OrderModel> serverOrders) {
    final serverIds = {
      for (final o in serverOrders) ...[
        o.id,
        if (o.remoteId.isNotEmpty) o.remoteId,
      ]
    };
    final unsyncedSession = _sessionOrders
        .where(
            (o) => !serverIds.contains(o.id) && !serverIds.contains(o.remoteId))
        .toList();
    _orders
      ..clear()
      ..addAll(unsyncedSession)
      ..addAll(serverOrders);
  }

  void _updateSessionOrder(OrderModel updated) {
    final idx = _sessionOrders.indexWhere(
      (o) =>
          o.id == updated.id ||
          (o.remoteId.isNotEmpty && o.remoteId == updated.remoteId),
    );
    if (idx >= 0) {
      _sessionOrders[idx] = updated;
    }
  }

  String _err(Object e) => e is ApiException
      ? e.message
      : 'Something went wrong. Please try again.';

  Future<bool> _loggedIn() async {
    final t = await TokenStorage.instance.readTokens();
    return t != null && t.isValid;
  }

  OrdersLoaded _loadedState() {
    final active = _orders
        .where((o) =>
            o.status != OrderStatus.delivered &&
            o.status != OrderStatus.cancelled)
        .toList();
    return OrdersLoaded(
      orders: List.unmodifiable(_orders),
      activeOrder: active.isNotEmpty ? active.first : null,
    );
  }

  OrderModel? _find(String id) {
    final clean = id.replaceFirst(RegExp(r'^ORD-', caseSensitive: false), '');
    final m = _orders.where((o) =>
        o.id == id ||
        o.remoteId == id ||
        (clean.isNotEmpty && (o.id == clean || o.remoteId == clean)));
    return m.isNotEmpty ? m.first : null;
  }

  /// GET /orders/my-orders
  Future<void> _onLoadOrders(LoadOrdersEvent event, Emitter<OrderState> emit) async {
    if (!await _loggedIn()) {
      _orders.clear();
      _sessionOrders.clear();
      emit(_loadedState());
      return;
    }
    try {
      final orders = await _repository.getMyOrders(lookup: _lookup);
      _mergeWithSessionOrders(orders);
      emit(_loadedState());
    } catch (e) {
      // Keep whatever was shown before; surface the error.
      emit(OrderActionFailed(_err(e)));
      emit(_loadedState());
    }
  }

  /// Syncs the cart to the server, then POST /orders.
  Future<void> _onPlaceOrder(PlaceOrderEvent event, Emitter<OrderState> emit) async {
    emit(OrderPlacing());

    if (!await _loggedIn()) {
      emit(const OrderError('Please sign in to place your order.'));
      emit(_loadedState());
      return;
    }
    if (!event.address.isSaved) {
      emit(const OrderError(
          'Please add a delivery address to place your order.'));
      emit(_loadedState());
      return;
    }

    try {
      // The backend builds the order from the server cart.
      await _cartRepository.syncFrom(event.items, lookup: _lookup);

      final key =
          'checkout_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(1000000)}';
      final order = await _repository.placeOrder(
        addressId: event.address.id,
        paymentMethod: OrderRepository.paymentMethodFor(event.paymentMethod),
        paymentMethodDisplay: event.paymentMethod,
        couponCode: event.couponCode,
        deliverySlotId: event.deliverySlotId,
        idempotencyKey: key,
        lookup: _lookup,
        fallbackAddress: event.address,
        fallbackItems: event.items,
        fallbackSubtotal: event.subtotal,
        fallbackDiscount: event.discount,
        fallbackDeliveryFee: event.deliveryFee,
        fallbackHandlingFee: event.handlingFee,
        fallbackTotal: event.total,
      );

      _sessionOrders.removeWhere(
        (o) =>
            o.id == order.id ||
            (order.remoteId.isNotEmpty && o.remoteId == order.remoteId),
      );
      _sessionOrders.insert(0, order);
      _orders.removeWhere(
        (o) =>
            o.id == order.id ||
            (order.remoteId.isNotEmpty && o.remoteId == order.remoteId),
      );
      _orders.insert(0, order);
      emit(OrderPlacedSuccess(order));

      // Refresh the order list from the API while preserving session orders.
      try {
        final orders = await _repository.getMyOrders(lookup: _lookup);
        _mergeWithSessionOrders(orders);
      } catch (_) {}
      emit(_loadedState());
    } catch (e) {
      emit(OrderError(_err(e)));
      emit(_loadedState());
    }
  }

  /// Refreshes an order's live status (`GET /orders/{id}`, `/items`, `/tracking`, `/status-history`).
  Future<void> _onAdvanceOrderStatus(
      AdvanceOrderStatusEvent event, Emitter<OrderState> emit) async {
    final current = _find(event.orderId);
    if (current == null) {
      if (event.orderId.isEmpty) return;
      try {
        final fresh = await _repository.getOrder(
          event.orderId,
          lookup: _lookup,
        );
        _orders.insert(0, fresh);
        emit(_loadedState());
      } catch (_) {}
      return;
    }

    if (current.apiId.isEmpty) return;

    try {
      final fresh = await _repository.getOrder(
        current.apiId,
        lookup: _lookup,
        previous: current,
      );
      final index = _orders.indexOf(current);
      if (index >= 0) _orders[index] = fresh;
      _updateSessionOrder(fresh);
      emit(_loadedState());
    } catch (e) {
      if (event.isManualStep) {
        emit(OrderActionFailed(_err(e)));
      }
      emit(_loadedState());
    }
  }

  /// `POST /orders/{id}/cancel`
  Future<void> _onCancelOrder(
      CancelOrderEvent event, Emitter<OrderState> emit) async {
    final current = _find(event.orderId);
    if (current == null || current.apiId.isEmpty) return;
    final index = _orders.indexOf(current);

    final cancelled = current.copyWith(
      status: OrderStatus.cancelled,
      statusRaw: 'CANCELLED',
      statusHistory: [
        ...current.statusHistory,
        {
          'status': 'CANCELLED',
          'toStatus': 'CANCELLED',
          'reason': event.reason,
          'note': event.reason,
          'createdAt': DateTime.now().toIso8601String(),
        },
      ],
      tracking: {
        ...current.tracking,
        'status': 'CANCELLED',
        'cancelReason': event.reason,
        'reason': event.reason,
      },
    );
    if (index >= 0) _orders[index] = cancelled;
    _updateSessionOrder(cancelled);
    emit(_loadedState());

    try {
      final updated = await _repository.cancelOrder(
        current.apiId,
        reason: event.reason,
        lookup: _lookup,
        previous: current,
      );
      try {
        final fresh = await _repository.getOrder(
          current.apiId,
          lookup: _lookup,
          previous: updated ?? cancelled,
        );
        final i = _orders.indexWhere((o) => o.apiId == current.apiId);
        if (i >= 0) _orders[i] = fresh;
        _updateSessionOrder(fresh);
      } catch (_) {}
      emit(_loadedState());
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        emit(_loadedState());
        return;
      }
      final i = _orders.indexWhere((o) => o.apiId == current.apiId);
      if (i >= 0) _orders[i] = current;
      _updateSessionOrder(current);
      emit(OrderActionFailed(_err(e)));
      emit(_loadedState());
    } catch (e) {
      final i = _orders.indexWhere((o) => o.apiId == current.apiId);
      if (i >= 0) _orders[i] = current;
      _updateSessionOrder(current);
      emit(OrderActionFailed(_err(e)));
      emit(_loadedState());
    }
  }

  void _onResetOrders(ResetOrdersEvent event, Emitter<OrderState> emit) {
    _orders.clear();
    _sessionOrders.clear();
    emit(_loadedState());
  }

  void _onUpdateOrder(UpdateOrderEvent event, Emitter<OrderState> emit) {
    final updated = event.order;
    final idx = _orders.indexWhere(
      (o) =>
          o.id == updated.id ||
          (updated.remoteId.isNotEmpty &&
              (o.remoteId == updated.remoteId || o.id == updated.remoteId)) ||
          (o.remoteId.isNotEmpty && o.remoteId == updated.id),
    );
    if (idx >= 0) {
      _orders[idx] = updated;
    } else {
      _orders.insert(0, updated);
    }
    _updateSessionOrder(updated);
    emit(_loadedState());
  }
}
