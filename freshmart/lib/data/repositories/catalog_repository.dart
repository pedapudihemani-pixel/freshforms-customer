import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_config.dart';
import '../models/banner_model.dart';
import '../models/category_model.dart';
import '../models/paginated_result.dart';
import '../models/product_model.dart';

/// Sort options supported by GET /products.
class ProductSort {
  final String? sortBy;
  final String? sortOrder; // 'ASC' | 'DESC'
  const ProductSort({this.sortBy, this.sortOrder});

  static const none = ProductSort();
  static const priceAsc = ProductSort(sortBy: 'price', sortOrder: 'ASC');
  static const priceDesc = ProductSort(sortBy: 'price', sortOrder: 'DESC');
}

/// Result returned by `GET /api/v1/search?q=<query>`.
class SearchResult {
  final String query;
  final List<CategoryModel> categories;
  final List<ProductModel> products;
  final int totalResults;

  const SearchResult({
    required this.query,
    required this.categories,
    required this.products,
    required this.totalResults,
  });
}

/// Categories + products API.
class CatalogRepository {
  CatalogRepository({ApiClient? client}) : _client = client ?? ApiClient.instance;

  final ApiClient _client;

  /// child category id → parent category id (filled by [getCategories] / [getSubcategories]).
  final Map<String, String> _childToParent = {};

  /// child category id → child category name.
  final Map<String, String> _childNames = {};

  /// parent category id → list of child category ids.
  final Map<String, List<String>> _parentToChildIds = {};

  /// `"$parentId::$childName"` → child category id.
  final Map<String, String> _childNameToId = {};

  /// Cached category/subcategory models by ID from `GET /subcategories/{id}`.
  final Map<String, CategoryModel> _subcategoriesById = {};

  /// Resolves the subcategory ID for a given [parentCategoryId] and [subcategoryName].
  String? subcategoryIdFor(String parentCategoryId, String subcategoryName) {
    final direct = _childNameToId['$parentCategoryId::$subcategoryName'];
    if (direct != null && direct.isNotEmpty) return direct;
    for (final entry in _childNames.entries) {
      if (entry.value.toLowerCase() == subcategoryName.toLowerCase() &&
          (_childToParent[entry.key] == parentCategoryId ||
              parentCategoryId.isEmpty ||
              parentCategoryId == 'all')) {
        return entry.key;
      }
    }
    return null;
  }

  /// Resolves the subcategory name for a given [subCategoryId].
  String? subcategoryNameForId(String subCategoryId) =>
      _childNames[subCategoryId];

  /// Returns a cached category or subcategory by [id], if already loaded.
  CategoryModel? cachedCategoryById(String id) => _subcategoriesById[id];

  // ── Banners ───────────────────────────────────────────────────────────────

  /// GET /banners – active home banners ordered by `displayOrder`.
  Future<List<BannerModel>> getBanners() async {
    final res = await _client.get(
      CatalogEndpoints.banners,
      auth: false,
    );
    final dynamic payload = res.data;
    final List<dynamic> list = payload is List
        ? payload
        : (payload is Map && payload['items'] is List
            ? payload['items'] as List
            : (payload is Map && payload['banners'] is List
                ? payload['banners'] as List
                : const []));

    final raw = list
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();

    final banners = <BannerModel>[];
    for (var i = 0; i < raw.length; i++) {
      final banner = BannerModel.fromJson(raw[i], index: i);
      if (banner.isActive) {
        banners.add(banner);
      }
    }

    banners.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
    return banners;
  }

