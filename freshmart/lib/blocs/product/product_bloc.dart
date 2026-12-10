import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/token_storage.dart';
import '../../data/models/banner_model.dart';
import '../../data/models/category_model.dart';
import '../../data/models/product_model.dart';
import '../../data/repositories/catalog_repository.dart';
import 'product_event.dart';
import 'product_state.dart';

/// Current filter selection, kept outside the state so filters chosen
/// while the catalog is still loading are applied once it arrives.
class _Criteria {
  String categoryId = 'all';
  String subcategory = 'All';
  String subCategoryId = '';
  String query = '';
  String sortBy = 'popular';
}

class ProductBloc extends Bloc<ProductEvent, ProductState> {
  ProductBloc({CatalogRepository? repository})
      : _repository = repository ?? CatalogRepository(),
        super(ProductInitial()) {
    on<LoadProductsEvent>(_onLoadProducts);
    on<SelectCategoryEvent>(_onSelectCategory);
    on<SearchProductsEvent>(_onSearchProducts);
    on<FilterProductsEvent>(_onFilterProducts);
    on<ToggleWishlistEvent>(_onToggleWishlist);
    on<LoadWishlistEvent>(_onLoadWishlist);
    on<ClearWishlistEvent>(_onClearWishlist);
    on<LoadProductDetailEvent>(_onLoadProductDetail);
  }

  final CatalogRepository _repository;
  final _Criteria _c = _Criteria();
  Set<String> _wishlist = {};
  List<ProductModel> _wishlistItems = [];

  bool _isLoading = false;
  int _requestId = 0;

  static const _searchDebounce = Duration(milliseconds: 350);

  String _errorMessage(Object e) => e is ApiException
      ? e.message
      : 'Unable to load products. Please try again.';

  Future<bool> _hasAuthSession() async {
    final tokens = await TokenStorage.instance.readTokens();
    return tokens != null && tokens.isValid;
  }

  Future<void> _syncRemoteWishlist() async {
    if (!await _hasAuthSession()) return;
    try {
      final items = await _repository.getWishlist();
      _wishlistItems = items;
      _wishlist = items.map((p) => p.id).toSet();
    } catch (_) {
      // Keep local wishlist state when offline or unauthorized.
    }
  }

  // ── Load catalog: GET /categories + GET /products ─────────────────────────

  Future<void> _onLoadProducts(
      LoadProductsEvent event, Emitter<ProductState> emit) async {
    if (_isLoading) return;
    _isLoading = true;

    final previous = state is ProductLoaded ? state as ProductLoaded : null;
    if (previous == null) {
      emit(ProductLoading());
    } else {
      emit(previous.copyWith(isFetching: true, clearError: true));
    }

    final bannersFuture = _repository
        .getBanners()
        .catchError((_) => <BannerModel>[]);
    final wishlistFuture = _syncRemoteWishlist();

    try {
      final results = await Future.wait([
        _repository.getCategories(),
        _repository.getAllProducts(),
        bannersFuture,
        wishlistFuture,
      ]);
      final apiCategories = results[0] as List<CategoryModel>;
      final rawProducts = results[1] as List<ProductModel>;
      final rawBanners = results[2] as List<BannerModel>;
      final products = _repository.normalizeProducts(rawProducts);
      final categories = _withCounts(apiCategories, products);
      final banners = _repository.resolveBannerTargets(rawBanners, categories);

      final loaded = ProductLoaded(
        banners: banners,
        categories: categories,
        allProducts: products,
        filteredProducts: _applyLocalFilters(products),
        selectedCategoryId: _c.categoryId,
        selectedSubcategory: _c.subcategory,
        selectedSubcategoryId: _c.subCategoryId,
        searchQuery: _c.query,
        sortBy: _c.sortBy,
        wishlistedIds: Set<String>.from(_wishlist),
        wishlistItems: List<ProductModel>.from(_wishlistItems),
      );
      emit(loaded);
      _isLoading = false;

      // Filters were selected while loading → fetch them from the API.
      if (_needsServerQuery) await _fetchFiltered(emit);
    } catch (e) {
      final fetchedBanners = await bannersFuture;
      await wishlistFuture;
      _isLoading = false;
      final message = _errorMessage(e);
      if (previous != null) {
        emit(previous.copyWith(
          banners: fetchedBanners.isNotEmpty ? fetchedBanners : previous.banners,
          wishlistedIds: Set<String>.from(_wishlist),
          wishlistItems: List<ProductModel>.from(_wishlistItems),
          isFetching: false,
          errorMessage: message,
        ));
      } else {
        // Keep the existing UI usable (empty lists) and expose the error.
        emit(ProductLoaded(
          banners: fetchedBanners,
          categories: const [],
          allProducts: const [],
          filteredProducts: const [],
          selectedCategoryId: _c.categoryId,
          selectedSubcategory: _c.subcategory,
          selectedSubcategoryId: _c.subCategoryId,
          searchQuery: _c.query,
          sortBy: _c.sortBy,
          wishlistedIds: Set<String>.from(_wishlist),
          wishlistItems: List<ProductModel>.from(_wishlistItems),
          errorMessage: message,
        ));
      }
    }
  }

