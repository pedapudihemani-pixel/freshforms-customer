import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/token_storage.dart';
import '../../data/models/cart_item_model.dart';
import '../../data/models/coupon_model.dart';
import '../../data/models/product_model.dart';
import '../../data/repositories/cart_repository.dart';
import 'cart_event.dart';
import 'cart_state.dart';

/// Cart is local-first (instant UI, works for guests). When the user is
/// signed in, every change is synced to the server cart (/cart APIs) and
/// the server's prices / totals become authoritative.
class CartBloc extends Bloc<CartEvent, CartState> {
  CartBloc({CartRepository? repository, ProductLookup? productLookup})
      : _repository = repository ?? CartRepository(),
        _catalogLookup = productLookup,
        super(const CartState()) {
    on<AddToCartEvent>(_onAddToCart);
    on<UpdateQuantityEvent>(_onUpdateQuantity);
    on<RemoveFromCartEvent>(_onRemoveFromCart);
    on<ApplyCouponEvent>(_onApplyCoupon);
    on<RemoveCouponEvent>(_onRemoveCoupon);
    on<SetDeliveryInstructionEvent>(_onSetDeliveryInstruction);
    on<ClearCartEvent>(_onClearCart);
    on<LoadCartEvent>(_onLoadCart);
    on<LoadCouponsEvent>(_onLoadCoupons);
    on<ResetCartEvent>(_onResetCart);
  }

  final CartRepository _repository;
  final ProductLookup? _catalogLookup;

  /// Last known server cart.
  ServerCart? _server;

  /// Coupon the user picked and the cart amount it was validated for.
  CouponModel? _couponBase;
  double? _couponValidatedFor;

  /// Serialises server calls so item ids are always known.
  Future<void> _queue = Future.value();
  int _pending = 0;

  String _err(Object e) => e is ApiException
      ? e.message
      : 'Unable to update your cart. Please try again.';

  Future<bool> _loggedIn() async {
    final t = await TokenStorage.instance.readTokens();
    return t != null && t.isValid;
  }

  /// Prefer the full product already in the cart, then the catalog.
  ProductModel? _lookup(String productId) {
    final local = state.items.where((i) => i.product.id == productId);
    if (local.isNotEmpty) return local.first.product;
    return _catalogLookup?.call(productId);
  }

  /// Runs [task] after all previously queued server calls. The returned
  /// server cart (and optional error) is applied once the task finishes.
  Future<void> _enqueue(Emitter<CartState> emit,
      Future<(ServerCart?, String?)> Function() task) {
    _pending++;
    if (!state.isSyncing) emit(state.copyWith(isSyncing: true));
    final completer = Completer<void>();
    _queue = _queue.then((_) async {
      ServerCart? result;
      String? error;
      try {
        (result, error) = await task();
      } catch (e) {
        error = _err(e);
      } finally {
        _pending--;
      }
      if (result != null) {
        _applyServer(emit, result, error: error);
      } else if (!emit.isDone) {
        emit(state.copyWith(isSyncing: _pending > 0, errorMessage: error));
      }
      completer.complete();
    });
    return completer.future;
  }

  /// Applies the server snapshot once no more local changes are queued.
  void _applyServer(Emitter<CartState> emit, ServerCart server,
      {String? error}) {
    _server = server;
    if (emit.isDone) return;
    if (_pending > 0 && error == null) {
      // More changes queued – only refresh item ids for now.
      final ids = {for (final i in server.items) i.product.id: i.id};
      emit(state.copyWith(
        items: state.items
            .map((i) => ids[i.product.id] != null ? i.copyWith(id: ids[i.product.id]) : i)
            .toList(),
        errorMessage: null,
      ));
      return;
    }
    emit(state.copyWith(
      items: server.items,
      serverTotals: CartTotals(
        subtotal: server.subtotal,
        discount: server.discount,
        deliveryCharge: server.deliveryCharge,
        tax: server.tax,
        total: server.total,
      ),
      isSyncing: _pending > 0,
      errorMessage: error,
    ));

    // Cart amount changed → re-validate the applied coupon with the server.
    final base = _couponBase;
    if (base != null &&
        state.appliedCoupon != null &&
        _couponValidatedFor != null &&
        (_couponValidatedFor! - state.subtotal).abs() > 0.01) {
      _couponValidatedFor = state.subtotal;
      add(ApplyCouponEvent(base));
    }
  }

  /// Reconciles one product's quantity with the server.
  Future<void> _syncProduct(Emitter<CartState> emit, String productId) async {
    if (!await _loggedIn()) return;
    await _enqueue(emit, () async {
      try {
        final server = _server ?? await _repository.getCart(lookup: _lookup);
        final serverItem =
            server.items.where((i) => i.product.id == productId).toList();
        final localQty = state.getQuantity(productId);
        final serverQty = serverItem.isEmpty ? 0 : serverItem.first.quantity;
        final itemId = serverItem.isEmpty ? null : serverItem.first.id;

        ServerCart updated = server;
        if (localQty <= 0 && itemId != null) {
          updated = await _repository.removeItem(itemId, lookup: _lookup);
        } else if (localQty > 0 && itemId == null) {
          updated = await _repository.addItem(productId, localQty, lookup: _lookup);
        } else if (localQty > 0 && localQty != serverQty && itemId != null) {
          updated = await _repository.updateItem(itemId, localQty, lookup: _lookup);
        }
        return (updated, null);
      } catch (e) {
        // Revert to the server truth and report the error.
        _server = null;
        try {
          return (await _repository.getCart(lookup: _lookup), _err(e));
        } catch (_) {
          return (null, _err(e));
        }
      }
    });
  }

