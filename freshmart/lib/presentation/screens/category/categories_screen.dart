import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../blocs/product/product_bloc.dart';
import '../../../blocs/product/product_state.dart';
import '../../../core/utils/app_animations.dart';
import '../../../core/utils/page_transitions.dart';
import '../../../data/models/category_model.dart';
import 'product_list_screen.dart';
import '../../../core/utils/app_navigation.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text(
          'All Categories',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        actions: [
          IconButton(
            onPressed: () {
              AppNav.push(
                context,
                SmoothPageRoute(
                  page: const ProductListScreen(
                    initialCategoryId: 'all',
                    categoryTitle: 'Search Products',
                  ),
                ),
              );
            },
            icon: const Icon(
              Icons.search,
              color: Color(0xFF0F172A),
              size: 24,
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Section heading
                  const Text(
                    'Shop by category',
                    style: TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
            sliver: BlocBuilder<ProductBloc, ProductState>(
              builder: (context, state) {
                final categories = state is ProductLoaded
                    ? state.categories
                    : const <CategoryModel>[];
                return SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 20,
                    crossAxisSpacing: 16,
                    childAspectRatio: 0.82,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final cat = categories[index];
                      return _CategoryGridTile(category: cat);
                    },
                    childCount: categories.length,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryGridTile extends StatelessWidget {
  final CategoryModel category;

  const _CategoryGridTile({required this.category});

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      pressScale: 0.94,
      duration: const Duration(milliseconds: 160),
      onTap: () {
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
          // ── Colored Tile with Image ─────────────────────────
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tileSize = constraints.maxWidth;
                return Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: category.backgroundColor,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Category Image
                      Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: category.imageUrl.isNotEmpty
                              ? Image.network(
                                  category.imageUrl,
                                  fit: BoxFit.cover,
                                  width: tileSize * 0.78,
                                  height: tileSize * 0.78,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: tileSize * 0.78,
                                    height: tileSize * 0.78,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.6),
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: Center(
                                      child: category.icon.isNotEmpty
                                          ? Text(
                                              category.icon,
                                              style: TextStyle(
                                                  fontSize: tileSize * 0.32),
                                            )
                                          : Icon(
                                              Icons.category_outlined,
                                              size: tileSize * 0.32,
                                              color: const Color(0xFF64748B),
                                            ),
                                    ),
                                  ),
                                )
                              : Container(
                                  width: tileSize * 0.78,
                                  height: tileSize * 0.78,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.6),
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Center(
                                    child: category.icon.isNotEmpty
                                        ? Text(
                                            category.icon,
                                            style: TextStyle(
                                                fontSize: tileSize * 0.32),
                                          )
                                        : Icon(
                                            Icons.category_outlined,
                                            size: tileSize * 0.32,
                                            color: const Color(0xFF64748B),
                                          ),
                                  ),
                                ),
                        ),
                      ),

                      // Discount Badge (Swiggy-style)
                      if (category.discountBadge != null)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFF6B35), Color(0xFFF56565)],
                              ),
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: [
                                BoxShadow(
                                  color:
                                      const Color(0xFFFF6B35).withOpacity(0.3),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Text(
                              category.discountBadge!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.1,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 9),
          // ── Category Label ──────────────────────────────────
          Text(
            category.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF1E293B),
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.25,
              letterSpacing: -0.05,
            ),
          ),
        ],
      ),
    );
  }
}