  /// Attaches product counts to API categories without altering API fields.
  List<CategoryModel> _withCounts(
      List<CategoryModel> categories, List<ProductModel> products) {
    final counts = <String, int>{};
    for (final p in products) {
      counts[p.categoryId] = (counts[p.categoryId] ?? 0) + 1;
    }
    return categories
        .map((c) => c.copyWith(itemCount: counts[c.id] ?? 0))
        .toList();
  }

  // ── Filter events ─────────────────────────────────────────────────────────

  /// Step 2 of flow: Category ID → `GET /api/v1/categories/{id}/subcategories` → Subcategory ID.
  Future<void> _refreshCategorySubcategories(
      String categoryId, Emitter<ProductState> emit) async {
    if (state is! ProductLoaded) return;
    if (categoryId == 'all' || categoryId.isEmpty) {
      final current = state as ProductLoaded;
      emit(current.copyWith(
        clearActiveCategoryDetail: true,
        clearActiveSubcategoryDetail: true,
      ));
      return;
    }
    try {
      final children = await _repository.getCategorySubcategories(categoryId);
      if (emit.isDone || state is! ProductLoaded) return;
      final current = state as ProductLoaded;

      final existingCat = current.categories
          .where((c) => c.id == categoryId)
          .firstOrNull;
      final baseDetail =
          _repository.cachedCategoryById(categoryId) ?? existingCat;
      final detail = (baseDetail ??
              CategoryModel(
                id: categoryId,
                name: '',
                imageUrl: '',
              ))
          .copyWith(
        subcategories: children.isNotEmpty
            ? children.map((c) => c.name).toList()
            : baseDetail?.subcategories,
        children: children.isNotEmpty ? children : baseDetail?.children,
      );

      CategoryModel? subDetail;
      if ((_c.subCategoryId.isNotEmpty) ||
          (_c.subcategory != 'All' && _c.subcategory.isNotEmpty)) {
        final subId = _c.subCategoryId.isNotEmpty
            ? _c.subCategoryId
            : (_repository.subcategoryIdFor(categoryId, _c.subcategory) ??
                detail.children
                    .where((ch) =>
                        ch.name.toLowerCase() ==
                            _c.subcategory.toLowerCase() ||
                        ch.id == _c.subcategory)
                    .map((ch) => ch.id)
                    .firstOrNull ??
                '');
        if (subId.isNotEmpty) {
          _c.subCategoryId = subId;
          subDetail = detail.children
                  .where((ch) => ch.id == subId)
                  .firstOrNull ??
              _repository.cachedCategoryById(subId);
          if (subDetail != null &&
              (_c.subcategory == 'All' || _c.subcategory.isEmpty)) {
            _c.subcategory = subDetail.name;
          }
        }
      }

      final normalizedAll = _repository.normalizeProducts(current.allProducts);
      final updatedCats = current.categories.map((c) {
        if (c.id != categoryId) return c;
        return c.copyWith(
          name: detail.name.isNotEmpty ? detail.name : c.name,
          description: detail.description.isNotEmpty
              ? detail.description
              : c.description,
          imageUrl: detail.imageUrl.isNotEmpty ? detail.imageUrl : c.imageUrl,
          subcategories: detail.subcategories.isNotEmpty
              ? detail.subcategories
              : c.subcategories,
          children:
              detail.children.isNotEmpty ? detail.children : c.children,
        );
      }).toList();
      emit(current.copyWith(
        categories: _withCounts(updatedCats, normalizedAll),
        allProducts: normalizedAll,
        selectedSubcategory: _c.subcategory,
        selectedSubcategoryId: _c.subCategoryId,
        activeCategoryDetail: detail,
        activeSubcategoryDetail: subDetail,
        clearActiveSubcategoryDetail: subDetail == null,
      ));
    } catch (_) {}
  }

