import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:share_plus/share_plus.dart';
import '../../../blocs/auth/auth_bloc.dart';
import '../../../blocs/auth/auth_state.dart';
import '../../../blocs/cart/cart_bloc.dart';
import '../../../blocs/cart/cart_event.dart';
import '../../../blocs/cart/cart_state.dart';
import '../../../blocs/product/product_bloc.dart';
import '../../../blocs/product/product_event.dart';
import '../../../blocs/product/product_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_animations.dart';
import '../../../core/utils/app_ui.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/page_transitions.dart';
import '../../../data/repositories/store_settings_repository.dart';
import '../../widgets/auth/login_prompt_sheet.dart';
import '../../widgets/product_card.dart';
import '../../widgets/product_image_carousel.dart';
import '../../widgets/quantity_button.dart';
import '../cart/cart_screen.dart';
import '../../../core/utils/app_navigation.dart';

class ProductDetailsScreen extends StatefulWidget implements RepeatableScreen {
  final String productId;
  final String? heroTag;

  const ProductDetailsScreen({
    super.key,
    required this.productId,
    this.heroTag,
  });

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  String get productId => widget.productId;
  String? get heroTag => widget.heroTag;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ProductBloc>().add(LoadProductDetailEvent(productId));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProductBloc, ProductState>(
      builder: (context, productState) {
        if (productState is! ProductLoaded) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final product = productState.allProducts.firstWhere(
          (p) => p.id == productId,
          orElse: () => productState.allProducts.first,
        );

        final isWishlisted = productState.wishlistedIds.contains(product.id);
        final similarProducts = productState.allProducts
            .where(
                (p) => p.categoryId == product.categoryId && p.id != product.id)
            .take(4)
            .toList();

        return BlocBuilder<CartBloc, CartState>(
          builder: (context, cartState) {
            final quantity = cartState.getQuantity(product.id);

            return PageEntranceWrapper(
              duration: const Duration(milliseconds: 400),
              child: Scaffold(
                backgroundColor: Colors.white,
                appBar: AppBar(
                  backgroundColor: Colors.white,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  leading: PressableScale(
                    pressScale: 0.9,
                    onTap: () => Navigator.pop(context),
                    child: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  actions: [
                    // Wishlist — Spring heart
                    BounceIn(
                      delay: const Duration(milliseconds: 200),
                      child: IconButton(
                        icon: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 280),
                          reverseDuration: const Duration(milliseconds: 160),
                          transitionBuilder: (child, anim) {
                            // Strictly bounded fade — NEVER causes t>1 crash
                            final fade = CurvedAnimation(
                              parent: anim,
                              curve: Curves.easeOutCubic,
                              reverseCurve: Curves.easeInCubic,
                            );
                            // Safe bouncy scale — clamp inside curve itself
                            final safeBounce = anim.drive(
                              Tween<double>(begin: 0.75, end: 1.0).chain(
                                CurveTween(curve: _SafeHeartBounce()),
                              ),
                            );
                            return FadeTransition(
                              opacity: fade,
                              child: ScaleTransition(
                                  scale: safeBounce, child: child),
                            );
                          },
                          child: Icon(
                            isWishlisted
                                ? Icons.favorite
                                : Icons.favorite_border_rounded,
                            key: ValueKey(isWishlisted),
                            color: isWishlisted
                                ? AppColors.error
                                : const Color(0xFF334155),
                            weight: isWishlisted ? 700 : 400,
                          ),
                        ),
                        onPressed: () {
                          context.read<ProductBloc>().add(
                                ToggleWishlistEvent(product.id),
                              );
                          AppSnackBar.show(
                            context,
                            message: isWishlisted
                                ? '${product.name} removed from wishlist'
                                : '${product.name} added to wishlist ❤️',
                            type: isWishlisted
                                ? SnackType.info
                                : SnackType.success,
                          );
                        },
                      ),
                    ),
                    // Share — pop-in
                    BounceIn(
                      delay: const Duration(milliseconds: 260),
                      child: IconButton(
                        icon: const Icon(Icons.share_outlined,
                            color: Color(0xFF334155)),
                        onPressed: () {
                          final storeName = StoreSettingsRepository
                              .instance.current.storeName
                              .trim();
                          final brand =
                              storeName.isNotEmpty ? storeName : 'Freshies Farms';
                          Share.share(
                            '🛒 Check out ${product.name} on $brand!\n'
                            '${product.unit} for just ${CurrencyFormatter.format(product.price)}',
                            subject: '$brand — ${product.name}',
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
                body: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Auto-sliding image carousel ─────────────────
                      ScrollFadeIn(
                        delay: const Duration(milliseconds: 60),
                        child: Stack(
                          children: [
                            ProductImageCarousel(
                              images: product.allImages,
                              height: 300,
                              heroTag: heroTag ?? 'product_img_${product.id}',
                              dotActiveColor: AppColors.primary,
                            ),
                            // Badges overlay
                            Positioned(
                              top: 12,
                              left: 16,
                              child: Row(
                                children: [
                                  if (product.discountPercentage > 0)
                                    AnimatedBadgePop(
                                      show: true,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            colors: [
                                              Color(0xFFFF6B35),
                                              Color(0xFFF56565)
                                            ],
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFFFF6B35)
                                                  .withOpacity(0.3),
                                              blurRadius: 6,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: Text(
                                          '${product.discountPercentage}% OFF',
                                          style: AppTextStyles.discountBadge
                                              .copyWith(
                                            fontSize: 11.5,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (product.isOrganic) ...[
                                    const SizedBox(width: 8),
                                    AnimatedBadgePop(
                                      show: true,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFECFDF5),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                              color: AppColors.primary),
                                        ),
                                        child: Text(
                                          '🌿 100% ORGANIC',
                                          style:
                                              AppTextStyles.bodySmall.copyWith(
                                            color: AppColors.primaryDark,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Details Section
                      SlideUpPanel(
                        delay: const Duration(milliseconds: 100),
                        duration: const Duration(milliseconds: 460),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // ⚡ Delivery Time Pill — PULSING! ────────
                              PulseBadge(
                                pulseColor: AppColors.accentYellow,
                                pulseSize: 0.04,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4.5),
                                  decoration: BoxDecoration(
                                    color: AppColors.accentYellowLight,
                                    borderRadius: BorderRadius.circular(8),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.accentYellow
                                            .withOpacity(0.25),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.bolt,
                                          size: 14,
                                          color: AppColors.accentOrange),
                                      const SizedBox(width: 4),
                                      Text(
                                        [
                                          '⚡',
                                          if (product.deliveryTime
                                              .trim()
                                              .isNotEmpty)
                                            'Delivers in ${product.deliveryTime.trim()}',
                                          if (StoreSettingsRepository.instance
                                              .current.storeName
                                              .trim()
                                              .isNotEmpty)
                                            'by ${StoreSettingsRepository.instance.current.storeName.trim()}'
                                          else if (product.categoryName
                                              .trim()
                                              .isNotEmpty)
                                            product.categoryName.trim(),
                                        ].join(' '),
                                        style: AppTextStyles.bodySmall.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFFB78103),
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ), // ← Close PulseBadge widget (the missing " )" that caused all 18 trapped children!)
                              const SizedBox(height: 12),

                              // Product Title
                              Text(
                                product.name,
                                style: AppTextStyles.heading1
                                    .copyWith(fontSize: 22, height: 1.25),
                              ),
                              const SizedBox(height: 4),

                              // Unit
                              Text(
                                product.unit,
                                style: AppTextStyles.subtitle.copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 14),

                              // Price Row and Quantity Control
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.baseline,
                                        textBaseline: TextBaseline.alphabetic,
                                        children: [
                                          Text(
                                            CurrencyFormatter.format(
                                                product.price),
                                            style:
                                                AppTextStyles.heading1.copyWith(
                                              fontSize: 26,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                          if (product.originalPrice >
                                              product.price) ...[
                                            const SizedBox(width: 8),
                                            Text(
                                              CurrencyFormatter.format(
                                                  product.originalPrice),
                                              style: AppTextStyles.priceOld
                                                  .copyWith(fontSize: 15),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: AppColors.primaryLight,
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                'Save ${CurrencyFormatter.format(product.originalPrice - product.price)}',
                                                style: AppTextStyles.bodySmall
                                                    .copyWith(
                                                  color: AppColors.primaryDark,
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      Text(
                                        '(Inclusive of all taxes)',
                                        style: AppTextStyles.bodySmall
                                            .copyWith(fontSize: 10),
                                      ),
                                    ],
                                  ),

                                  // Quantity Button
                                  QuantityButton(
                                    quantity: quantity,
                                    isLarge: true,
                                    onIncrement: () {
                                      context.read<CartBloc>().add(
                                            AddToCartEvent(product,
                                                quantity: 1),
                                          );
                                    },
                                    onDecrement: () {
                                      context.read<CartBloc>().add(
                                            UpdateQuantityEvent(
                                                product.id, quantity - 1),
                                          );
                                    },
                                  ),
                                ],
                              ),

                              const SizedBox(height: 20),
                              const Divider(
                                  height: 1, color: AppColors.divider),
                              const SizedBox(height: 16),

                              // Product Highlights Table
                              Text('Product Information',
                                  style: AppTextStyles.heading3
                                      .copyWith(fontSize: 16)),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF9FAFB),
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Column(
                                  children: [
                                    _buildInfoRow(
                                        'Type',
                                        product.isVeg
                                            ? 'Vegetarian'
                                            : 'Non-Vegetarian'),
                                    ...product.keyFeatures.entries
                                        .map((entry) => Column(
                                              children: [
                                                const Divider(
                                                    height: 14,
                                                    color: AppColors.divider),
                                                _buildInfoRow(
                                                    entry.key, entry.value),
                                              ],
                                            )),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 20),
                              // Description
                              Text('Description',
                                  style: AppTextStyles.heading3
                                      .copyWith(fontSize: 16)),
                              const SizedBox(height: 8),
                              Text(
                                product.description,
                                style: AppTextStyles.bodyMedium.copyWith(
                                  color: AppColors.textSecondary,
                                  height: 1.5,
                                ),
                              ),

                              const SizedBox(height: 24),
                              // Trust Badges
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.primaryLight.withOpacity(0.4),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceAround,
                                  children: [
                                    _buildTrustItem(Icons.verified_rounded,
                                        '100% Quality\nGuaranteed'),
                                    _buildTrustItem(Icons.electric_bike_rounded,
                                        'Superfast\n10-20 Mins'),
                                    _buildTrustItem(Icons.replay_rounded,
                                        'Easy Returns\nat Doorstep'),
                                  ],
                                ),
                              ),

                              if (similarProducts.isNotEmpty) ...[
                                const SizedBox(height: 24),
                                Text('You Might Also Need',
                                    style: AppTextStyles.heading3
                                        .copyWith(fontSize: 16)),
                                const SizedBox(height: 12),
                                SizedBox(
                                  height: 248,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    physics: const BouncingScrollPhysics(),
                                    itemCount: similarProducts.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(width: 12),
                                    itemBuilder: (context, index) {
                                      return SizedBox(
                                        width: 160,
                                        child: ProductCard(
                                            product: similarProducts[index]),
                                      );
                                    },
                                  ),
                                ),
                              ],

                              const SizedBox(
                                  height: 90), // Bottom padding for sticky bar
                            ],
                          ),
                        ),
                      )
                    ],
                  ),
                ),

                // Bottom Sticky Checkout Bar
                bottomNavigationBar: Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 12,
                        offset: const Offset(0, -3),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      // Price Preview
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              quantity > 0
                                  ? CurrencyFormatter.format(
                                      product.price * quantity)
                                  : CurrencyFormatter.format(product.price),
                              style: AppTextStyles.heading2.copyWith(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              quantity > 0
                                  ? '$quantity in Cart'
                                  : 'Per ${product.unit}',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: quantity > 0
                                    ? AppColors.primary
                                    : AppColors.textMuted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // CTA Button
                      ElevatedButton(
                        onPressed: () {
                          if (quantity == 0) {
                            context
                                .read<CartBloc>()
                                .add(AddToCartEvent(product, quantity: 1));
                          } else {
                            final authState = context.read<AuthBloc>().state;
                            if (authState is! AuthenticatedState) {
                              showLoginRequiredSheet(
                                context,
                                title: 'Please sign in to continue',
                                subtitle: 'Sign in to explore fresh products.',
                              );
                              return;
                            }
                            AppNav.push(
                              context,
                              SmoothPageRoute(page: const CartScreen()),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 28, vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              quantity == 0
                                  ? Icons.add_shopping_cart_rounded
                                  : Icons.shopping_bag_rounded,
                              size: 18,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              quantity == 0 ? 'Add to Cart' : 'View Cart',
                              style: AppTextStyles.button
                                  .copyWith(color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ), // Close PageEntranceWrapper child
            ); // Close PageEntranceWrapper return
          }, // Close Cart builder
        ); // Close BlocBuilder<CartBloc>
      }, // Close Product builder
    ); // Close BlocBuilder<ProductBloc>
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTextStyles.bodyMedium.copyWith(
              color: const Color(0xFF64748B),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            value,
            style: AppTextStyles.bodyMedium.copyWith(
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrustItem(IconData icon, String text) {
    return Column(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withOpacity(0.1),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(
            icon,
            color: AppColors.primary,
            size: 24,
            weight: 700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          text,
          textAlign: TextAlign.center,
          style: AppTextStyles.bodySmall.copyWith(
            fontWeight: FontWeight.w700,
            color: const Color(0xFF065F16),
            fontSize: 11,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

// ──────────────────────────────────────────────────────────────────────────
// Safe heart bounce curve — self-clamps t input, NEVER causes t>1 assertion
// regardless of how Flutter's AnimationController evaluates the chain.
// ──────────────────────────────────────────────────────────────────────────
class _SafeHeartBounce extends Curve {
  @override
  double transform(double t) {
    final x = t.clamp(0.0, 1.0);
    const c1 = 1.70158;
    const c3 = c1 + 1;
    return 1 + c3 * (x - 1) * (x - 1) * (x - 1) + c1 * (x - 1) * (x - 1);
  }
}
