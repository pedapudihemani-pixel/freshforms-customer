import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../blocs/cart/cart_bloc.dart';
import '../../../blocs/cart/cart_event.dart';
import '../../../blocs/cart/cart_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_ui.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../data/models/coupon_model.dart';

class CouponsOffersScreen extends StatefulWidget {
  const CouponsOffersScreen({super.key});

  @override
  State<CouponsOffersScreen> createState() => _CouponsOffersScreenState();
}

class _CouponsOffersScreenState extends State<CouponsOffersScreen> {
  final TextEditingController _couponController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<CartBloc>().add(const LoadCouponsEvent());
      }
    });
  }

  @override
  void dispose() {
    _couponController.dispose();
    super.dispose();
  }

  void _applyTypedCode() {
    final code = _couponController.text.trim().toUpperCase();
    if (code.isEmpty) {
      AppSnackBar.error(context, 'Please enter a coupon code');
      return;
    }
    FocusScope.of(context).unfocus();
    context.read<CartBloc>().add(
          ApplyCouponEvent(
            CouponModel(
              code: code,
              title: code,
              description: 'Applied coupon $code',
            ),
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Coupons & Offers',
          style: AppTextStyles.heading2.copyWith(fontSize: 18),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: BlocConsumer<CartBloc, CartState>(
        listenWhen: (prev, curr) =>
            (curr.errorMessage != null &&
                curr.errorMessage != prev.errorMessage) ||
            (curr.appliedCoupon != null &&
                curr.appliedCoupon?.code != prev.appliedCoupon?.code),
        listener: (context, state) {
          if (state.errorMessage != null) {
            AppSnackBar.error(context, state.errorMessage!);
          } else if (state.appliedCoupon != null) {
            _couponController.clear();
            AppSnackBar.success(
              context,
              'Coupon "${state.appliedCoupon!.code}" applied! 🎉',
            );
          }
        },
        builder: (context, state) {
          final query = _couponController.text.trim().toUpperCase();
          final filteredCoupons = query.isEmpty
              ? state.availableCoupons
              : state.availableCoupons.where((c) {
                  return c.code.toUpperCase().contains(query) ||
                      c.title.toUpperCase().contains(query) ||
                      c.description.toUpperCase().contains(query);
                }).toList();

          return Column(
            children: [
              // Top Search & Promo Code Input Bar
              Container(
                margin: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: AppColors.border),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 14),
                    const Icon(
                      Icons.search_rounded,
                      color: AppColors.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _couponController,
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.search,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _applyTypedCode(),
                        style: AppTextStyles.heading3.copyWith(
                          fontSize: 14,
                          letterSpacing: 0.5,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Search or enter coupon code...',
                          hintStyle: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    if (_couponController.text.trim().isNotEmpty) ...[
                      IconButton(
                        icon: const Icon(Icons.clear_rounded,
                            size: 18, color: AppColors.textMuted),
                        onPressed: () {
                          _couponController.clear();
                          setState(() {});
                        },
                      ),
                      Container(
                        height: 32,
                        margin: const EdgeInsets.only(right: 8),
                        child: ElevatedButton(
                          onPressed: _applyTypedCode,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                          child: const Text(
                            'APPLY',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Clean Header Below Top Search (Single clean text, shown when coupons exist)
              if (filteredCoupons.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 10),
                  child: Center(
                    child: Text(
                      'Available Coupons & Offers',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.heading3.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),

              // Applied Coupon Pill (Centered)
              if (state.appliedCoupon != null)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: const Color(0xFFA5D6A7)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.primary,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              'Coupon "${state.appliedCoupon!.code}" applied!',
                              textAlign: TextAlign.center,
                              style: AppTextStyles.heading3.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryDark,
                              ),
                            ),
                            if (state.couponDiscount > 0)
                              Text(
                                'Saving ${CurrencyFormatter.format(state.couponDiscount)} on your cart',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: AppColors.textMuted,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () {
                          context.read<CartBloc>().add(RemoveCouponEvent());
                        },
                      ),
                    ],
                  ),
                ),

              // Available Coupons or Empty State
              Expanded(
                child: state.isLoadingCoupons && state.availableCoupons.isEmpty
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: AppColors.primary,
                        ),
                      )
                    : filteredCoupons.isEmpty
                        ? Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 32),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 72,
                                    height: 72,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryLight,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: AppColors.primary.withOpacity(0.3),
                                        width: 1.5,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.local_offer_outlined,
                                      size: 34,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    query.isEmpty
                                        ? 'No Coupons Available'
                                        : 'No Coupons Found',
                                    textAlign: TextAlign.center,
                                    style: AppTextStyles.heading2.copyWith(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    query.isEmpty
                                        ? 'Enter your coupon code in the search bar above and tap APPLY to unlock instant savings.'
                                        : 'No coupon matching "$query". Tap APPLY above to try this code on your cart.',
                                    textAlign: TextAlign.center,
                                    style: AppTextStyles.bodySmall.copyWith(
                                      color: AppColors.textSecondary,
                                      fontSize: 12.5,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            physics: const BouncingScrollPhysics(),
                            itemCount: filteredCoupons.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final coupon = filteredCoupons[index];
                              final isApplied =
                                  state.appliedCoupon?.code == coupon.code;
                              final hasItems = state.items.isNotEmpty;
                              final needed =
                                  coupon.minOrderAmount - state.subtotal;
                              final canApply = !hasItems || needed <= 0;

                              return Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: isApplied
                                      ? AppColors.primaryLight.withOpacity(0.35)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: isApplied
                                        ? AppColors.primary
                                        : AppColors.border,
                                    width: isApplied ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.primaryLight,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: AppColors.primary
                                              .withOpacity(0.4),
                                        ),
                                      ),
                                      child: Text(
                                        coupon.code,
                                        style: AppTextStyles.heading3.copyWith(
                                          fontSize: 12,
                                          color: AppColors.primaryDark,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            coupon.title,
                                            style: AppTextStyles.heading3
                                                .copyWith(fontSize: 14),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            coupon.description,
                                            style:
                                                AppTextStyles.bodySmall.copyWith(
                                              color: AppColors.textSecondary,
                                              fontSize: 12,
                                            ),
                                          ),
                                          if (hasItems && needed > 0) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              'Add ${CurrencyFormatter.format(needed)} more to unlock',
                                              style: AppTextStyles.bodySmall
                                                  .copyWith(
                                                color: AppColors.accentOrange,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: isApplied
                                          ? null
                                          : () {
                                              if (!hasItems) {
                                                Clipboard.setData(
                                                  ClipboardData(
                                                      text: coupon.code),
                                                );
                                                AppSnackBar.success(
                                                  context,
                                                  'Coupon "${coupon.code}" copied! Add items to cart to apply.',
                                                );
                                                return;
                                              }
                                              context
                                                  .read<CartBloc>()
                                                  .add(ApplyCouponEvent(coupon));
                                            },
                                      child: Text(
                                        isApplied
                                            ? 'APPLIED'
                                            : (hasItems
                                                ? (canApply ? 'APPLY' : 'TRY')
                                                : 'COPY'),
                                        style: AppTextStyles.button.copyWith(
                                          color: isApplied
                                              ? AppColors.textMuted
                                              : AppColors.primary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
            ],
          );
        },
      ),
    );
  }
}