  Future<void> _onSelectCategory(
      SelectCategoryEvent event, Emitter<ProductState> emit) async {
    _c.categoryId = event.categoryId;
    _c.subcategory = event.subcategory;
    _c.subCategoryId = event.subCategoryId.isNotEmpty
        ? event.subCategoryId
        : (event.subcategory == 'All' || event.subcategory.isEmpty
            ? ''
            : (_repository.subcategoryIdFor(
                    event.categoryId, event.subcategory) ??
                ''));
    await _refreshCategorySubcategories(_c.categoryId, emit);
    await _refilter(emit);
  }

  /// GET /products/{id}
  Future<void> _onLoadProductDetail(
      LoadProductDetailEvent event, Emitter<ProductState> emit) async {
    if (event.productId.isEmpty) return;
    try {
      final fresh = await _repository.getProductById(event.productId);
      if (emit.isDone || state is! ProductLoaded) return;
      final current = state as ProductLoaded;
      final updatedAll = current.allProducts
          .map((p) => p.id == fresh.id ? fresh : p)
          .toList();
      final updatedFiltered = current.filteredProducts
          .map((p) => p.id == fresh.id ? fresh : p)
          .toList();
      emit(current.copyWith(
        allProducts: updatedAll,
        filteredProducts: updatedFiltered,
      ));
    } catch (_) {
      // Keep cached product details if offline or not found.
    }
  }

  Future<void> _onSearchProducts(
      SearchProductsEvent event, Emitter<ProductState> emit) async {
    _c.query = event.query;
    await _refilter(emit, debounce: event.query.trim().isNotEmpty);
  }

  Future<void> _onFilterProducts(
      FilterProductsEvent event, Emitter<ProductState> emit) async {
    _c.categoryId = event.categoryId ?? _c.categoryId;
    _c.subcategory = event.subcategory ?? _c.subcategory;
    if (event.subCategoryId != null) {
      _c.subCategoryId = event.subCategoryId!;
    } else if (event.subcategory != null) {
      if (event.subcategory == 'All' || event.subcategory!.isEmpty) {
        _c.subCategoryId = '';
      } else {
        _c.subCategoryId =
            _repository.subcategoryIdFor(_c.categoryId, _c.subcategory) ?? '';
      }
    }
    if (event.query != null) {
      _c.query = event.query!;
    }
    _c.sortBy = event.sortBy ?? _c.sortBy;
    if (event.categoryId != null ||
        event.subcategory != null ||
        event.subCategoryId != null) {
      await _refreshCategorySubcategories(_c.categoryId, emit);
    }
    await _refilter(emit);
  }