  /// Resolves `categoryTarget` (and `subcategoryTarget`) for banners against
  /// the loaded top-level [categories] and child-category index.
  List<BannerModel> resolveBannerTargets(
    List<BannerModel> banners,
    List<CategoryModel> categories,
  ) {
    if (banners.isEmpty) return banners;
    return banners.map((banner) {
      if (banner.linkType != 'CATEGORY' || banner.linkValue.isEmpty) {
        return banner.copyWith(
          categoryTarget: 'all',
          subcategoryTarget: 'All',
        );
      }

      final lv = banner.linkValue.trim();

      // 1. Direct match with a top-level category ID.
      for (final cat in categories) {
        if (cat.id == lv) {
          return banner.copyWith(
            categoryTarget: cat.id,
            subcategoryTarget: 'All',
          );
        }
      }

      // 2. Match with a child category ID mapped to its parent category.
      final parentId = _childToParent[lv];
      if (parentId != null && parentId.isNotEmpty) {
        final subName = _childNames[lv];
        return banner.copyWith(
          categoryTarget: parentId,
          subcategoryTarget:
              (subName != null && subName.isNotEmpty) ? subName : 'All',
        );
      }

      // 3. Match by category slug or displayOrder.
      for (final cat in categories) {
        if (cat.slug.isNotEmpty &&
            cat.slug.toLowerCase() == lv.toLowerCase()) {
          return banner.copyWith(
            categoryTarget: cat.id,
            subcategoryTarget: 'All',
          );
        }
        if (cat.displayOrder.toString() == lv) {
          return banner.copyWith(
            categoryTarget: cat.id,
            subcategoryTarget: 'All',
          );
        }
      }

      // 4. Match by keywords in banner title against category name.
      final titleLower = banner.title.toLowerCase();
      for (final cat in categories) {
        final words = cat.name
            .toLowerCase()
            .split(RegExp(r'[^a-z0-9]+'))
            .where((w) => w.length >= 4);
        if (words.any(titleLower.contains)) {
          return banner.copyWith(
            categoryTarget: cat.id,
            subcategoryTarget: 'All',
          );
        }
      }

      // 5. Fallback to 'all' so ProductListScreen always shows products.
      return banner.copyWith(
        categoryTarget: 'all',
        subcategoryTarget: 'All',
      );
    }).toList();
  }

  // ── Categories & Subcategories ────────────────────────────────────────────

  void _indexChild({
    required String parentId,
    required String childId,
    required String childName,
  }) {
    if (parentId.isEmpty || childId.isEmpty || childName.isEmpty) return;
    _childToParent[childId] = parentId;
    _childNames[childId] = childName;
    final list = _parentToChildIds.putIfAbsent(parentId, () => <String>[]);
    if (!list.contains(childId)) {
      list.add(childId);
    }
    _childNameToId['$parentId::$childName'] = childId;
  }

  void _indexChildrenFromMap(Map<String, dynamic> parent) {
    final parentId = (parent['id'] ?? '').toString();
    final kids = parent['children'];
    if (kids is! List) return;
    final activeKids = kids
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .where((k) => k['isActive'] != false)
        .toList();
    activeKids.sort((a, b) {
      final ao = a['displayOrder'] is num
          ? (a['displayOrder'] as num).toInt()
          : (int.tryParse('${a['displayOrder'] ?? ''}') ?? 0);
      final bo = b['displayOrder'] is num
          ? (b['displayOrder'] as num).toInt()
          : (int.tryParse('${b['displayOrder'] ?? ''}') ?? 0);
      return ao.compareTo(bo);
    });
    for (final k in activeKids) {
      final id = (k['id'] ?? '').toString();
      final name = (k['name'] ?? '').toString();
      _indexChild(parentId: parentId, childId: id, childName: name);
      _indexChildrenFromMap(k);
    }
  }

