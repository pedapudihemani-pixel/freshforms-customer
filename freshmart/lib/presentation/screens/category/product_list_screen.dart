import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../blocs/auth/auth_bloc.dart';
import '../../../blocs/auth/auth_state.dart';
import '../../../blocs/cart/cart_bloc.dart';
import '../../../blocs/cart/cart_state.dart';
import '../../../blocs/product/product_bloc.dart';
import '../../../blocs/product/product_event.dart';
import '../../../blocs/product/product_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/page_transitions.dart';
import '../../../data/models/category_model.dart';
import '../../widgets/auth/login_prompt_sheet.dart';
import '../../widgets/floating_cart_bar.dart';
import '../../widgets/product_card.dart';
import '../../widgets/search_bar_widget.dart';
import '../cart/cart_screen.dart';
import '../../../core/utils/app_navigation.dart';

class ProductListScreen extends StatefulWidget implements RepeatableScreen {
  final String initialCategoryId;
  final String initialSubcategory;
  final String initialSubcategoryId;
  final String categoryTitle;

  const ProductListScreen({
    super.key,
    this.initialCategoryId = 'all',
    this.initialSubcategory = 'All',
    this.initialSubcategoryId = '',
    this.categoryTitle = 'Products',
  });

  @override
  State<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends State<ProductListScreen> {
  late final TextEditingController _searchController;
  late String _currentCategory;
  late String _currentSubcategory;
  late String _currentSubcategoryId;
  String _currentSort = 'popular';

  @override
  void initState() {
    super.initState();
    _currentCategory = widget.initialCategoryId;
    _currentSubcategory = widget.initialSubcategory;
    _currentSubcategoryId = widget.initialSubcategoryId;
    _searchController = TextEditingController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ProductBloc>().add(
            FilterProductsEvent(
              categoryId: _currentCategory,
              subcategory: _currentSubcategory,
              subCategoryId: _currentSubcategoryId,
              query: '',
              sortBy: _currentSort,
            ),
          );
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _applyFilter({
    String? categoryId,
    String? subcategory,
    String? subCategoryId,
    String? query,
    String? sortBy,
  }) {
    if (categoryId != null) _currentCategory = categoryId;
    if (subcategory != null) {
      _currentSubcategory = subcategory;
      if (subcategory == 'All' && subCategoryId == null) {
        _currentSubcategoryId = '';
      }
    }
    if (subCategoryId != null) _currentSubcategoryId = subCategoryId;
    if (sortBy != null) _currentSort = sortBy;

    setState(() {});

    context.read<ProductBloc>().add(
          FilterProductsEvent(
            categoryId: _currentCategory,
            subcategory: _currentSubcategory,
            subCategoryId: _currentSubcategoryId,
            query: query ?? _searchController.text,
            sortBy: _currentSort,
          ),
        );
  }

  bool get _hasActiveFilters =>
      _currentCategory != 'all' ||
      _currentSubcategory != 'All' ||
      _currentSubcategoryId.isNotEmpty ||
      _currentSort != 'popular' ||
      _searchController.text.isNotEmpty;

  void _clearAllFilters() {
    _searchController.clear();
    _applyFilter(
      categoryId: 'all',
      subcategory: 'All',
      subCategoryId: '',
      query: '',
      sortBy: 'popular',
    );
  }

  /// Resolves the list of subcategories to display in the dropdown for the
  /// currently selected category (from `GET /api/v1/categories/{id}/subcategories`).
  List<CategoryModel> _resolveSubcategories(ProductLoaded state) {
    if (_currentCategory == 'all') {
      final allSubs = <CategoryModel>[];
      final seenIds = <String>{};
      for (final cat in state.categories) {
        for (final child in cat.children) {
          final key = child.id.isNotEmpty ? child.id : child.name;
          if (seenIds.add(key)) {
            allSubs.add(child);
          }
        }
      }
      return allSubs;
    }

    if (state.activeCategoryDetail != null &&
        state.activeCategoryDetail!.id == _currentCategory &&
        state.activeCategoryDetail!.children.isNotEmpty) {
      return state.activeCategoryDetail!.children;
    }

    final match = state.categories.where((c) => c.id == _currentCategory);
    if (match.isNotEmpty) {
      if (match.first.children.isNotEmpty) {
        return match.first.children;
      }
      if (match.first.subcategories.isNotEmpty) {
        return match.first.subcategories
            .map(
              (name) => CategoryModel(
                id: '',
                name: name,
                icon: '',
                imageUrl: '',
                backgroundColor: AppColors.primaryLight,
              ),
            )
            .toList();
      }
    }
    return const <CategoryModel>[];
  }

  String get _activeSortLabel {
    switch (_currentSort) {
      case 'price_low':
        return 'Sort: Low to High';
      case 'price_high':
        return 'Sort: High to Low';
      case 'rating':
        return 'Sort: Top Rated';
      default:
        return 'Sort';
    }
  }

  void _showSortFilterModal() {
    String tempSort = _currentSort;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final bottomInset = MediaQuery.of(context).padding.bottom;
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(6)),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x1F0F172A),
                    blurRadius: 24,
                    offset: Offset(0, -6),
                  ),
                ],
              ),
              padding: EdgeInsets.fromLTRB(20, 12, 20, bottomInset + 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Drag handle
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Header Row
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Icon(
                          Icons.swap_vert_rounded,
                          color: AppColors.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sort Products',
                              style: AppTextStyles.heading2.copyWith(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Choose how products are ordered',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: const Color(0xFF64748B),
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      InkWell(
                        onTap: () => Navigator.pop(sheetContext),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF1F5F9),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
                  const SizedBox(height: 14),

                  // Sort Option Cards
                  _buildSortOptionCard(
                    setModalState: setModalState,
                    selectedValue: tempSort,
                    value: 'popular',
                    title: 'Popularity & Bestsellers',
                    subtitle: 'Most ordered & trending essentials first',
                    icon: Icons.local_fire_department_rounded,
                    onSelect: (val) => setModalState(() => tempSort = val),
                  ),
                  const SizedBox(height: 10),
                  _buildSortOptionCard(
                    setModalState: setModalState,
                    selectedValue: tempSort,
                    value: 'price_low',
                    title: 'Price: Low to High',
                    subtitle: 'Best budget-friendly deals first',
                    icon: Icons.trending_down_rounded,
                    onSelect: (val) => setModalState(() => tempSort = val),
                  ),
                  const SizedBox(height: 10),
                  _buildSortOptionCard(
                    setModalState: setModalState,
                    selectedValue: tempSort,
                    value: 'price_high',
                    title: 'Price: High to Low',
                    subtitle: 'Premium & value packs first',
                    icon: Icons.trending_up_rounded,
                    onSelect: (val) => setModalState(() => tempSort = val),
                  ),
                  const SizedBox(height: 10),
                  _buildSortOptionCard(
                    setModalState: setModalState,
                    selectedValue: tempSort,
                    value: 'rating',
                    title: 'Customer Rating',
                    subtitle: 'Highest rated products by shoppers',
                    icon: Icons.star_rounded,
                    onSelect: (val) => setModalState(() => tempSort = val),
                  ),

                  const SizedBox(height: 20),

                  // Bottom Action Buttons
                  Row(
                    children: [
                      if (tempSort != 'popular' || _currentSort != 'popular') ...[
                        Expanded(
                          flex: 2,
                          child: OutlinedButton(
                            onPressed: () {
                              Navigator.pop(sheetContext);
                              _applyFilter(sortBy: 'popular');
                            },
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(double.infinity, 50),
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            child: Text(
                              'Reset',
                              style: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF475569),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        flex: 3,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            _applyFilter(sortBy: tempSort);
                          },
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(double.infinity, 50),
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          child: const Text(
                            'Apply Sort',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSortOptionCard({
    required StateSetter setModalState,
    required String selectedValue,
    required String value,
    required String title,
    required String subtitle,
    required IconData icon,
    required ValueChanged<String> onSelect,
  }) {
    final isSelected = selectedValue == value;
    return GestureDetector(
      onTap: () => onSelect(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primaryLight.withOpacity(0.55)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected ? AppColors.primary : const Color(0xFFE2E8F0),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.circular(6),
                border: isSelected
                    ? null
                    : Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Icon(
                icon,
                size: 20,
                color: isSelected ? Colors.white : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w600,
                      color: isSelected
                          ? const Color(0xFF0F172A)
                          : const Color(0xFF1E293B),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: const Color(0xFF64748B),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? AppColors.primary : Colors.white,
                border: Border.all(
                  color:
                      isSelected ? AppColors.primary : const Color(0xFFCBD5E1),
                  width: 1.8,
                ),
              ),
              child: isSelected
                  ? const Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: Colors.white,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: BlocBuilder<ProductBloc, ProductState>(
          builder: (context, state) {
            var title = widget.categoryTitle;
            if (state is ProductLoaded) {
              if (_currentCategory == 'all') {
                title = 'All Products';
              } else if (_currentSubcategory != 'All' &&
                  _currentSubcategory.isNotEmpty) {
                title = _currentSubcategory;
              } else {
                final detail = state.activeCategoryDetail;
                if (detail != null &&
                    detail.id == _currentCategory &&
                    detail.name.isNotEmpty) {
                  title = detail.name;
                } else {
                  final match = state.categories
                      .where((c) => c.id == _currentCategory);
                  if (match.isNotEmpty && match.first.name.isNotEmpty) {
                    title = match.first.name;
                  }
                }
              }
            }
            return Text(
              title,
              style: AppTextStyles.heading3.copyWith(fontSize: 17),
            );
          },
        ),
        actions: [
          BlocBuilder<CartBloc, CartState>(
            builder: (context, cartState) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.shopping_bag_outlined),
                    onPressed: () {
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
                    },
                  ),
                  if (cartState.totalItemCount > 0)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: AppColors.error,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${cartState.totalItemCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              // ── Top Search, Categories & Subcategory Dropdown Header ───────
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Search Bar
                    SearchBarWidget(
                      controller: _searchController,
                      hintText: 'Search products...',
                      onChanged: (query) {
                        setState(() {});
                        context
                            .read<ProductBloc>()
                            .add(SearchProductsEvent(query));
                      },
                      onClear: () {
                        _searchController.clear();
                        setState(() {});
                        context
                            .read<ProductBloc>()
                            .add(const SearchProductsEvent(''));
                      },
                    ),

                    const SizedBox(height: 10),

                    // 2. All Categories Horizontal Bar (GET /api/v1/categories)
                    SizedBox(
                      height: 36,
                      child: BlocBuilder<ProductBloc, ProductState>(
                        buildWhen: (prev, next) =>
                            prev.runtimeType != next.runtimeType ||
                            (prev is ProductLoaded &&
                                next is ProductLoaded &&
                                (prev.categories != next.categories ||
                                    prev.selectedCategoryId !=
                                        next.selectedCategoryId)),
                        builder: (context, state) {
                          final categories = state is ProductLoaded
                              ? state.categories
                              : const <CategoryModel>[];
                          return ListView(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            children: [
                              _buildCategoryChip('all', 'All'),
                              ...categories.map(
                                (c) => _buildCategoryChip(c.id, c.name),
                              ),
                            ],
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 10),

                    // 3. Subcategories Dropdown + Sort / Filters Row
                    BlocBuilder<ProductBloc, ProductState>(
                      builder: (context, state) {
                        final subcategories = state is ProductLoaded
                            ? _resolveSubcategories(state)
                            : const <CategoryModel>[];

                        return SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            children: [
                              // Subcategories Dropdown (GET /api/v1/categories/{id}/subcategories)
                              _buildSubcategoryDropdown(subcategories),
                              const SizedBox(width: 8),

                              // Sort Dropdown Pill
                              InkWell(
                                onTap: _showSortFilterModal,
                                borderRadius: BorderRadius.circular(6),
                                child: Container(
                                  height: 36,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _currentSort == 'popular'
                                        ? Colors.white
                                        : AppColors.primaryLight,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: _currentSort == 'popular'
                                          ? const Color(0xFFD1D5DB)
                                          : AppColors.primary,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.swap_vert_rounded,
                                        size: 16,
                                        color: _currentSort == 'popular'
                                            ? const Color(0xFF4B5563)
                                            : AppColors.primary,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        _activeSortLabel,
                                        style: AppTextStyles.bodySmall.copyWith(
                                          fontWeight: _currentSort == 'popular'
                                              ? FontWeight.w600
                                              : FontWeight.w700,
                                          color: _currentSort == 'popular'
                                              ? AppColors.textPrimary
                                              : AppColors.primary,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Icon(
                                        Icons.keyboard_arrow_down_rounded,
                                        size: 18,
                                        color: _currentSort == 'popular'
                                            ? const Color(0xFF6B7280)
                                            : AppColors.primary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              // Clear filters button
                              if (_hasActiveFilters) ...[
                                const SizedBox(width: 12),
                                GestureDetector(
                                  onTap: _clearAllFilters,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 6,
                                    ),
                                    child: Text(
                                      'Clear filters',
                                      style: AppTextStyles.bodySmall.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textPrimary,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),

              // ── Products Grid (GET /api/v1/products) ─────────────────────
              Expanded(
                child: BlocBuilder<ProductBloc, ProductState>(
                  builder: (context, state) {
                    if (state is ProductLoading) {
                      return const Center(
                        child: CircularProgressIndicator(
                          color: AppColors.primary,
                          strokeWidth: 2.5,
                        ),
                      );
                    }

                    if (state is ProductLoaded) {
                      final products = state.filteredProducts;

                      if (products.isEmpty) {
                        if (state.isFetching) {
                          return const Center(
                            child: CircularProgressIndicator(
                              color: AppColors.primary,
                              strokeWidth: 2.5,
                            ),
                          );
                        }

                        final query = _searchController.text.trim();
                        final isSearch = query.isNotEmpty;
                        final isCategoryFilter = _currentCategory != 'all';

                        final String emptyTitle;
                        final String emptySubtitle;
                        final String buttonLabel;
                        final IconData emptyIcon;

                        if (isSearch) {
                          emptyIcon = Icons.search_off_rounded;
                          emptyTitle = 'No products found for "$query"';
                          emptySubtitle =
                              'Check your spelling or try searching for items like fruits, vegetables, dairy, or farm fresh snacks.';
                          buttonLabel = 'Clear Search';
                        } else if (isCategoryFilter) {
                          emptyIcon = Icons.inventory_2_outlined;
                          emptyTitle = 'No Products in this Category';
                          emptySubtitle =
                              'We are currently restocking this category with fresh farm items. Check back shortly or explore other categories!';
                          buttonLabel = 'Explore All Products';
                        } else {
                          emptyIcon = Icons.filter_alt_off_rounded;
                          emptyTitle = 'No Matching Products';
                          emptySubtitle =
                              'Try resetting your subcategory or sort filter to discover fresh products.';
                          buttonLabel = 'Reset Filters';
                        }

                        return Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 32, vertical: 24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 80,
                                  height: 80,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryLight,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: AppColors.primary.withOpacity(0.2),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Icon(
                                    emptyIcon,
                                    size: 40,
                                    color: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  emptyTitle,
                                  textAlign: TextAlign.center,
                                  style: AppTextStyles.heading2.copyWith(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  emptySubtitle,
                                  textAlign: TextAlign.center,
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.textSecondary,
                                    height: 1.45,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                SizedBox(
                                  height: 44,
                                  child: ElevatedButton(
                                    onPressed: _clearAllFilters,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 24),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                    child: Text(
                                      buttonLabel,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return CustomScrollView(
                        physics: const BouncingScrollPhysics(),
                        slivers: [
                          SliverPadding(
                            padding:
                                const EdgeInsets.fromLTRB(16, 14, 16, 100),
                            sliver: SliverGrid(
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                childAspectRatio: 0.68,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                              ),
                              delegate: SliverChildBuilderDelegate(
                                (context, index) =>
                                    ProductCard(product: products[index]),
                                childCount: products.length,
                              ),
                            ),
                          ),
                        ],
                      );
                    }

                    return const Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                        strokeWidth: 2.5,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),

          // Floating Cart Bar
          const Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: FloatingCartBar(),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChip(String catId, String label) {
    final isSelected = _currentCategory == catId;
    return GestureDetector(
      onTap: () {
        _applyFilter(
          categoryId: catId,
          subcategory: 'All',
          subCategoryId: '',
        );
      },
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected ? AppColors.primary : const Color(0xFFD1D5DB),
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: AppTextStyles.bodySmall.copyWith(
              color: isSelected ? Colors.white : AppColors.textPrimary,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              fontSize: 12.5,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSubcategoryDropdown(List<CategoryModel> subcategories) {
    final isAllSelected =
        _currentSubcategory == 'All' && _currentSubcategoryId.isEmpty;
    final selectedLabel =
        isAllSelected ? 'All subcategories' : _currentSubcategory;

    return PopupMenuButton<String>(
      offset: const Offset(0, 40),
      color: Colors.white,
      surfaceTintColor: Colors.white,
      elevation: 8,
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 280),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: Color(0xFFE5E7EB)),
      ),
      onSelected: (value) {
        if (value == '__ALL__') {
          _applyFilter(subcategory: 'All', subCategoryId: '');
          return;
        }
        for (final sub in subcategories) {
          final key = sub.id.isNotEmpty ? sub.id : sub.name;
          if (key == value) {
            final parentCatId =
                (_currentCategory == 'all' &&
                        sub.parentId != null &&
                        sub.parentId!.isNotEmpty)
                    ? sub.parentId!
                    : _currentCategory;
            _applyFilter(
              categoryId: parentCatId,
              subcategory: sub.name,
              subCategoryId: sub.id,
            );
            return;
          }
        }
      },
      itemBuilder: (context) {
        return <PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: '__ALL__',
            height: 42,
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: isAllSelected
                      ? const Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: AppColors.textPrimary,
                        )
                      : null,
                ),
                const Expanded(
                  child: Text(
                    'All subcategories',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                ),
              ],
            ),
          ),
          ...subcategories.map((sub) {
            final key = sub.id.isNotEmpty ? sub.id : sub.name;
            final isSubSelected = (_currentSubcategoryId.isNotEmpty &&
                    sub.id == _currentSubcategoryId) ||
                (_currentSubcategory == sub.name);
            return PopupMenuItem<String>(
              value: key,
              height: 42,
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: isSubSelected
                        ? const Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: AppColors.textPrimary,
                          )
                        : null,
                  ),
                  Expanded(
                    child: Text(
                      sub.name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            isSubSelected ? FontWeight.w700 : FontWeight.w500,
                        color: const Color(0xFF1F2937),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ];
      },
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: isAllSelected ? Colors.white : AppColors.primaryLight,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isAllSelected ? const Color(0xFFD1D5DB) : AppColors.primary,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                selectedLabel,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodySmall.copyWith(
                  fontWeight:
                      isAllSelected ? FontWeight.w500 : FontWeight.w700,
                  color:
                      isAllSelected ? AppColors.textPrimary : AppColors.primary,
                  fontSize: 12.5,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color:
                  isAllSelected ? const Color(0xFF6B7280) : AppColors.primary,
            ),
          ],
        ),
      ),
    );
  }
}