  /// Applies the current criteria: instant local result first, then the
  /// authoritative result from GET /products when server params apply.
  Future<void> _refilter(Emitter<ProductState> emit,
      {bool debounce = false}) async {
    if (state is! ProductLoaded) {
      // Catalog not loaded yet – criteria are applied when it arrives.
      if (!_isLoading) add(LoadProductsEvent());
      return;
    }
    final current = state as ProductLoaded;

    // Previous load failed → retry (e.g. "Reset All Filters" / re-open list).
    if (current.allProducts.isEmpty && current.errorMessage != null) {
      add(LoadProductsEvent());
      return;
    }

    emit(current.copyWith(
      selectedCategoryId: _c.categoryId,
      selectedSubcategory: _c.subcategory,
      selectedSubcategoryId: _c.subCategoryId,
      searchQuery: _c.query,
      sortBy: _c.sortBy,
      filteredProducts: _applyLocalFilters(current.allProducts),
      searchedCategories:
          _c.query.trim().isEmpty ? const [] : current.searchedCategories,
      searchTotalResults:
          _c.query.trim().isEmpty ? 0 : current.searchTotalResults,
      isFetching: _needsServerQuery,
      clearError: true,
    ));

    if (!_needsServerQuery) {
      _requestId++; // cancel any in-flight server query
      return;
    }

    if (debounce) {
      final id = ++_requestId;
      await Future.delayed(_searchDebounce);
      if (id != _requestId) return; // superseded by newer input
    }
    await _fetchFiltered(emit);
  }

  // ── Server-side filtering ─────────────────────────────────────────────────

  bool get _hasServerCategory =>
      (_c.categoryId != 'all' && _c.categoryId.isNotEmpty) ||
      _c.subCategoryId.isNotEmpty;

  ProductSort get _serverSort {
    switch (_c.sortBy) {
      case 'price_low':
        return ProductSort.priceAsc;
      case 'price_high':
        return ProductSort.priceDesc;
      default:
        return ProductSort.none;
    }
  }

  /// Search, category/subcategory and price sorting are supported by GET /products.
  bool get _needsServerQuery =>
      _c.query.trim().isNotEmpty ||
      _hasServerCategory ||
      _serverSort.sortBy != null;

  Future<void> _fetchFiltered(Emitter<ProductState> emit) async {
    final id = ++_requestId;
    final hasSearch = _c.query.trim().isNotEmpty;
    try {
      if (hasSearch) {
        final searchResult = await _repository.searchCatalog(_c.query);
        if (id != _requestId || emit.isDone) return;
        final current = state;
        if (current is! ProductLoaded) return;

        // Merge any searched products into allProducts so ProductDetailsScreen
        // and cart lookups always find them.
        final byId = <String, ProductModel>{
          for (final p in current.allProducts) p.id: p,
        };
        for (final p in searchResult.products) {
          byId[p.id] = p;
        }
        final mergedAll = byId.values.toList();

        // If GET /search returned matching categories but no direct products,
        // include catalog products belonging to those matched categories.
        var baseProducts = searchResult.products;
        if (baseProducts.isEmpty && searchResult.categories.isNotEmpty) {
          final matchedCatIds =
              searchResult.categories.map((c) => c.id).toSet();
          baseProducts = mergedAll
              .where((p) => matchedCatIds.contains(p.categoryId))
              .toList();
        }

        emit(current.copyWith(
          allProducts: mergedAll,
          filteredProducts: _applyLocalFilters(
            baseProducts,
            serverFiltered: false,
            skipQueryFilter: true,
          ),
          searchedCategories: searchResult.categories,
          searchTotalResults: searchResult.totalResults,
          isFetching: false,
          clearError: true,
        ));
        return;
      }

      final products = _hasServerCategory
          ? await _repository.getProductsForCategory(
              categoryId: _c.categoryId,
              subCategoryId: _c.subCategoryId,
              subcategory: _c.subcategory,
              sort: _serverSort,
            )
          : await _repository.getAllProducts(
              sort: _serverSort,
            );
      if (id != _requestId || emit.isDone) return;
      final current = state;
      if (current is! ProductLoaded) return;

      // Merge any newly fetched category/subcategory products into allProducts.
      final byId = <String, ProductModel>{
        for (final p in current.allProducts) p.id: p,
      };
      for (final p in products) {
        byId[p.id] = p;
      }
      final mergedAll = byId.values.toList();

      emit(current.copyWith(
        allProducts: mergedAll,
        categories: _withCounts(current.categories, mergedAll),
        filteredProducts:
            _applyLocalFilters(products, serverFiltered: true),
        searchedCategories: const [],
        searchTotalResults: 0,
        isFetching: false,
        clearError: true,
      ));
    } catch (e) {
      if (id != _requestId || emit.isDone) return;
      final current = state;
      if (current is! ProductLoaded) return;
      // Keep the locally filtered result and surface the error.
      emit(current.copyWith(
          isFetching: false, errorMessage: _errorMessage(e)));
    }
  }