  // ── Item events ───────────────────────────────────────────────────────────

  Future<void> _onAddToCart(AddToCartEvent event, Emitter<CartState> emit) async {
    final currentItems = List<CartItemModel>.from(state.items);
    final index = currentItems.indexWhere((i) => i.product.id == event.product.id);

    if (index >= 0) {
      final current = currentItems[index];
      currentItems[index] = current.copyWith(quantity: current.quantity + event.quantity);
    } else {
      currentItems.add(CartItemModel(product: event.product, quantity: event.quantity));
    }

    emit(state.copyWith(items: currentItems, errorMessage: null));
    await _syncProduct(emit, event.product.id);
  }

  Future<void> _onUpdateQuantity(
      UpdateQuantityEvent event, Emitter<CartState> emit) async {
    final currentItems = List<CartItemModel>.from(state.items);
    final index = currentItems.indexWhere((i) => i.product.id == event.productId);

    if (index >= 0) {
      if (event.quantity <= 0) {
        currentItems.removeAt(index);
      } else {
        currentItems[index] = currentItems[index].copyWith(quantity: event.quantity);
      }
      emit(state.copyWith(items: currentItems, errorMessage: null));
      await _syncProduct(emit, event.productId);
    }
  }

  Future<void> _onRemoveFromCart(
      RemoveFromCartEvent event, Emitter<CartState> emit) async {
    final currentItems = List<CartItemModel>.from(state.items)
      ..removeWhere((i) => i.product.id == event.productId);
    emit(state.copyWith(items: currentItems, errorMessage: null));
    await _syncProduct(emit, event.productId);
  }

  // ── Coupon: POST /coupons/validate ────────────────────────────────────────

  Future<void> _onApplyCoupon(
      ApplyCouponEvent event, Emitter<CartState> emit) async {
    if (await _loggedIn()) {
      // The server decides eligibility (min amount, expiry, usage limits).
      final amount = state.subtotal;
      try {
        final validated = await _repository.validateCoupon(event.coupon, amount);
        _couponBase = event.coupon;
        _couponValidatedFor = amount;
        emit(state.copyWith(appliedCoupon: validated, errorMessage: null));
      } catch (e) {
        _couponBase = null;
        _couponValidatedFor = null;
        emit(state.copyWith(clearCoupon: true, errorMessage: _err(e)));
      }
      return;
    }

    if (state.subtotal < event.coupon.minOrderAmount) {
      emit(state.copyWith(
        errorMessage:
            'Minimum order amount of ₹${event.coupon.minOrderAmount.toInt()} required for this coupon',
      ));
    } else {
      emit(state.copyWith(appliedCoupon: event.coupon, errorMessage: null));
    }
  }

  void _onRemoveCoupon(RemoveCouponEvent event, Emitter<CartState> emit) {
    _couponBase = null;
    _couponValidatedFor = null;
    emit(state.copyWith(clearCoupon: true, errorMessage: null));
  }

  void _onSetDeliveryInstruction(SetDeliveryInstructionEvent event, Emitter<CartState> emit) {
    emit(state.copyWith(deliveryInstruction: event.instruction));
  }

  // ── Whole-cart events ─────────────────────────────────────────────────────

  /// DELETE /cart
  Future<void> _onClearCart(ClearCartEvent event, Emitter<CartState> emit) async {
    _couponBase = null;
    _couponValidatedFor = null;
    emit(CartState(availableCoupons: state.availableCoupons));
    if (!await _loggedIn()) return;
    await _enqueue(emit, () async {
      try {
        return (await _repository.clear(lookup: _lookup), null);
      } catch (_) {
        _server = null; // re-fetch on next change
        return (null, null);
      }
    });
  }

  /// GET /cart (after login), optionally merging the guest cart first.
  Future<void> _onLoadCart(LoadCartEvent event, Emitter<CartState> emit) async {
    if (!await _loggedIn()) return;
    final guestItems = List<CartItemModel>.from(state.items);
    await _enqueue(emit, () async {
      final server = (event.mergeLocal && guestItems.isNotEmpty)
          ? await _repository.syncFrom(guestItems, merge: true, lookup: _lookup)
          : await _repository.getCart(lookup: _lookup);
      return (server, null);
    });
  }

  /// GET /coupons?page=1&limit=20&sortOrder=DESC.
  Future<void> _onLoadCoupons(
      LoadCouponsEvent event, Emitter<CartState> emit) async {
    if (!await _loggedIn()) return;
    emit(state.copyWith(isLoadingCoupons: true, errorMessage: null));
    try {
      final coupons = await _repository.getCoupons();
      emit(state.copyWith(
        availableCoupons: coupons,
        isLoadingCoupons: false,
        errorMessage: null,
      ));
    } catch (_) {
      emit(state.copyWith(isLoadingCoupons: false, errorMessage: null));
    }
  }

  void _onResetCart(ResetCartEvent event, Emitter<CartState> emit) {
    _server = null;
    _couponBase = null;
    _couponValidatedFor = null;
    emit(const CartState());
  }
}
