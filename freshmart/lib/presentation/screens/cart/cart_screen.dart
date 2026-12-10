import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../blocs/address/address_bloc.dart';
import '../../../blocs/address/address_event.dart';
import '../../../blocs/address/address_state.dart';
import '../../../blocs/auth/auth_bloc.dart';
import '../../../blocs/auth/auth_state.dart';
import '../../../blocs/cart/cart_bloc.dart';
import '../../../blocs/cart/cart_event.dart';
import '../../../blocs/cart/cart_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_ui.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/page_transitions.dart';
import '../../../data/repositories/store_settings_repository.dart';
import '../../widgets/empty_cart.dart';
import '../../widgets/location_bottom_sheet.dart';
import '../../widgets/quantity_button.dart';
import '../auth/login_screen.dart';
import '../checkout/checkout_screen.dart';
import '../main_navigation_screen.dart';
import '../profile/coupons_offers_screen.dart';
import '../../../core/utils/app_navigation.dart';

class CartScreen extends StatefulWidget {
  final bool isRootTab;

  const CartScreen({
    super.key,
    this.isRootTab = false,
  });

  /// Navigates to the Coupons & Offers page (`CouponsOffersScreen`).
  static void showCouponsSheet(BuildContext context) {
    AppNav.push(
      context,
      SmoothPageRoute(page: const CouponsOffersScreen()),
    );
  }

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final List<String> _instructions = [
    'Leave at door 🚪',
    'Do not ring bell 🔕',
    'Avoid calling 📵',
    'Pet at home 🐕',
    'Handle with care 📦',
    'Knock gently 🔔',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<CartBloc>().add(const LoadCartEvent());
      context.read<AddressBloc>().add(LoadAddressesEvent());
    });
  }

  void _showCouponSheet() {
    CartScreen.showCouponsSheet(context);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<CartBloc, CartState>(
      listener: (context, state) {
        if (state.errorMessage != null) {
          AppSnackBar.error(context, state.errorMessage!);
        }
      },
      builder: (context, state) {
        final authState = context.watch<AuthBloc>().state;
        if (authState is! AuthenticatedState) {
          return Scaffold(
            backgroundColor: Colors.white,
            appBar: AppBar(
              backgroundColor: Colors.white,
              elevation: 0.5,
              leading: widget.isRootTab
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded,
                          size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
              title: Text('My Cart',
                  style: AppTextStyles.heading3.copyWith(fontSize: 18)),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 100,
                      height: 100,
                      decoration: const BoxDecoration(
                        color: AppColors.primaryLight,
                        shape: BoxShape.circle,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          const Icon(
                            Icons.shopping_bag_outlined,
                            size: 48,
                            color: AppColors.primary,
                          ),
                          Positioned(
                            right: 8,
                            bottom: 8,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: AppColors.accentOrange,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.lock_rounded,
                                  size: 14, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Please sign in to continue',
                      style: AppTextStyles.heading1.copyWith(fontSize: 22),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Log in to view your cart items, apply discount coupons & enjoy 10-20 min quick delivery.',
                      style: AppTextStyles.subtitle
                          .copyWith(fontSize: 13, height: 1.4),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          AppNav.push(
                            context,
                            SmoothPageRoute(page: const LoginScreen()),
                          );
                        },
                        icon: const Icon(Icons.login_rounded,
                            size: 18, color: Colors.white),
                        label: Text('Login to View Cart',
                            style: AppTextStyles.button
                                .copyWith(color: Colors.white, fontSize: 15)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0.5,
            leading: widget.isRootTab
                ? null
                : IconButton(
                    icon:
                        const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Checkout Cart',
                    style: AppTextStyles.heading3.copyWith(fontSize: 17)),
                if (state.items.isNotEmpty)
                  Text(
                    [
                      '${state.totalItemCount} items',
                      if (StoreSettingsRepository
                          .instance.current.storeName
                          .trim()
                          .isNotEmpty)
                        StoreSettingsRepository.instance.current.storeName
                            .trim(),
                    ].join(' • '),
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            actions: [
              if (state.items.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded,
                      color: AppColors.error),
                  onPressed: () async {
                    final confirmed = await AppDialog.confirm(
                      context,
                      title: 'Clear Cart?',
                      message:
                          'Are you sure you want to remove all items from your cart?',
                      confirmLabel: 'Clear',
                      cancelLabel: 'Cancel',
                      isDestructive: true,
                      icon: Icons.delete_outline_rounded,
                    );
                    if (confirmed == true && context.mounted) {
                      context.read<CartBloc>().add(ClearCartEvent());
                    }
                  },
                ),
            ],
          ),
          body: state.items.isEmpty
              ? _buildEmptyCart(context)
              : SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Delivery ETA Banner
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: AppColors.primary.withOpacity(0.3)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.bolt,
                                  color: Colors.white, size: 16),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    StoreSettingsRepository.instance.current
                                            .storeName
                                            .trim()
                                            .isNotEmpty
                                        ? 'Fulfilled by ${StoreSettingsRepository.instance.current.storeName.trim()}'
                                        : 'Express Grocery Delivery',
                                    style: AppTextStyles.heading3.copyWith(
                                      fontSize: 13,
                                      color: AppColors.primaryDark,
                                    ),
                                  ),
                                  Text(
                                    StoreSettingsRepository.instance.current
                                            .address
                                            .trim()
                                            .isNotEmpty
                                        ? 'Shipment 1 of 1 • ${StoreSettingsRepository.instance.current.address.trim()}'
                                        : 'Shipment 1 of 1 • ${state.totalItemCount} items in cart',
                                    style: AppTextStyles.bodySmall.copyWith(
                                      color: AppColors.primaryDark
                                          .withOpacity(0.8),
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Delivery Address Card (Tappable)
                      BlocBuilder<AddressBloc, AddressState>(
                        builder: (context, addrState) {
                          String addressText = 'Add or select a delivery address';
                          String title = 'Select Address';
                          if (addrState is AddressLoaded &&
                              addrState.selectedAddress != null) {
                            title = addrState.selectedAddress!.title;
                            addressText =
                                addrState.selectedAddress!.fullAddress;
                          }

                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.location_on_rounded,
                                    color: AppColors.primary, size: 22),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Delivering to $title',
                                        style: AppTextStyles.heading3
                                            .copyWith(fontSize: 13.5),
                                      ),
                                      Text(
                                        addressText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTextStyles.bodySmall
                                            .copyWith(fontSize: 11),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      LocationBottomSheet.show(context),
                                  child: Text(
                                    'CHANGE',
                                    style: AppTextStyles.button.copyWith(
                                      color: AppColors.primary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 14),

                      // Cart Items Container
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Review Items',
                                style: AppTextStyles.heading3
                                    .copyWith(fontSize: 15)),
                            const SizedBox(height: 12),
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: state.items.length,
                              separatorBuilder: (_, __) => const Divider(
                                  height: 20, color: AppColors.divider),
                              itemBuilder: (context, index) {
                                final item = state.items[index];
                                return Row(
                                  children: [
                                    // Thumbnail
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: Container(
                                        width: 54,
                                        height: 54,
                                        color: const Color(0xFFF9FAFB),
                                        child: item.product.imageUrl
                                                .trim()
                                                .isNotEmpty
                                            ? Image.network(
                                                item.product.imageUrl,
                                                fit: BoxFit.cover,
                                                errorBuilder: (context, error,
                                                        stackTrace) =>
                                                    const Icon(Icons.eco,
                                                        color:
                                                            AppColors.primary),
                                              )
                                            : const Icon(Icons.eco,
                                                color: AppColors.primary),
                                      ),
                                    ),
                                    const SizedBox(width: 12),

                                    // Title & Price
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.product.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTextStyles.heading3
                                                .copyWith(fontSize: 13),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            item.product.unit,
                                            style: AppTextStyles.bodySmall
                                                .copyWith(
                                              color: AppColors.textMuted,
                                              fontSize: 11,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            CurrencyFormatter.format(
                                                item.totalPrice),
                                            style: AppTextStyles.priceMain
                                                .copyWith(fontSize: 13.5),
                                          ),
                                        ],
                                      ),
                                    ),

                                    // Quantity Buttons
                                    QuantityButton(
                                      quantity: item.quantity,
                                      height: 32,
                                      width: 78,
                                      onIncrement: () {
                                        context.read<CartBloc>().add(
                                              AddToCartEvent(item.product,
                                                  quantity: 1),
                                            );
                                      },
                                      onDecrement: () {
                                        context.read<CartBloc>().add(
                                              UpdateQuantityEvent(
                                                  item.product.id,
                                                  item.quantity - 1),
                                            );
                                      },
                                    ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Coupon Box
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: state.appliedCoupon == null
                            ? Row(
                                children: [
                                  const Icon(Icons.local_offer_outlined,
                                      color: AppColors.primary, size: 22),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('Apply Coupon Code',
                                            style: AppTextStyles.heading3
                                                .copyWith(fontSize: 13.5)),
                                        Text(
                                          'Avail offers & extra discounts',
                                          style: AppTextStyles.bodySmall
                                              .copyWith(
                                                  color: AppColors.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: _showCouponSheet,
                                    child: Text(
                                      'SELECT',
                                      style: AppTextStyles.button.copyWith(
                                          color: AppColors.primary,
                                          fontSize: 12),
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryLight,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.check,
                                        color: AppColors.primary, size: 16),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Coupon "${state.appliedCoupon!.code}" applied',
                                          style:
                                              AppTextStyles.heading3.copyWith(
                                            fontSize: 13.5,
                                            color: AppColors.primaryDark,
                                          ),
                                        ),
                                        Text(
                                          'You saved ${CurrencyFormatter.format(state.couponDiscount)}!',
                                          style:
                                              AppTextStyles.bodySmall.copyWith(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.close,
                                        size: 18, color: AppColors.textMuted),
                                    onPressed: () {
                                      context
                                          .read<CartBloc>()
                                          .add(RemoveCouponEvent());
                                    },
                                  ),
                                ],
                              ),
                      ),

                      const SizedBox(height: 14),

                      // Delivery Instructions
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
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
                      ),

                      const SizedBox(height: 14),

                      // Bill Summary Card
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Bill Summary',
                                style: AppTextStyles.heading3
                                    .copyWith(fontSize: 15)),
                            const SizedBox(height: 12),
                            _buildBillRow('Item Total',
                                CurrencyFormatter.format(state.subtotal)),
                            if (state.couponDiscount > 0)
                              _buildBillRow(
                                'Coupon Discount',
                                '- ${CurrencyFormatter.format(state.couponDiscount)}',
                                isHighlight: true,
                              ),
                            _buildBillRow(
                              'Delivery Partner Fee',
                              state.deliveryFee == 0
                                  ? 'FREE'
                                  : CurrencyFormatter.format(state.deliveryFee),
                              isHighlight: state.deliveryFee == 0,
                            ),
                            _buildBillRow('Handling & Packaging',
                                CurrencyFormatter.format(state.handlingFee)),
                            const Divider(height: 20, color: AppColors.divider),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Grand Total',
                                    style: AppTextStyles.heading2
                                        .copyWith(fontSize: 16)),
                                Text(
                                  CurrencyFormatter.format(state.grandTotal),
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
                      ),

                      // Savings Banner
                      if (state.totalSavings > 0) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F5E9),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Text('🎉', style: TextStyle(fontSize: 18)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Yay! You are saving ${CurrencyFormatter.format(state.totalSavings)} on this order!',
                                  style: AppTextStyles.bodySmall.copyWith(
                                    color: AppColors.primaryDark,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

          // Bottom Fixed Checkout CTA
          bottomNavigationBar: state.items.isEmpty
              ? null
              : Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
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
                      // Total Breakdown preview
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            CurrencyFormatter.format(state.grandTotal),
                            style: AppTextStyles.heading1.copyWith(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            'VIEW DETAILED BILL',
                            style: AppTextStyles.bodySmall.copyWith(
                              fontSize: 10,
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 20),

                      // Proceed to Pay CTA Button
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            AppNav.push(
                              context,
                              SmoothPageRoute(page: const CheckoutScreen()),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Select Payment',
                                style: AppTextStyles.button.copyWith(
                                    color: Colors.white, fontSize: 14.5),
                              ),
                              const SizedBox(width: 6),
                              const Icon(Icons.arrow_forward_rounded,
                                  size: 18, color: Colors.white),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }

  Widget _buildBillRow(String title, String value, {bool isHighlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title,
              style: AppTextStyles.bodyMedium
                  .copyWith(color: AppColors.textSecondary, fontSize: 13)),
          Text(
            value,
            style: AppTextStyles.bodyMedium.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: isHighlight ? AppColors.primary : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCart(BuildContext context) {
    return EmptyCartView(
      // Returns to the dashboard Home tab (works from both the Cart tab and
      // a Cart screen pushed on top of other screens).
      onStartShopping: () => MainNavigationScreen.goHome(context),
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
          borderRadius: BorderRadius.circular(10),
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