  // ── Wishlist ──────────────────────────────────────────────────────────────

  Future<void> _onLoadWishlist(
      LoadWishlistEvent event, Emitter<ProductState> emit) async {
    await _syncRemoteWishlist();
    if (emit.isDone || state is! ProductLoaded) return;
    final current = state as ProductLoaded;
    emit(current.copyWith(
      wishlistedIds: Set<String>.from(_wishlist),
      wishlistItems: List<ProductModel>.from(_wishlistItems),
    ));
  }

  void _onClearWishlist(
      ClearWishlistEvent event, Emitter<ProductState> emit) {
    _wishlist = {};
    _wishlistItems = [];
    if (state is ProductLoaded) {
      final current = state as ProductLoaded;
      emit(current.copyWith(
        wishlistedIds: const {},
        wishlistItems: const [],
      ));
    }
  }

  Future<void> _onToggleWishlist(
      ToggleWishlistEvent event, Emitter<ProductState> emit) async {
    final productId = event.productId;
    if (productId.isEmpty) return;

    final wasWishlisted = _wishlist.contains(productId);
    final updatedSet = Set<String>.from(_wishlist);
    if (wasWishlisted) {
      updatedSet.remove(productId);
      _wishlistItems =
          _wishlistItems.where((p) => p.id != productId).toList();
    } else {
      updatedSet.add(productId);
      if (state is ProductLoaded) {
        final current = state as ProductLoaded;
        final match = current.allProducts.where((p) => p.id == productId);
        if (match.isNotEmpty &&
            !_wishlistItems.any((p) => p.id == productId)) {
          _wishlistItems = [
            ..._wishlistItems,
            match.first.copyWith(isWishlisted: true),
          ];
        }
      }
    }
    _wishlist = updatedSet;

    if (state is ProductLoaded) {
      final current = state as ProductLoaded;
      emit(current.copyWith(
        wishlistedIds: Set<String>.from(_wishlist),
        wishlistItems: List<ProductModel>.from(_wishlistItems),
        clearError: true,
      ));
    }

    if (!await _hasAuthSession()) return;

    try {
      final inWishlist = await _repository.toggleWishlist(productId);
      if (inWishlist != null) {
        final synced = Set<String>.from(_wishlist);
        if (inWishlist) {
          synced.add(productId);
        } else {
          synced.remove(productId);
          _wishlistItems =
              _wishlistItems.where((p) => p.id != productId).toList();
        }
        _wishlist = synced;
      }

      // Refresh the server wishlist in the background so wishlistItems stays authoritative.
      await _syncRemoteWishlist();

      if (emit.isDone || state is! ProductLoaded) return;
      final current = state as ProductLoaded;
      emit(current.copyWith(
        wishlistedIds: Set<String>.from(_wishlist),
        wishlistItems: List<ProductModel>.from(_wishlistItems),
      ));
    } catch (e) {
      // Revert optimistic toggle if the API request failed.
      final reverted = Set<String>.from(_wishlist);
      if (wasWishlisted) {
        reverted.add(productId);
      } else {
        reverted.remove(productId);
      }
      _wishlist = reverted;

      if (emit.isDone || state is! ProductLoaded) return;
      final current = state as ProductLoaded;
      emit(current.copyWith(
        wishlistedIds: Set<String>.from(_wishlist),
        errorMessage: _errorMessage(e),
      ));
    }
  }

