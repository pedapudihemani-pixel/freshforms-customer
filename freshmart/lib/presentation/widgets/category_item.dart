import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/app_animations.dart';
import '../../core/utils/page_transitions.dart';
import '../../data/models/category_model.dart';
import '../screens/category/product_list_screen.dart';
import '../../core/utils/app_navigation.dart';

class CategoryItem extends StatelessWidget {
  final CategoryModel category;
  final bool isSelected;
  final VoidCallback? onTap;

  const CategoryItem({
    super.key,
    required this.category,
    this.isSelected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      pressScale: 0.92,
      duration: const Duration(milliseconds: 160),
      onTap: onTap ??
          () {
            AppNav.push(
              context,
              SmoothPageRoute(
                page: ProductListScreen(
                  initialCategoryId: category.id,
                  categoryTitle: category.name,
                ),
              ),
            );
          },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Category Tile (glossy + lift when selected) ──────────────
          AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            width: 74,
            height: 74,
            decoration: BoxDecoration(
              gradient: isSelected
                  ? const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFE8F7ED), Color(0xFFD1F0DC)],
                    )
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        const Color(0xFFFFFFFF),
                        const Color(0xFFF8FAFC).withOpacity(0.9),
                      ],
                    ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isSelected
                    ? AppColors.primary
                    : const Color(0xFFEEF2F7),
                width: isSelected ? 2.2 : 1.2,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withOpacity(0.22),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                        spreadRadius: -2,
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: const Color(0xFF0E1F4B).withOpacity(0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                        spreadRadius: -2,
                      ),
                    ],
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Category background image
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 220),
                      opacity: isSelected ? 0.95 : 0.88,
                      child: category.imageUrl.isNotEmpty
                          ? Image.network(
                              category.imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                color: const Color(0xFFF1F5F9),
                                child: Center(
                                  child: category.icon.isNotEmpty
                                      ? Text(
                                          category.icon,
                                          style: const TextStyle(fontSize: 30),
                                        )
                                      : Icon(
                                          Icons.category_outlined,
                                          size: 28,
                                          color: AppColors.primary
                                              .withOpacity(0.45),
                                        ),
                                ),
                              ),
                            )
                          : Container(
                              color: const Color(0xFFF1F5F9),
                              child: Center(
                                child: category.icon.isNotEmpty
                                    ? Text(
                                        category.icon,
                                        style: const TextStyle(fontSize: 30),
                                      )
                                    : Icon(
                                        Icons.category_outlined,
                                        size: 28,
                                        color:
                                            AppColors.primary.withOpacity(0.45),
                                      ),
                              ),
                            ),
                    ),
                  ),
                ),

                // Soft inner highlight gradient for glassy feel
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: IgnorePointer(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Colors.white.withOpacity(0.18),
                              Colors.transparent,
                              Colors.transparent,
                              Colors.white.withOpacity(0.06),
                            ],
                            stops: const [0.0, 0.35, 0.7, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Emoji icon badge (shown only when provided by the API)
                if (category.icon.isNotEmpty)
                  Positioned(
                    left: 4,
                    bottom: 4,
                    child: AnimatedScale(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.elasticOut,
                      scale: isSelected ? 1.15 : 1.0,
                      child: Container(
                        padding: const EdgeInsets.all(3.5),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.96),
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.06),
                              blurRadius: 5,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          category.icon,
                          style: const TextStyle(fontSize: 15),
                        ),
                      ),
                    ),
                  ),

                // Item count micro-badge (top-right, shown when selected)
                AnimatedBadgePop(
                  show: isSelected,
                  child: Positioned(
                    top: 5,
                    right: 5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4.5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${category.itemCount}+',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 7),

          // Category name
          SizedBox(
            width: 78,
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? AppColors.primary : const Color(0xFF1E293B),
                fontSize: isSelected ? 11.8 : 11.3,
                letterSpacing: -0.05,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              child: Text(category.name),
            ),
          ),
        ],
      ),
    );
  }
}
