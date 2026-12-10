import 'package:equatable/equatable.dart';
import '../../data/models/banner_model.dart';
import '../../data/models/category_model.dart';
import '../../data/models/product_model.dart';

abstract class ProductState extends Equatable {
  const ProductState();
  @override
  List<Object?> get props => [];
}

class ProductInitial extends ProductState {}

class ProductLoading extends ProductState {}

class ProductLoaded extends ProductState {
  final List<BannerModel> banners;
  final List<CategoryModel> categories;
  final List<ProductModel> allProducts;
  final List<ProductModel> filteredProducts;
  final String selectedCategoryId;
  final String selectedSubcategory;
  final String selectedSubcategoryId;
  final String searchQuery;
  final String sortBy; // 'popular', 'price_low', 'price_high', 'rating'
  final Set<String> wishlistedIds;
  final List<ProductModel> wishlistItems;

  /// Categories returned by `GET /api/v1/search?q=<query>` when searching.
  final List<CategoryModel> searchedCategories;

  /// Total results count returned by `GET /api/v1/search?q=<query>`.
  final int searchTotalResults;

  /// Category details + `children` returned by `GET /api/v1/categories/{id}/subcategories`
  /// for [selectedCategoryId].
  final CategoryModel? activeCategoryDetail;

  /// Subcategory details when a specific [selectedSubcategoryId] / [selectedSubcategory] is selected.
  final CategoryModel? activeSubcategoryDetail;

  /// True while filtered results are being fetched from the API.
  final bool isFetching;

  /// Last API error (null when the last request succeeded).
  final String? errorMessage;

  const ProductLoaded({
    this.banners = const [],
    required this.categories,
    required this.allProducts,
    required this.filteredProducts,
    this.selectedCategoryId = 'all',
    this.selectedSubcategory = 'All',
    this.selectedSubcategoryId = '',
    this.searchQuery = '',
    this.sortBy = 'popular',
    this.wishlistedIds = const {},
    this.wishlistItems = const [],
    this.searchedCategories = const [],
    this.searchTotalResults = 0,
    this.activeCategoryDetail,
    this.activeSubcategoryDetail,
    this.isFetching = false,
    this.errorMessage,
  });

  List<ProductModel> get popularProducts =>
      allProducts.where((p) => p.isBestseller).toList();

  List<ProductModel> get bestOffers {
    final withDiscounts = allProducts
        .where((p) => p.discountPercentage > 0)
        .toList()
      ..sort((a, b) => b.discountPercentage.compareTo(a.discountPercentage));
    if (withDiscounts.isNotEmpty) {
      return withDiscounts;
    }
    // Fallback: If no products have marked discounts in the catalog,
    // display popular/featured products so the section always has items.
    return allProducts.take(8).toList();
  }

  List<ProductModel> get wishlistProducts {
    if (wishlistedIds.isEmpty) return const [];
    final byId = <String, ProductModel>{
      for (final p in wishlistItems) p.id: p,
      for (final p in allProducts) p.id: p,
    };
    return wishlistedIds
        .map((id) => byId[id])
        .whereType<ProductModel>()
        .toList();
  }

  ProductLoaded copyWith({
    List<BannerModel>? banners,
    List<CategoryModel>? categories,
    List<ProductModel>? allProducts,
    List<ProductModel>? filteredProducts,
    String? selectedCategoryId,
    String? selectedSubcategory,
    String? selectedSubcategoryId,
    String? searchQuery,
    String? sortBy,
    Set<String>? wishlistedIds,
    List<ProductModel>? wishlistItems,
    List<CategoryModel>? searchedCategories,
    int? searchTotalResults,
    CategoryModel? activeCategoryDetail,
    bool clearActiveCategoryDetail = false,
    CategoryModel? activeSubcategoryDetail,
    bool clearActiveSubcategoryDetail = false,
    bool? isFetching,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ProductLoaded(
      banners: banners ?? this.banners,
      categories: categories ?? this.categories,
      allProducts: allProducts ?? this.allProducts,
      filteredProducts: filteredProducts ?? this.filteredProducts,
      selectedCategoryId: selectedCategoryId ?? this.selectedCategoryId,
      selectedSubcategory: selectedSubcategory ?? this.selectedSubcategory,
      selectedSubcategoryId:
          selectedSubcategoryId ?? this.selectedSubcategoryId,
      searchQuery: searchQuery ?? this.searchQuery,
      sortBy: sortBy ?? this.sortBy,
      wishlistedIds: wishlistedIds ?? this.wishlistedIds,
      wishlistItems: wishlistItems ?? this.wishlistItems,
      searchedCategories: searchedCategories ?? this.searchedCategories,
      searchTotalResults: searchTotalResults ?? this.searchTotalResults,
      activeCategoryDetail: clearActiveCategoryDetail
          ? null
          : (activeCategoryDetail ?? this.activeCategoryDetail),
      activeSubcategoryDetail: clearActiveSubcategoryDetail
          ? null
          : (activeSubcategoryDetail ?? this.activeSubcategoryDetail),
      isFetching: isFetching ?? this.isFetching,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        banners,
        categories,
        allProducts,
        filteredProducts,
        selectedCategoryId,
        selectedSubcategory,
        selectedSubcategoryId,
        searchQuery,
        sortBy,
        wishlistedIds,
        wishlistItems,
        searchedCategories,
        searchTotalResults,
        activeCategoryDetail,
        activeSubcategoryDetail,
        isFetching,
        errorMessage,
      ];
}

class ProductError extends ProductState {
  final String message;
  const ProductError(this.message);
  @override
  List<Object?> get props => [message];
}