  // ── Local filtering (filters the API doesn't support) ─────────────────────

  /// When [serverFiltered] is true, search / category / price sort were
  /// already applied by the API and its ordering is preserved.
  List<ProductModel> _applyLocalFilters(
    List<ProductModel> source, {
    bool serverFiltered = false,
    bool skipQueryFilter = false,
  }) {
    var result = List<ProductModel>.from(source);

    // Category filter
    if (_c.categoryId != 'all' && _c.categoryId.isNotEmpty) {
      result = result
          .where((p) =>
              p.categoryId == _c.categoryId ||
              p.subCategoryId == _c.categoryId ||
              (_c.subCategoryId.isNotEmpty &&
                  (p.subCategoryId == _c.subCategoryId ||
                      p.categoryId == _c.subCategoryId)))
          .toList();
    }

    // Subcategory filter (by Subcategory ID or name)
    if (_c.subCategoryId.isNotEmpty) {
      result = result.where((p) {
        if (p.subCategoryId == _c.subCategoryId ||
            p.categoryId == _c.subCategoryId) {
          return true;
        }
        if (_c.subcategory != 'All' && _c.subcategory.isNotEmpty) {
          final target = _c.subcategory.toLowerCase();
          return p.subcategory.toLowerCase() == target ||
              p.categoryName.toLowerCase() == target;
        }
        return false;
      }).toList();
    } else if (_c.subcategory != 'All' && _c.subcategory.isNotEmpty) {
      final target = _c.subcategory.toLowerCase();
      result = result
          .where((p) =>
              p.subcategory.toLowerCase() == target ||
              p.categoryName.toLowerCase() == target)
          .toList();
    }

    // Query filter (instant feedback before the API responds)
    if (!serverFiltered && !skipQueryFilter && _c.query.trim().isNotEmpty) {
      final q = _c.query.toLowerCase().trim();
      result = result
          .where((p) =>
              p.name.toLowerCase().contains(q) ||
              p.description.toLowerCase().contains(q) ||
              p.subcategory.toLowerCase().contains(q) ||
              p.categoryName.toLowerCase().contains(q) ||
              p.sku.toLowerCase().contains(q))
          .toList();
    }

    // Sorting (stable – ties keep the API order)
    final order = {for (var i = 0; i < result.length; i++) result[i].id: i};
    int tie(ProductModel a, ProductModel b) =>
        (order[a.id] ?? 0).compareTo(order[b.id] ?? 0);

    switch (_c.sortBy) {
      case 'price_low':
        if (!serverFiltered) {
          result.sort((a, b) {
            final c = a.price.compareTo(b.price);
            return c != 0 ? c : tie(a, b);
          });
        }
        break;
      case 'price_high':
        if (!serverFiltered) {
          result.sort((a, b) {
            final c = b.price.compareTo(a.price);
            return c != 0 ? c : tie(a, b);
          });
        }
        break;
      case 'rating':
        result.sort((a, b) {
          final c = b.rating.compareTo(a.rating);
          return c != 0 ? c : tie(a, b);
        });
        break;
      case 'popular':
      default:
        // Featured (bestseller) products first.
        result.sort((a, b) {
          final c = (b.isBestseller ? 1 : 0).compareTo(a.isBestseller ? 1 : 0);
          if (c != 0) return c;
          final r = b.reviewCount.compareTo(a.reviewCount);
          return r != 0 ? r : tie(a, b);
        });
        break;
    }

    return result;
  }
}