  /// `GET /categories` – active top-level categories ordered by `displayOrder`,
  /// enriched with subcategories from `GET /categories/{id}/subcategories`.
  Future<List<CategoryModel>> getCategories({bool includeInactive = false}) async {
    final res = await _client.get(
      CatalogEndpoints.categories,
      query: const {'includeChildren': true},
    );
    final raw = res.data is List
        ? (res.data as List)
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList()
        : <Map<String, dynamic>>[];

    _childToParent.clear();
    _childNames.clear();
    _parentToChildIds.clear();
    _childNameToId.clear();

    for (final c in raw) {
      _indexChildrenFromMap(c);
      final parentId = c['parentId']?.toString();
      if (parentId != null && parentId.isNotEmpty && c['isActive'] != false) {
        _indexChild(
          parentId: parentId,
          childId: (c['id'] ?? '').toString(),
          childName: (c['name'] ?? '').toString(),
        );
      }
    }

    final topLevel = raw.where((c) {
      final p = c['parentId']?.toString();
      final isTop = p == null || p.isEmpty;
      return includeInactive ? isTop : (isTop && c['isActive'] != false);
    }).toList();

    final baseCategories = <CategoryModel>[];
    for (var i = 0; i < topLevel.length; i++) {
      final json = topLevel[i];
      final style = _styleFor((json['name'] ?? '').toString(), i);
      var cat = CategoryModel.fromJson(
        json,
        icon: style.icon,
        backgroundColor: style.color,
      );
      final childIds = _parentToChildIds[cat.id];
      if (cat.subcategories.isEmpty && childIds != null && childIds.isNotEmpty) {
        final names = childIds
            .map((id) => _childNames[id] ?? '')
            .where((n) => n.isNotEmpty)
            .toList();
        if (names.isNotEmpty) {
          cat = cat.copyWith(subcategories: names);
        }
      }
      _subcategoriesById[cat.id] = cat;
      baseCategories.add(cat);
    }

    baseCategories.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));

    // Fetch subcategories for each top-level category via
    // GET /api/v1/categories/{id}/subcategories.
    final enriched = await Future.wait(
      baseCategories.map((cat) async {
        try {
          final children = await getCategorySubcategories(cat.id);
          if (children.isNotEmpty) {
            final updated = cat.copyWith(
              subcategories: children.map((c) => c.name).toList(),
              children: children,
            );
            _subcategoriesById[cat.id] = updated;
            return updated;
          }
          return cat;
        } catch (_) {
          return cat;
        }
      }),
    );

    return enriched;
  }

  /// `GET /subcategories/{id}` – fetches a category/subcategory and its `children` subcategories.
  Future<CategoryModel> getSubcategories(
    String id, {
    ({String icon, Color color})? fallbackStyle,
  }) async {
    final res = await _client.get(
      CatalogEndpoints.subcategories(id),
    );

    if (res.data is List) {
      final kids = (res.data as List)
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .where((k) => k['isActive'] != false)
          .toList();
      kids.sort((a, b) {
        final ao = a['displayOrder'] is num
            ? (a['displayOrder'] as num).toInt()
            : (int.tryParse('${a['displayOrder'] ?? ''}') ?? 0);
        final bo = b['displayOrder'] is num
            ? (b['displayOrder'] as num).toInt()
            : (int.tryParse('${b['displayOrder'] ?? ''}') ?? 0);
        return ao.compareTo(bo);
      });
      final names = <String>[];
      final childModels = <CategoryModel>[];
      for (var i = 0; i < kids.length; i++) {
        final k = kids[i];
        final childId = (k['id'] ?? '').toString();
        final childName = (k['name'] ?? '').toString();
        _indexChild(parentId: id, childId: childId, childName: childName);
        if (childName.isNotEmpty) {
          names.add(childName);
          final childStyle = _styleFor(childName, i);
          final childModel = CategoryModel.fromJson(
            k,
            icon: childStyle.icon,
            backgroundColor: childStyle.color,
          );
          childModels.add(childModel);
          if (childId.isNotEmpty) {
            _subcategoriesById[childId] = childModel;
          }
        }
      }
      final style = fallbackStyle ?? _styleFor('', 0);
      final model = CategoryModel(
        id: id,
        name: '',
        imageUrl: '',
        icon: style.icon,
        backgroundColor: style.color,
        subcategories: names,
        children: childModels,
      );
      _subcategoriesById[id] = model;
      return model;
    }

    final map = res.dataMap;
    _indexChildrenFromMap(map);
    final name = (map['name'] ?? '').toString();
    final style = fallbackStyle ?? _styleFor(name, 0);
    final model = CategoryModel.fromJson(
      map,
      icon: style.icon,
      backgroundColor: style.color,
    );
    _subcategoriesById[id] = model;
    for (final child in model.children) {
      if (child.id.isNotEmpty) {
        _indexChild(parentId: id, childId: child.id, childName: child.name);
        _subcategoriesById[child.id] = child;
      }
    }
    return model;
  }

  /// `GET /categories/{id}` & `GET /categories/{id}/subcategories` – loads a category and its children.
  Future<CategoryModel> getCategoryById(String id) async {
    final cached = _subcategoriesById[id];
    final children = await getCategorySubcategories(id);
    if (cached != null && cached.name.isNotEmpty) {
      final updated = cached.copyWith(
        subcategories: children.isNotEmpty
            ? children.map((c) => c.name).toList()
            : cached.subcategories,
        children: children.isNotEmpty ? children : cached.children,
      );
      _subcategoriesById[id] = updated;
      return updated;
    }
    try {
      final res = await _client.get(CatalogEndpoints.category(id));
      final map = res.dataMap;
      _indexChildrenFromMap(map);
      final style = _styleFor((map['name'] ?? '').toString(), 0);
      final cat = CategoryModel.fromJson(
        map,
        icon: style.icon,
        backgroundColor: style.color,
      );
      final updated = cat.copyWith(
        subcategories: children.isNotEmpty
            ? children.map((c) => c.name).toList()
            : cat.subcategories,
        children: children.isNotEmpty ? children : cat.children,
      );
      _subcategoriesById[id] = updated;
      return updated;
    } catch (_) {
      return await getSubcategories(id);
    }
  }

  /// `GET /categories/{id}/subcategories` – fetches subcategories for a Category ID.
  Future<List<CategoryModel>> getCategorySubcategories(String id) async {
    try {
      final res = await _client.get(
        CatalogEndpoints.categorySubcategories(id),
      );
      final dynamic data = res.data;
      List<dynamic> list = const [];
      if (data is List) {
        list = data;
      } else if (data is Map) {
        _indexChildrenFromMap(Map<String, dynamic>.from(data));
        final dynamic kids = data['children'] ??
            data['subcategories'] ??
            data['subCategories'] ??
            data['items'];
        if (kids is List) {
          list = kids;
        }
      }

      final active = list
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .where((k) => k['isActive'] != false)
          .toList();
      active.sort((a, b) {
        final ao = a['displayOrder'] is num
            ? (a['displayOrder'] as num).toInt()
            : (int.tryParse('${a['displayOrder'] ?? ''}') ?? 0);
        final bo = b['displayOrder'] is num
            ? (b['displayOrder'] as num).toInt()
            : (int.tryParse('${b['displayOrder'] ?? ''}') ?? 0);
        return ao.compareTo(bo);
      });

      final childModels = <CategoryModel>[];
      for (var i = 0; i < active.length; i++) {
        final m = active[i];
        final childId = (m['id'] ?? '').toString();
        final childName = (m['name'] ?? '').toString();
        if (childName.isEmpty) continue;
        _indexChild(parentId: id, childId: childId, childName: childName);
        final style = _styleFor(childName, i);
        final model = CategoryModel.fromJson(
          {
            ...m,
            if (m['parentId'] == null) 'parentId': id,
          },
          icon: style.icon,
          backgroundColor: style.color,
        );
        childModels.add(model);
        if (childId.isNotEmpty) {
          _subcategoriesById[childId] = model;
        }
      }

      if (childModels.isNotEmpty) {
        return childModels;
      }
    } catch (_) {
      // Fallback to GET /subcategories/{id} if /categories/{id}/subcategories is unavailable.
    }

    try {
      final cat = await getSubcategories(id);
      return cat.children;
    } catch (_) {
      return const <CategoryModel>[];
    }
  }

  /// `GET /subcategories`
  Future<List<CategoryModel>> getAllSubcategories() async {
    final res = await _client.get(
      CatalogEndpoints.allSubcategories,
    );
    final list = res.data is List
        ? res.data as List
        : (res.data is Map && (res.data as Map)['items'] is List
            ? (res.data as Map)['items'] as List
            : const []);
    return list.whereType<Map>().toList().asMap().entries.map((entry) {
      final m = Map<String, dynamic>.from(entry.value);
      final style = _styleFor((m['name'] ?? '').toString(), entry.key);
      return CategoryModel.fromJson(
        m,
        icon: style.icon,
        backgroundColor: style.color,
      );
    }).toList();
  }

  /// `GET /units`
  Future<List<Map<String, dynamic>>> getUnits() async {
    final res = await _client.get(CatalogEndpoints.units, auth: false);
    final list = res.data is List
        ? res.data as List
        : (res.data is Map && (res.data as Map)['items'] is List
            ? (res.data as Map)['items'] as List
            : const []);
    return list
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
  }

  // ── Products ──────────────────────────────────────────────────────────────

  ProductModel _parseProduct(Map<String, dynamic> json) {
    final catId = (json['categoryId'] ??
            (json['category'] is Map ? json['category']['id'] : '') ??
            '')
        .toString();
    final subCatId = (json['subCategoryId'] ??
            json['subcategoryId'] ??
            (json['subCategory'] is Map ? json['subCategory']['id'] : '') ??
            (json['subcategory'] is Map ? json['subcategory']['id'] : '') ??
            '')
        .toString();
    final subCatName = (json['subCategoryName'] ??
            json['subcategoryName'] ??
            (json['subCategory'] is Map ? json['subCategory']['name'] : '') ??
            (json['subcategory'] is Map ? json['subcategory']['name'] : '') ??
            '')
        .toString();

    if (subCatId.isNotEmpty) {
      final parent =
          catId.isNotEmpty ? catId : (_childToParent[subCatId] ?? '');
      final subName = _childNames[subCatId] ?? subCatName;
      return ProductModel.fromJson(
        json,
        categoryId: parent.isNotEmpty ? parent : catId,
        subCategoryId: subCatId,
        subcategory: subName,
      );
    }
    final parent = _childToParent[catId];
    if (parent != null && parent.isNotEmpty) {
      return ProductModel.fromJson(
        json,
        categoryId: parent,
        subCategoryId: catId,
        subcategory: _childNames[catId] ?? subCatName,
      );
    }
    return ProductModel.fromJson(
      json,
      categoryId: catId,
      subCategoryId: '',
      subcategory: subCatName,
    );
  }

  /// Normalizes products whose `categoryId` is a child category ID or whose
  /// `subCategoryId` maps to a parent category and subcategory name.
  List<ProductModel> normalizeProducts(List<ProductModel> products) {
    if (_childToParent.isEmpty && _childNames.isEmpty) return products;
    return products.map((p) {
      if (p.subCategoryId.isNotEmpty) {
        final parent = _childToParent[p.subCategoryId];
        final subName = _childNames[p.subCategoryId];
        return p.copyWith(
          categoryId:
              (parent != null && parent.isNotEmpty) ? parent : p.categoryId,
          subcategory: p.subcategory.isNotEmpty
              ? p.subcategory
              : (subName ?? ''),
        );
      }
      final parent = _childToParent[p.categoryId];
      if (parent != null && parent.isNotEmpty) {
        return p.copyWith(
          categoryId: parent,
          subCategoryId: p.categoryId,
          subcategory: p.subcategory.isNotEmpty
              ? p.subcategory
              : (_childNames[p.categoryId] ?? ''),
        );
      }
      if (p.subcategory.isNotEmpty && p.subCategoryId.isEmpty) {
        final subId = subcategoryIdFor(p.categoryId, p.subcategory);
        if (subId != null && subId.isNotEmpty) {
          return p.copyWith(subCategoryId: subId);
        }
      }
      return p;
    }).toList();
  }

  /// Fetches products following:
  /// Category ID → Subcategories API → Subcategory ID → `GET /api/v1/products` → Products.
  Future<List<ProductModel>> getProductsForCategory({
    required String categoryId,
    String? subCategoryId,
    String subcategory = 'All',
    ProductSort sort = ProductSort.none,
  }) async {
    final resolvedSubId = (subCategoryId != null && subCategoryId.isNotEmpty)
        ? subCategoryId
        : ((subcategory != 'All' && subcategory.isNotEmpty)
            ? subcategoryIdFor(categoryId, subcategory)
            : null);

    // 1. Inside a specific Subcategory (Subcategory ID → Products API → Products)
    if ((resolvedSubId != null && resolvedSubId.isNotEmpty) ||
        (subcategory != 'All' && subcategory.isNotEmpty)) {
      final subName = (subcategory != 'All' && subcategory.isNotEmpty)
          ? subcategory
          : (resolvedSubId != null
              ? (_childNames[resolvedSubId] ?? '')
              : '');

      final futures = <Future<List<ProductModel>>>[
        if (resolvedSubId != null && resolvedSubId.isNotEmpty) ...[
          getAllProducts(
            subCategoryId: resolvedSubId,
            categoryId: categoryId != 'all' ? categoryId : null,
            sort: sort,
          ).catchError((_) => const <ProductModel>[]),
          getAllProducts(
            categoryId: resolvedSubId,
            sort: sort,
          ).catchError((_) => const <ProductModel>[]),
        ],
        if (categoryId.isNotEmpty && categoryId != 'all')
          getAllProducts(
            categoryId: categoryId,
            sort: sort,
          ).catchError((_) => const <ProductModel>[]),
      ];

      final results = await Future.wait(futures);
      final byId = <String, ProductModel>{};
      for (final list in results) {
        for (final p in normalizeProducts(list)) {
          byId[p.id] = p;
        }
      }

      return byId.values.where((p) {
        if (resolvedSubId != null && resolvedSubId.isNotEmpty) {
          if (p.subCategoryId == resolvedSubId ||
              p.categoryId == resolvedSubId) {
            return true;
          }
        }
        if (subName.isNotEmpty) {
          final target = subName.toLowerCase();
          if (p.subcategory.toLowerCase() == target ||
              p.categoryName.toLowerCase() == target) {
            return true;
          }
        }
        return false;
      }).toList();
    }

    // 2. All products inside the Category (Category ID + its Subcategory IDs)
    final childIds = _parentToChildIds[categoryId] ?? const <String>[];
    final lists = await Future.wait([
      getAllProducts(categoryId: categoryId, sort: sort)
          .catchError((_) => const <ProductModel>[]),
      for (final cid in childIds)
        getAllProducts(categoryId: cid, sort: sort)
            .catchError((_) => const <ProductModel>[]),
    ]);

    final validIds = <String>{categoryId, ...childIds};
    final byId = <String, ProductModel>{};
    for (final list in lists) {
      for (final p in normalizeProducts(list)) {
        if (validIds.contains(p.categoryId) ||
            (p.subCategoryId.isNotEmpty &&
                validIds.contains(p.subCategoryId))) {
          byId[p.id] = p;
        }
      }
    }
    return byId.values.toList();
  }

  /// `GET /search?q=<query>` – searches across categories and products.
  Future<SearchResult> searchCatalog(String query) async {
    final trimmed = query.trim();
    final res = await _client.get(
      CatalogEndpoints.search,
      query: {'q': trimmed},
    );

    final map = res.dataMap;
    final rawCategories = map['categories'] is List
        ? (map['categories'] as List)
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList()
        : <Map<String, dynamic>>[];

    final rawProducts = map['products'] is List
        ? (map['products'] as List)
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList()
        : (res.data is List
            ? (res.data as List)
                .whereType<Map>()
                .map((m) => Map<String, dynamic>.from(m))
                .toList()
            : <Map<String, dynamic>>[]);

    final categories = <CategoryModel>[];
    for (var i = 0; i < rawCategories.length; i++) {
      final cJson = rawCategories[i];
      final style = _styleFor((cJson['name'] ?? '').toString(), i);
      categories.add(
        CategoryModel.fromJson(
          cJson,
          icon: style.icon,
          backgroundColor: style.color,
        ),
      );
    }

    final products = rawProducts.map(_parseProduct).toList();
    final totalRaw = map['totalResults'];
    final totalResults = totalRaw is num
        ? totalRaw.toInt()
        : (int.tryParse('${totalRaw ?? ''}') ??
            (categories.length + products.length));

    return SearchResult(
      query: (map['query'] ?? trimmed).toString(),
      categories: categories,
      products: products,
      totalResults: totalResults,
    );
  }

  /// GET /products (single page).
  Future<PaginatedResult<ProductModel>> getProducts({
    int page = 1,
    int limit = 20,
    String? search,
    String? categoryId,
    String? subCategoryId,
    bool? isFeatured,
    ProductSort sort = ProductSort.none,
  }) async {
    final res = await _client.get(
      CatalogEndpoints.products,
      query: {
        'page': page,
        'limit': limit.clamp(1, CatalogEndpoints.maxPageSize),
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (categoryId != null && categoryId.isNotEmpty) 'categoryId': categoryId,
        if (subCategoryId != null && subCategoryId.isNotEmpty)
          'subCategoryId': subCategoryId,
        if (isFeatured != null) 'isFeatured': isFeatured,
        if (sort.sortBy != null) 'sortBy': sort.sortBy,
        if (sort.sortOrder != null) 'sortOrder': sort.sortOrder,
      },
    );
    return PaginatedResult.fromResponse(res.data, res.meta, _parseProduct);
  }

  /// Fetches every page of GET /products for the given filters.
  Future<List<ProductModel>> getAllProducts({
    String? search,
    String? categoryId,
    String? subCategoryId,
    bool? isFeatured,
    ProductSort sort = ProductSort.none,
    int maxPages = 20,
  }) async {
    final all = <ProductModel>[];
    var page = 1;
    while (true) {
      final result = await getProducts(
        page: page,
        limit: CatalogEndpoints.maxPageSize,
        search: search,
        categoryId: categoryId,
        subCategoryId: subCategoryId,
        isFeatured: isFeatured,
        sort: sort,
      );
      all.addAll(result.items);
      if (!result.hasMore || result.items.isEmpty || page >= maxPages) break;
      page++;
    }
    return all;
  }

  /// GET /products/{id}
  Future<ProductModel> getProductById(String id) async {
    final res = await _client.get(CatalogEndpoints.product(id));
    return _parseProduct(res.dataMap);
  }

  // ── Wishlist ──────────────────────────────────────────────────────────────

  /// GET /wishlist – authenticated user's wishlisted products.
  Future<List<ProductModel>> getWishlist() async {
    final res = await _client.get(CustomerEndpoints.wishlist, auth: true);
    final dynamic payload = res.data;
    final List<dynamic> list = payload is List
        ? payload
        : (payload is Map && payload['items'] is List
            ? payload['items'] as List
            : (payload is Map && payload['wishlist'] is List
                ? payload['wishlist'] as List
                : const []));

    return list
        .whereType<Map>()
        .map((m) => _parseProduct(Map<String, dynamic>.from(m))
            .copyWith(isWishlisted: true))
        .where((p) => p.id.isNotEmpty)
        .toList();
  }

  /// POST /wishlist – adds a product to the user's wishlist.
  Future<void> addToWishlist(String productId) async {
    await _client.post(
      CustomerEndpoints.wishlist,
      auth: true,
      data: {'productId': productId},
    );
  }

  /// DELETE /wishlist/{productId} – removes a product from the user's wishlist.
  Future<void> removeFromWishlist(String productId) async {
    await _client.delete(
      CustomerEndpoints.wishlistRemove(productId),
      auth: true,
    );
  }

  /// GET /wishlist/check/{productId} – checks if a product is in the user's wishlist.
  Future<bool> checkWishlist(String productId) async {
    final res = await _client.get(
      CustomerEndpoints.wishlistCheck(productId),
      auth: true,
    );
    final map = res.dataMap;
    return map['inWishlist'] == true || map['isWishlisted'] == true;
  }

  /// POST /wishlist/toggle/{productId} – toggles a product in the user's wishlist.
  /// Returns `inWishlist` (`true` when added, `false` when removed), or `null`
  /// if the server did not include the flag.
  Future<bool?> toggleWishlist(String productId) async {
    final res = await _client.post(
      CustomerEndpoints.wishlistToggle(productId),
      auth: true,
    );
    final map = res.dataMap;
    if (map['inWishlist'] is bool) {
      return map['inWishlist'] as bool;
    }
    return null;
  }

  // ── Visual styling ────────────────────────────────────────────────────────

  static const List<Color> _tileColors = [
    Color(0xFFE8F5E9),
    Color(0xFFFFF8E1),
    Color(0xFFE0F7FA),
    Color(0xFFFFF0F5),
    Color(0xFFE1F5FE),
    Color(0xFFF3E5F5),
    Color(0xFFFFF3E0),
    Color(0xFFE8EAF6),
  ];

  ({String icon, Color color}) _styleFor(String name, int index) {
    final color = _tileColors[index % _tileColors.length];
    return (icon: '', color: color);
  }
}
