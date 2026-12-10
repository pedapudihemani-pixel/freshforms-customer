import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../blocs/order/order_bloc.dart';
import '../../../blocs/order/order_event.dart';
import '../../../blocs/order/order_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/page_transitions.dart';
import '../../../data/models/order_model.dart';
import '../../../data/repositories/order_repository.dart';
import '../../../core/services/firebase_notification_service.dart';
import '../main_navigation_screen.dart';
import 'track_order_screen.dart';

class OrderSuccessScreen extends StatefulWidget {
  final OrderModel order;

  const OrderSuccessScreen({
    super.key,
    required this.order,
  });

  @override
  State<OrderSuccessScreen> createState() => _OrderSuccessScreenState();
}

class _OrderSuccessScreenState extends State<OrderSuccessScreen>
    with TickerProviderStateMixin {
  final OrderRepository _orderRepository = OrderRepository();
  late AnimationController _animController;
  late AnimationController _rippleController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _rippleAnimation;
  AudioPlayer? _audioPlayer;
  OrderModel? _fetchedOrder;

  @override
  void initState() {
    super.initState();

    // Haptic feedback like PhonePe
    HapticFeedback.mediumImpact();

    // Ensure system push notification for order placed is active
    FirebaseNotificationService.instance.showOrderPlacedNotification(
      orderId: widget.order.apiId,
      orderLabel: widget.order.id,
      amountText: CurrencyFormatter.format(widget.order.total),
      deliveryOtp: widget.order.deliveryOtp,
    );

    // Play order placed sound (same as PhonePe sound added by user)
    _playOrderPlacedSound();

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _scaleAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.elasticOut,
    );

    _rippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    final isTest =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (!isTest) {
      _rippleController.forward();
    } else {
      _rippleController.value = 1.0;
    }

    _rippleAnimation = Tween<double>(begin: 0.9, end: 1.35).animate(
      CurvedAnimation(parent: _rippleController, curve: Curves.easeOutCubic),
    );

    _animController.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _refreshFromApi();
      }
    });
  }

  Future<void> _refreshFromApi() async {
    final targetId = widget.order.apiId;
    if (targetId.isEmpty) return;
    context.read<OrderBloc>().add(AdvanceOrderStatusEvent(targetId));
    try {
      final fresh = await _orderRepository.getOrder(
        targetId,
        previous: _fetchedOrder ?? widget.order,
      );
      if (mounted) {
        setState(() => _fetchedOrder = fresh);
      }
    } catch (_) {}
  }

  bool _matchesOrder(OrderModel candidate) {
    final targetId = widget.order.id;
    final targetRemote = widget.order.remoteId;
    final cleanTarget =
        targetId.replaceFirst(RegExp(r'^ORD-', caseSensitive: false), '');
    if (candidate.id == targetId) return true;
    if (targetRemote.isNotEmpty &&
        (candidate.remoteId == targetRemote || candidate.id == targetRemote)) {
      return true;
    }
    if (cleanTarget.isNotEmpty &&
        (candidate.id == cleanTarget || candidate.remoteId == cleanTarget)) {
      return true;
    }
    return false;
  }

  Future<void> _playOrderPlacedSound() async {
    try {
      _audioPlayer = AudioPlayer();
      await _audioPlayer?.play(AssetSource('audio/universfield-new-notification-09-352705.mp3'));
    } catch (e) {
      debugPrint('Audio playback error: $e');
    }
  }

  @override
  void dispose() {
    _audioPlayer?.stop();
    _audioPlayer?.dispose();
    _animController.dispose();
    _rippleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OrderBloc, OrderState>(
      builder: (context, state) {
        OrderModel order = _fetchedOrder ?? widget.order;
        if (state is OrdersLoaded) {
          final found = state.orders.where(_matchesOrder);
          if (found.isNotEmpty) {
            final blocOrder = found.first;
            order = (_fetchedOrder != null &&
                    _fetchedOrder!.items.isNotEmpty &&
                    blocOrder.items.isEmpty)
                ? blocOrder.copyWith(items: _fetchedOrder!.items)
                : blocOrder;
          }
        }
        final deliveryDisplay = order.estimatedDeliveryTime.trim().isNotEmpty
            ? order.estimatedDeliveryTime.trim()
            : order.status.displayName;
        final subtitleText = order.address.fullAddress.trim().isNotEmpty
            ? 'Your order has been received and will be delivered to ${order.address.fullAddress.trim()}.'
            : 'Your order #${order.id} has been received and is ${order.status.displayName.toLowerCase()}.';

        // System back / swipe-back must not return into checkout or an
        // already-emptied cart – it always leads to the dashboard.
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) MainNavigationScreen.goHome(context);
          },
          child: Scaffold(
            backgroundColor: Colors.white,
            body: SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Spacer(),

                    // PhonePe Style Animated Checkmark with Fixed Dimensions (Zero layout shift for text below)
                    SizedBox(
                      width: 140,
                      height: 140,
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          // Outer Ripple Wave (Fade and Scale outward on entrance)
                          FadeTransition(
                            opacity: Tween<double>(begin: 0.5, end: 0.0).animate(
                              CurvedAnimation(
                                  parent: _rippleController,
                                  curve: Curves.easeOut),
                            ),
                            child: ScaleTransition(
                              scale: _rippleAnimation,
                              child: Container(
                                width: 130,
                                height: 130,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.primary.withOpacity(0.18),
                                  border: Border.all(
                                    color: AppColors.primary.withOpacity(0.35),
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // Main Checkmark Circle
                          ScaleTransition(
                            scale: _scaleAnimation,
                            child: Container(
                              width: 96,
                              height: 96,
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primary.withOpacity(0.35),
                                    blurRadius: 22,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.check_rounded,
                                color: Colors.white,
                                size: 56,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 28),

                    // Success Title
                    Text(
                      'Order Placed Successfully!',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.heading1.copyWith(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subtitleText,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.subtitle.copyWith(
                        fontSize: 13.5,
                        color: AppColors.textSecondary,
                      ),
                    ),

                    const SizedBox(height: 28),

                    // Order Details Box
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Order ID',
                                  style: AppTextStyles.bodyMedium
                                      .copyWith(color: AppColors.textMuted)),
                              Text(order.id,
                                  style: AppTextStyles.heading3.copyWith(
                                    fontSize: 14,
                                    fontFamily: 'monospace',
                                  )),
                            ],
                          ),
                          const Divider(height: 20, color: AppColors.divider),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Estimated Delivery',
                                  style: AppTextStyles.bodyMedium
                                      .copyWith(color: AppColors.textMuted)),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.bolt_rounded,
                                        color: AppColors.accentOrange, size: 16),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        deliveryDisplay,
                                        textAlign: TextAlign.right,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTextStyles.heading3.copyWith(
                                          fontSize: 13,
                                          color: AppColors.primaryDark,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 20, color: AppColors.divider),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Total Paid',
                                  style: AppTextStyles.bodyMedium
                                      .copyWith(color: AppColors.textMuted)),
                              Text(
                                CurrencyFormatter.format(order.total),
                                style: AppTextStyles.heading2.copyWith(
                                  fontSize: 17,
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 20, color: AppColors.divider),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Payment Mode',
                                  style: AppTextStyles.bodyMedium
                                      .copyWith(color: AppColors.textMuted)),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryLight,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  order.paymentMethod,
                                  style: AppTextStyles.bodySmall.copyWith(
                                    color: AppColors.primaryDark,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const Spacer(),

                    // Track Order Button
                    ElevatedButton(
                      onPressed: () {
                        // Keep only the dashboard beneath the tracking screen,
                        // so back from tracking lands on the dashboard (not on
                        // the cart / checkout the order was placed from).
                        MainNavigationScreen.openOverDashboard(
                          context,
                          SmoothPageRoute(
                            page: TrackOrderScreen(order: order),
                            dedupeKey: order.apiId,
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 52),
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        elevation: 0,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.delivery_dining_rounded,
                              size: 20, color: Colors.white),
                          const SizedBox(width: 8),
                          Text(
                            'Track Order Live',
                            style: AppTextStyles.button
                                .copyWith(color: Colors.white, fontSize: 15),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Continue Shopping Button
                    OutlinedButton(
                      onPressed: () => MainNavigationScreen.goHome(context),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 52),
                        side: const BorderSide(
                            color: AppColors.border, width: 1.2),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text(
                        'Continue Shopping',
                        style: AppTextStyles.button.copyWith(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
