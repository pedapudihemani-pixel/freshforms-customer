import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../blocs/cart/cart_bloc.dart';
import '../../blocs/cart/cart_event.dart';
import '../../blocs/cart/cart_state.dart';
import '../../blocs/product/product_bloc.dart';
import '../../blocs/product/product_event.dart';
import '../../blocs/product/product_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/app_animations.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/page_transitions.dart';
import '../../data/models/product_model.dart';
import '../screens/product/product_details_screen.dart';
import 'quantity_button.dart';
import '../../core/utils/app_navigation.dart';

class ProductCard extends StatelessWidget {
  final ProductModel product;
  final bool isHorizontal;
  final String? heroTag;

  const ProductCard({
    super.key,
    required this.product,
    this.isHorizontal = false,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveHeroTag = heroTag ?? 'product_img_${product.id}';

    return BlocBuilder<CartBloc, CartState>(
      builder: (context, cartState) {
        final quantity = cartState.getQuantity(product.id);

        return PressableScale(
          pressScale: 0.975,
          duration: const Duration(milliseconds: 140),
          onTap: () {
            AppNav.push(
              context,
              SmoothFadeRoute(
                page: ProductDetailsScreen(
                  productId: product.id,
                  heroTag: effectiveHeroTag,
                ),
              ),
            );
          },
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0E1F4B).withOpacity(0.06),
                  blurRadius: 16,
                  offset: const Offset(0, 5),
                  spreadRadius: -3,
                ),
              ],
              border: Border.all(
                color: const Color(0xFFEEF2F7),
                width: 1.0,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Image & Badges Header ────────────────────────────────
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Gradient image container (Blinkit-style soft gray bg)
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(6),
                      ),
                      child: Container(
                        height: 108,
                        width: double.infinity,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFF8FAFC), Color(0xFFF1F5F9)],
                          ),
                        ),
                        child: Hero(
                          tag: effectiveHeroTag,
                          child: product.imageUrl.trim().isNotEmpty
                              ? Image.network(
                                  product.imageUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Center(
                                    child: Icon(
                                      Icons.eco_rounded,
                                      size: 52,
                                      color:
                                          AppColors.primary.withOpacity(0.35),
                                    ),
                                  ),
                                  loadingBuilder: (_, child, progress) {
                                    if (progress == null) return child;
                                    return Container(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment(-1, 0),
                                          end: Alignment(1, 0),
                                          colors: [
                                            AppColors.shimmerBase,
                                            AppColors.shimmerHighlight,
                                            AppColors.shimmerBase,
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                )
                              : Center(
                                  child: Icon(
                                    Icons.eco_rounded,
                                    size: 52,
                                    color: AppColors.primary.withOpacity(0.35),
                                  ),
                                ),
                        ),
                      ),
                    ),

                    // ── Discount Badge (Gradient Swiggy-style) ──────────
                    if (product.discountPercentage > 0)
                      Positioned(
                        top: 9,
                        left: 9,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 3.5),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFF6B35), Color(0xFFF56565)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    const Color(0xFFFF6B35).withOpacity(0.35),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Text(
                            '${product.discountPercentage}% OFF',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),

                    // ── Bestseller Pill (soft green) ───────────────────
                    if (product.isBestseller)
                      Positioned(
                        top: 9,
                        right: 42,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            '⭐ BEST',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ),

                    // ── Wishlist Heart ───────────────────────────────
                    Positioned(
                      top: 7,
                      right: 7,
                      child: BlocBuilder<ProductBloc, ProductState>(
                        buildWhen: (prev, next) {
                          if (prev is ProductLoaded && next is ProductLoaded) {
                            return prev.wishlistedIds.contains(product.id) !=
                                next.wishlistedIds.contains(product.id);
                          }
                          return true;
                        },
                        builder: (context, productState) {
                          final isW = productState is ProductLoaded
                              ? productState.wishlistedIds.contains(product.id)
                              : product.isWishlisted;
                          return Material(
                            color: Colors.transparent,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.92),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.08),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () => context.read<ProductBloc>().add(
                                      ToggleWishlistEvent(product.id),
                                    ),
                                child: Padding(
                                  padding: const EdgeInsets.all(6.5),
                                  child: Icon(
                                    isW
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    key: ValueKey(isW),
                                    size: 18,
                                    color: isW
                                        ? AppColors.error
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                    // ⚡ Delivery Time Pill
                    if (product.deliveryTime.trim().isNotEmpty)
                      Positioned(
                        bottom: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.08),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.bolt,
                                size: 11,
                                color: Colors.amber.shade700,
                              ),
                              const SizedBox(width: 2.5),
                              Text(
                                product.deliveryTime,
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF1A1D20),
                                  letterSpacing: 0.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),

                // ── Product Details Body ──────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 1. Rating / Category & Organic row (fixed height 18px)
                      SizedBox(
                        height: 18,
                        child: Row(
                          children: [
                            if (product.rating > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4.5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.star_rate_rounded,
                                        size: 10, color: Color(0xFF0C831F)),
                                    const SizedBox(width: 1.5),
                                    Text(
                                      product.reviewCount > 0
                                          ? '${product.rating.toStringAsFixed(1)} • ${product.reviewCount}'
                                          : product.rating.toStringAsFixed(1),
                                      style: const TextStyle(
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF475569),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else if ((product.subcategory.isNotEmpty
                                    ? product.subcategory
                                    : product.categoryName)
                                .isNotEmpty)
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 5, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    product.subcategory.isNotEmpty
                                        ? product.subcategory
                                        : product.categoryName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                                ),
                              ),
                            if (product.isOrganic) ...[
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 3.5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  '🌱',
                                  style: TextStyle(
                                    fontSize: 9,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 3),

                      // 2. Unit size (fixed height 14px)
                      SizedBox(
                        height: 14,
                        child: Row(
                          children: [
                            if (product.isBulkOnly || product.isBulkPricing) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 1),
                                margin: const EdgeInsets.only(right: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE8F5E9),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                      color: const Color(0xFF2E7D32), width: 0.6),
                                ),
                                child: const Text(
                                  'BULK',
                                  style: TextStyle(
                                    color: Color(0xFF2E7D32),
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                            ],
                            Expanded(
                              child: Text(
                                product.unit,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.1,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),

                      // 3. Product Name (fixed height 32px for 1 or 2 lines)
                      SizedBox(
                        height: 32,
                        child: Text(
                          product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF0F172A),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),

                      // 4. Price & ADD button (fixed height 32px, identically placed)
                      SizedBox(
                        height: 32,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (product.originalPrice > product.price)
                                    Text(
                                      CurrencyFormatter.format(
                                          product.originalPrice),
                                      style: const TextStyle(
                                        color: Color(0xFF94A3B8),
                                        fontSize: 9.5,
                                        height: 1.0,
                                        fontWeight: FontWeight.w600,
                                        decoration: TextDecoration.lineThrough,
                                        decorationThickness: 1.2,
                                      ),
                                    ),
                                  Text(
                                    CurrencyFormatter.format(product.price),
                                    style: const TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 13.5,
                                      height: 1.1,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            QuantityButton(
                              quantity: quantity,
                              height: 28,
                              width: 76,
                              accentColor: AppColors.primary,
                              onIncrement: () => context.read<CartBloc>().add(
                                    AddToCartEvent(product, quantity: 1),
                                  ),
                              onDecrement: () => context.read<CartBloc>().add(
                                    UpdateQuantityEvent(
                                        product.id, quantity - 1),
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
