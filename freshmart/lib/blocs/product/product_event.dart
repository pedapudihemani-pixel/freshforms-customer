import 'package:equatable/equatable.dart';

abstract class ProductEvent extends Equatable {
  const ProductEvent();
  @override
  List<Object?> get props => [];
}

class LoadProductsEvent extends ProductEvent {}

class SelectCategoryEvent extends ProductEvent {
  final String categoryId;
  final String subcategory;
  final String subCategoryId;
  const SelectCategoryEvent(
    this.categoryId, {
    this.subcategory = 'All',
    this.subCategoryId = '',
  });
  @override
  List<Object?> get props => [categoryId, subcategory, subCategoryId];
}

class SearchProductsEvent extends ProductEvent {
  final String query;
  const SearchProductsEvent(this.query);
  @override
  List<Object?> get props => [query];
}

class FilterProductsEvent extends ProductEvent {
  final String? categoryId;
  final String? subcategory;
  final String? subCategoryId;
  final String? query;
  final String? sortBy; // 'popular', 'price_low', 'price_high', 'rating'

  const FilterProductsEvent({
    this.categoryId,
    this.subcategory,
    this.subCategoryId,
    this.query,
    this.sortBy,
  });

  @override
  List<Object?> get props => [
        categoryId,
        subcategory,
        subCategoryId,
        query,
        sortBy,
      ];
}

class ToggleWishlistEvent extends ProductEvent {
  final String productId;
  const ToggleWishlistEvent(this.productId);
  @override
  List<Object?> get props => [productId];
}

/// Loads the authenticated customer's wishlist via GET /wishlist.
class LoadWishlistEvent extends ProductEvent {}

/// Clears cached wishlist state on logout.
class ClearWishlistEvent extends ProductEvent {}

/// Fetches a single product via GET /products/{id} to refresh its details.
class LoadProductDetailEvent extends ProductEvent {
  final String productId;
  const LoadProductDetailEvent(this.productId);
  @override
  List<Object?> get props => [productId];
}
