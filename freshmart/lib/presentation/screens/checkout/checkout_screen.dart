import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/constants/app_assets.dart';
import '../../../blocs/address/address_bloc.dart';
import '../../../blocs/address/address_event.dart';
import '../../../blocs/address/address_state.dart';
import '../../../blocs/cart/cart_bloc.dart';
import '../../../blocs/cart/cart_event.dart';
import '../../../blocs/cart/cart_state.dart';
import '../../../blocs/order/order_bloc.dart';
import '../../../blocs/order/order_event.dart';
import '../../../blocs/order/order_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/page_transitions.dart';
import '../../../data/models/address_model.dart';
import '../../../data/models/delivery_slot_model.dart';
import '../../../data/repositories/order_repository.dart';
import '../../../core/services/firebase_notification_service.dart';
import '../../widgets/location_bottom_sheet.dart';
import '../main_navigation_screen.dart';
import '../order/order_success_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  String _selectedSlot = '';
  String _selectedPaymentMethod = 'upi';
  String _selectedUpiApp = 'Google Pay';
  List<DeliverySlotModel> _serverSlots = const [];
  bool _isLoadingSlots = true;

  final List<String> _instructions = [
    'Leave at door 🚪',
    'Do not ring bell 🔕',
    'Avoid calling 📵',
    'Pet at home 🐕',
    'Handle with care 📦',
    'Knock gently 🔔',
  ];

  String? _resolveDeliverySlotId() {
    if (_serverSlots.isEmpty) return null;
    final selectedLower = _selectedSlot.toLowerCase();
    for (final slot in _serverSlots) {
      if (slot.id == _selectedSlot ||
          slot.name.toLowerCase().contains(selectedLower)) {
        return slot.id;
      }
    }
    final active = _serverSlots.where((s) => s.isActive);
    return active.isNotEmpty ? active.first.id : _serverSlots.first.id;
  }

  void _onPlaceOrder() {
    final cartState = context.read<CartBloc>().state;
    final addressState = context.read<AddressBloc>().state;

    if (cartState.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your cart is empty!')),
      );
      return;
    }

    final address = addressState is AddressLoaded
        ? addressState.deliveryAddress
        : null;
    if (address == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Please add a delivery address to place your order.')),
      );
      return;
    }

    String paymentDisplay = 'Cash on Delivery';
    if (_selectedPaymentMethod == 'upi') {
      paymentDisplay = 'UPI ($_selectedUpiApp)';
    } else if (_selectedPaymentMethod == 'card') {
      paymentDisplay = 'Credit/Debit Card';
    }

    context.read<OrderBloc>().add(
          PlaceOrderEvent(
            items: cartState.items,
            address: address,
            paymentMethod: paymentDisplay,
            subtotal: cartState.subtotal,
            discount: cartState.couponDiscount,
            deliveryFee: cartState.deliveryFee,
            handlingFee: cartState.handlingFee,
            total: cartState.grandTotal,
            couponCode: cartState.appliedCoupon?.code,
            deliverySlotId: _resolveDeliverySlotId(),
          ),
        );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AddressBloc>().add(LoadAddressesEvent());
    });
    OrderRepository()
        .getDeliverySlots(includeInactive: true)
        .then((slots) {
      if (mounted) {
        setState(() {
          _serverSlots = slots;
          _isLoadingSlots = false;
          if (slots.isNotEmpty &&
              !slots.any((s) => s.id == _selectedSlot)) {
            final active = slots.where((s) => s.isActive);
            _selectedSlot =
                active.isNotEmpty ? active.first.id : slots.first.id;
          }
        });
      }
    }).catchError((_) {
      if (mounted) {
        setState(() => _isLoadingSlots = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // While the order request is in flight, leaving checkout would orphan the
    // result (the order is created but the success screen is never shown).
    final isPlacingOrder =
        context.select<OrderBloc, bool>((bloc) => bloc.state is OrderPlacing);

    return PopScope(
      canPop: !isPlacingOrder,
      child: BlocListener<OrderBloc, OrderState>(
      listener: (context, state) {
        if (state is OrderPlacedSuccess) {
          // Clear cart on successful order
          context.read<CartBloc>().add(ClearCartEvent());

          // Trigger order placed push notification immediately with delivery PIN
          FirebaseNotificationService.instance.showOrderPlacedNotification(
            orderId: state.order.apiId,
            orderLabel: state.order.id,
            amountText: CurrencyFormatter.format(state.order.total),
            deliveryOtp: state.order.deliveryOtp,
          );

          // Navigate to celebration order success
          Navigator.pushReplacement(
            context,
            FadeScalePageRoute(
              page: OrderSuccessScreen(order: state.order),
            ),
          );
        } else if (state is OrderError && state is! OrderActionFailed) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text(state.message), backgroundColor: AppColors.error),
          );
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text('Select Payment & Slot',
              style: AppTextStyles.heading2.copyWith(fontSize: 18)),
          backgroundColor: Colors.white,
          elevation: 0.5,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            // maybePop respects the PopScope above (disabled while placing).
            onPressed: isPlacingOrder ? null : () => Navigator.maybePop(context),
          ),
        ),
        body: BlocBuilder<CartBloc, CartState>(
          builder: (context, cartState) {
            if (cartState.items.isEmpty) return _buildEmptyCheckout(context);
            return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Delivery Address Card
              BlocBuilder<AddressBloc, AddressState>(
                builder: (context, addrState) {
                  final address = (addrState is AddressLoaded
                          ? (addrState.deliveryAddress ??
                              addrState.selectedAddress)
                          : null) ??
                      const AddressModel(
                        id: '',
                        title: 'No address selected',
                        recipientName: '',
                        phone: '',
                        houseNumber: '',
                        streetAddress: 'Please add a delivery address',
                        city: '',
                        postalCode: '',
                      );

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.location_on,
                                    color: AppColors.primary, size: 20),
                                const SizedBox(width: 8),
                                Text(
                                  'Delivery to: ${address.title}',
                                  style: AppTextStyles.heading3
                                      .copyWith(fontSize: 14.5),
                                ),
                              ],
                            ),
                            TextButton(
                              onPressed: () =>
                                  LocationBottomSheet.show(context),
                              child: Text(
                                'CHANGE',
                                style: AppTextStyles.button.copyWith(
                                  color: AppColors.primary,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          address.fullAddress,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),

              const SizedBox(height: 16),

              // Delivery Slot Selector via ExpansionTile (GET /api/v1/delivery-slots?includeInactive=true)
              Builder(
                builder: (context) {
                  DeliverySlotModel? currentSlot;
                  for (final s in _serverSlots) {
                    if (s.id == _selectedSlot) {
                      currentSlot = s;
                      break;
                    }
                  }
                  final slotSubtitle = currentSlot != null
                      ? '${currentSlot.name} (${currentSlot.startTime.isNotEmpty ? '${currentSlot.startTime} - ${currentSlot.endTime}' : 'Selected'})'
                      : (_isLoadingSlots
                          ? 'Loading available slots...'
                          : 'Tap to choose delivery time');

                  return Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Theme(
                      data: Theme.of(context).copyWith(
                        dividerColor: Colors.transparent,
                      ),
                      child: ExpansionTile(
                        initiallyExpanded: false,
                        tilePadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 2,
                        ),
                        childrenPadding:
                            const EdgeInsets.fromLTRB(14, 0, 14, 14),
                        leading: const Icon(
                          Icons.schedule_rounded,
                          color: AppColors.primary,
                          size: 22,
                        ),
                        title: Text(
                          'Choose Delivery Slot',
                          style: AppTextStyles.heading3.copyWith(fontSize: 14.5),
                        ),
                        subtitle: Text(
                          slotSubtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: currentSlot != null
                                ? AppColors.primary
                                : AppColors.textSecondary,
                            fontSize: 12,
                            fontWeight: currentSlot != null
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                        children: [
                          if (_serverSlots.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                _isLoadingSlots
                                    ? 'Loading available delivery slots...'
                                    : 'No delivery slots available.',
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            )
                          else
                            ...List.generate(_serverSlots.length, (i) {
                              final slot = _serverSlots[i];
                              final timeRange = [
                                if (slot.startTime.isNotEmpty) slot.startTime,
                                if (slot.endTime.isNotEmpty) slot.endTime,
                              ].join(' - ');
                              final subtitle = [
                                if (timeRange.isNotEmpty) timeRange,
                                if (slot.maxOrders > 0)
                                  'Max ${slot.maxOrders} orders',
                              ].join(' • ');
                              return Padding(
                                padding: EdgeInsets.only(
                                  bottom: i == _serverSlots.length - 1 ? 0 : 8,
                                ),
                                child: _buildSlotTile(
                                  id: slot.id,
                                  title: slot.name,
                                  subtitle: subtitle,
                                  isActive: slot.isActive,
                                  badge: !slot.isActive
                                      ? 'INACTIVE'
                                      : (i == 0 ? 'AVAILABLE' : null),
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 20),

              // Delivery Instructions Card
              SizedBox(
                width: double.infinity,
                child: BlocBuilder<CartBloc, CartState>(
                  builder: (context, state) {
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: AppColors.border),
                      ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Delivery Instructions',
                            style: AppTextStyles.heading3
                                .copyWith(fontSize: 14)),
                        const SizedBox(height: 10),
                        Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: _buildInstructionChip(context, state, _instructions[0])),
                                const SizedBox(width: 8),
                                Expanded(child: _buildInstructionChip(context, state, _instructions[1])),
                                const SizedBox(width: 8),
                                Expanded(child: _buildInstructionChip(context, state, _instructions[2])),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(child: _buildInstructionChip(context, state, _instructions[3])),
                                const SizedBox(width: 8),
                                Expanded(child: _buildInstructionChip(context, state, _instructions[4])),
                                const SizedBox(width: 8),
                                Expanded(child: _buildInstructionChip(context, state, _instructions[5])),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 20),

              // Payment Method Options
              Text('Payment Options',
                  style: AppTextStyles.heading3.copyWith(fontSize: 15)),
              const SizedBox(height: 10),

              // UPI Option
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: _selectedPaymentMethod == 'upi'
                        ? AppColors.primary
                        : AppColors.border,
                    width: _selectedPaymentMethod == 'upi' ? 1.8 : 1,
                  ),
                ),
                child: Column(
                  children: [
                    Material(
                      color: Colors.transparent,
                      child: RadioListTile<String>(
                        value: 'upi',
                        groupValue: _selectedPaymentMethod,
                        activeColor: AppColors.primary,
                        title: Row(
                          children: [
                            const Icon(Icons.account_balance_wallet_outlined,
                                color: AppColors.primary, size: 22),
                            const SizedBox(width: 10),
                            Text('UPI (Google Pay, PhonePe, Paytm)',
                                style: AppTextStyles.heading3
                                    .copyWith(fontSize: 12)),
                          ],
                        ),
                        onChanged: (val) =>
                            setState(() => _selectedPaymentMethod = val!),
                      ),
                    ),
                    if (_selectedPaymentMethod == 'upi') ...[
                      const Divider(height: 1, color: AppColors.divider),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                        child: Row(
                          children: [
                            Expanded(
                              child: _UpiAppTile(
                                name: 'Google Pay',
                                isSelected: _selectedUpiApp == 'Google Pay',
                                color: const Color(0xFF4285F4),
                                onTap: () => setState(
                                    () => _selectedUpiApp = 'Google Pay'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _UpiAppTile(
                                name: 'PhonePe',
                                isSelected: _selectedUpiApp == 'PhonePe',
                                color: const Color(0xFF5F259F),
                                onTap: () =>
                                    setState(() => _selectedUpiApp = 'PhonePe'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _UpiAppTile(
                                name: 'Paytm',
                                isSelected: _selectedUpiApp == 'Paytm',
                                color: const Color(0xFF002970),
                                onTap: () =>
                                    setState(() => _selectedUpiApp = 'Paytm'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // Cash on Delivery Option
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: _selectedPaymentMethod == 'cod'
                        ? AppColors.primary
                        : AppColors.border,
                    width: _selectedPaymentMethod == 'cod' ? 1.8 : 1,
                  ),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: RadioListTile<String>(
                    value: 'cod',
                    groupValue: _selectedPaymentMethod,
                    activeColor: AppColors.primary,
                    title: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Image.asset(
                            AppAssets.cash,
                            width: 22,
                            height: 22,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Icon(
                                Icons.money_rounded,
                                color: Color(0xFF2E7D32),
                                size: 22),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Cash on Delivery (COD)',
                                style: AppTextStyles.heading3
                                    .copyWith(fontSize: 14)),
                            Text(
                              'Pay cash or UPI scan at your door upon delivery',
                              style: AppTextStyles.bodySmall
                                  .copyWith(fontSize: 8.5),
                            ),
                          ],
                        ),
                      ],
                    ),
                    onChanged: (val) =>
                        setState(() => _selectedPaymentMethod = val!),
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // Card Option
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: _selectedPaymentMethod == 'card'
                        ? AppColors.primary
                        : AppColors.border,
                    width: _selectedPaymentMethod == 'card' ? 1.8 : 1,
                  ),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: RadioListTile<String>(
                    value: 'card',
                    groupValue: _selectedPaymentMethod,
                    activeColor: AppColors.primary,
                    title: Row(
                      children: [
                        const Icon(Icons.credit_card_rounded,
                            color: AppColors.accentOrange, size: 22),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text('Credit / Debit Card (Visa, RuPay, MC)',
                              style:
                                  AppTextStyles.heading3.copyWith(fontSize: 14)),
                        ),
                      ],
                    ),
                    onChanged: (val) =>
                        setState(() => _selectedPaymentMethod = val!),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Order Summary Mini Breakdown
              BlocBuilder<CartBloc, CartState>(
                builder: (context, cartState) {
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('${cartState.totalItemCount} Items Total',
                                style: AppTextStyles.bodyMedium),
                            Text(CurrencyFormatter.format(cartState.subtotal),
                                style: AppTextStyles.bodyMedium),
                          ],
                        ),
                        if (cartState.couponDiscount > 0) ...[
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Coupon Savings',
                                  style: AppTextStyles.bodyMedium
                                      .copyWith(color: AppColors.primary)),
                              Text(
                                  '- ${CurrencyFormatter.format(cartState.couponDiscount)}',
                                  style: AppTextStyles.bodyMedium.copyWith(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ],
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Delivery & Handling',
                                style: TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary)),
                            Text(
                              CurrencyFormatter.format(cartState.deliveryFee +
                                  cartState.handlingFee),
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        const Divider(height: 18, color: AppColors.divider),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Amount to Pay',
                                style: AppTextStyles.heading2
                                    .copyWith(fontSize: 16)),
                            Text(
                              CurrencyFormatter.format(cartState.grandTotal),
                              style: AppTextStyles.heading1.copyWith(
                                fontSize: 18,
                                color: AppColors.primary,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
            );
          },
        ),

        // Bottom Place Order CTA
        bottomNavigationBar: BlocBuilder<CartBloc, CartState>(
          builder: (context, cartState) {
            return BlocBuilder<OrderBloc, OrderState>(
              builder: (context, orderState) {
                final isPlacing = orderState is OrderPlacing;

                return Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 10,
                        offset: const Offset(0, -3),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            CurrencyFormatter.format(cartState.grandTotal),
                            style: AppTextStyles.heading1.copyWith(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            'TOTAL PAYABLE',
                            style: AppTextStyles.bodySmall.copyWith(
                              fontSize: 10,
                              color: AppColors.textMuted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isPlacing ? null : _onPlaceOrder,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(5)),
                          ),
                          child: isPlacing
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                      color: Colors.white, strokeWidth: 2.5),
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.lock_outline_rounded,
                                        size: 18, color: Colors.white),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Place Order',
                                      style: AppTextStyles.button.copyWith(
                                          color: Colors.white, fontSize: 15),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
      ),
    );
  }

  Widget _buildEmptyCheckout(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 140,
              height: 140,
              child: Center(
                child: Icon(
                  Icons.shopping_cart_outlined,
                  size: 120,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'No Items to Checkout',
              style: AppTextStyles.heading1.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Add some groceries to your cart first, then come back to place your order.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: () => MainNavigationScreen.goHome(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  'Browse Products',
                  style: AppTextStyles.button.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlotTile({
    required String id,
    required String title,
    required String subtitle,
    bool isActive = true,
    String? badge,
  }) {
    final isSelected = _selectedSlot == id;
    return GestureDetector(
      onTap: isActive ? () => setState(() => _selectedSlot = id) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primaryLight.withOpacity(0.4)
              : Colors.white,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Opacity(
          opacity: isActive ? 1.0 : 0.6,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: AppTextStyles.heading3.copyWith(
                              fontSize: 13.5,
                              color: isSelected
                                  ? AppColors.primaryDark
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.accentYellow,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              badge,
                              style: AppTextStyles.bodySmall.copyWith(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                color: isSelected ? AppColors.primary : AppColors.border,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInstructionChip(BuildContext context, CartState state, String inst) {
    final isSelected = state.deliveryInstruction == inst;
    return GestureDetector(
      onTap: () {
        final newInst = isSelected ? '' : inst;
        context.read<CartBloc>().add(SetDeliveryInstructionEvent(newInst));
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryLight : const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Text(
          inst,
          textAlign: TextAlign.center,
          style: AppTextStyles.bodySmall.copyWith(
            color: isSelected ? AppColors.primaryDark : AppColors.textPrimary,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            fontSize: 11,
          ),
        ),
      ),
    );
  }
}

// ─── UPI App Tile (Compact, light border only) ────────────────────────────────

class _UpiAppTile extends StatelessWidget {
  final String name;
  final bool isSelected;
  final Color color;
  final VoidCallback onTap;

  const _UpiAppTile({
    required this.name,
    required this.isSelected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: isSelected ? AppColors.primary : const Color(0xFFE5E7EB),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: _appLogo(name),
            ),
            const SizedBox(height: 4),
            Text(
              name,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF4B5563),
                fontFamily: 'Manrope',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _appLogo(String appName) {
    String? assetPath;
    switch (appName) {
      case 'Google Pay':
        assetPath = AppAssets.googlePay;
        break;
      case 'PhonePe':
        assetPath = AppAssets.phonePe;
        break;
      case 'Paytm':
        assetPath = AppAssets.paytm;
        break;
    }

    if (assetPath != null) {
      return Image.asset(
        assetPath,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) =>
            Icon(Icons.payment_rounded, color: color, size: 22),
      );
    }
    return Icon(Icons.payment_rounded, color: color, size: 22);
  }
}
