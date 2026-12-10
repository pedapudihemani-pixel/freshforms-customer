import 'package:equatable/equatable.dart';

class ProductModel extends Equatable {
  final String id;
  final String name;
  final String categoryId;
  final String subCategoryId;
  final String subcategory;
  final double price;
  final double originalPrice;
  final String unit; // e.g. "500 g", "1 kg", "1 pc"
  final String description;
  final String imageUrl;
  final List<String> imageUrls; // 3+ images for carousel
  final double rating;
  final int reviewCount;
  final bool inStock;
  final int stockCount;
  final bool isVeg;
  final bool isOrganic;
  final bool isBestseller;
  final String deliveryTime; // e.g. "10-15 mins"
  final Map<String, String> keyFeatures;
  final bool isWishlisted;

  final String sku;
  final String slug;
  final String categoryName;
  final bool isFeatured;
  final bool isBulkOnly;
  final bool isBulkPricing;
  final double bulkDiscountPercentage;

  const ProductModel({
    required this.id,
    required this.name,
    required this.categoryId,
    this.subCategoryId = '',
    required this.subcategory,
    required this.price,
    required this.originalPrice,
    required this.unit,
    required this.description,
    required this.imageUrl,
    this.imageUrls = const [],
    this.rating = 0.0,
    this.reviewCount = 0,
    this.inStock = true,
    this.stockCount = 0,
    this.isVeg = true,
    this.isOrganic = false,
    this.isBestseller = false,
    this.deliveryTime = '',
    this.keyFeatures = const {},
    this.isWishlisted = false,
    this.sku = '',
    this.slug = '',
    this.categoryName = '',
    this.isFeatured = false,
    this.isBulkOnly = false,
    this.isBulkPricing = false,
    this.bulkDiscountPercentage = 0.0,
  });

  /// Parses a product from GET /products and GET /products/{id}.
  ///
  /// [categoryId] / [subCategoryId] / [subcategory] may be overridden by the
  /// caller when the product belongs to a child category (the parent becomes
  /// the category and the child's ID/name the subcategory).
  factory ProductModel.fromJson(
    Map<String, dynamic> json, {
    String? categoryId,
    String? subCategoryId,
    String subcategory = '',
  }) {
    double toDouble(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
    int toInt(dynamic v) =>
        v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
    String str(dynamic v) => v == null ? '' : v.toString();

    // Images: supports both object maps ({ url, isPrimary, displayOrder })
    // from GET /products and plain URL strings from GET /search.
    bool isValidHttpUrl(String u) =>
        u.startsWith('http://') || u.startsWith('https://');
    final images = <String>[];
    if (json['images'] is List) {
      final rawList = json['images'] as List;
      final mapImages = rawList.whereType<Map>().toList();
      if (mapImages.isNotEmpty) {
        mapImages.sort((a, b) {
          final ap = a['isPrimary'] == true ? 0 : 1;
          final bp = b['isPrimary'] == true ? 0 : 1;
          if (ap != bp) return ap - bp;
          return toInt(a['displayOrder']).compareTo(toInt(b['displayOrder']));
        });
        images.addAll(
          mapImages
              .map((m) => str(m['url'] ?? m['imageUrl']).trim())
              .where(isValidHttpUrl),
        );
      }
      for (final item in rawList) {
        if (item is String && isValidHttpUrl(item.trim())) {
          images.add(item.trim());
        }
      }
    }
    final fallbackUrl = str(json['imageUrl']).trim();
    final primary = images.isNotEmpty
        ? images.first
        : (isValidHttpUrl(fallbackUrl) ? fallbackUrl : '');

    final sku = str(json['sku']);
    final bool isBulk = json['isBulkOnly'] == true ||
        json['isBulkPricing'] == true ||
        str(json['pricingType']) == 'BUSINESS_BULK' ||
        sku.toUpperCase().startsWith('BULK-');
    final double bulkDiscount = toDouble(json['bulkDiscountPercentage']);
    final double rawBulkPrice =
        toDouble(json['bulkUnitPrice'] ?? json['bulkPrice']);
    final double price = (isBulk && rawBulkPrice > 0)
        ? rawBulkPrice
        : toDouble(json['price'] ?? json['unitPrice']);
    final double rawRetail =
        toDouble(json['retailPrice'] ?? json['mrp'] ?? json['originalPrice']);
    final double mrp = rawRetail > 0 ? rawRetail : price;

    // "1 litre", "500 g", "1 loaf", "pack of 6", "10 kg Box"
    final rawUnitLabel = str(json['unitLabel']);
    final unitValue = toDouble(json['unitValue']);
    final unitName = str(json['unit']);
    final unitValueText = unitValue == 0
        ? ''
        : (unitValue == unitValue.roundToDouble()
            ? unitValue.toInt().toString()
            : unitValue.toString());
    final unit = rawUnitLabel.isNotEmpty
        ? rawUnitLabel
        : ((unitValueText.isNotEmpty &&
                !unitName.toLowerCase().contains(unitValueText.toLowerCase()))
            ? [unitValueText, unitName].where((s) => s.isNotEmpty).join(' ')
            : (unitName.isNotEmpty ? unitName : unitValueText));

    final stock = toInt(json['stock']);
    final name = str(json['name']);
    final description = str(json['description']);
    final categoryName = str(json['categoryName'] ??
        (json['category'] is Map ? json['category']['name'] : null));
    final isFeatured = json['isFeatured'] == true;
    final searchable = '$name $description $categoryName'.toLowerCase();
    final resolvedId =
        str(json['id']).isNotEmpty ? str(json['id']) : str(json['productId']);
    final resolvedSubCatId = subCategoryId ??
        str(json['subCategoryId'] ??
            json['subcategoryId'] ??
            (json['subCategory'] is Map ? json['subCategory']['id'] : null) ??
            (json['subcategory'] is Map ? json['subcategory']['id'] : null));
    final resolvedSubCatName = subcategory.isNotEmpty
        ? subcategory
        : str(json['subCategoryName'] ??
            json['subcategoryName'] ??
            (json['subCategory'] is Map ? json['subCategory']['name'] : null) ??
            (json['subcategory'] is Map ? json['subcategory']['name'] : null));

    return ProductModel(
      id: resolvedId,
      name: name,
      categoryId: categoryId ?? str(json['categoryId']),
      subCategoryId: resolvedSubCatId,
      subcategory: resolvedSubCatName,
      price: price,
      originalPrice: mrp > 0 ? mrp : price,
      unit: unit,
      description: description,
      imageUrl: primary,
      imageUrls: images,
      rating: toDouble(json['rating'] ?? json['averageRating']),
      reviewCount: toInt(json['reviewCount'] ?? json['reviewsCount']),
      inStock:
          json['isActive'] != false && json['inStock'] != false && stock > 0,
      stockCount: stock,
      isOrganic: '$name $description'.toLowerCase().contains('organic'),
      // No veg flag in the API – infer non-veg from common keywords.
      isVeg: !RegExp(
              r'\b(chicken|mutton|meat|fish|seafood|prawns?|shrimps?|crab|lamb|pork|beef|eggs?)\b')
          .hasMatch(searchable),
      isBestseller: isFeatured,
      deliveryTime: str(json['deliveryTime']),
      isWishlisted:
          json['isWishlisted'] == true || json['wishlistId'] != null,
      keyFeatures: {
        if (categoryName.isNotEmpty) 'Category': categoryName,
        if (resolvedSubCatName.isNotEmpty && resolvedSubCatName != categoryName)
          'Subcategory': resolvedSubCatName,
        if (unit.isNotEmpty) 'Unit': unit,
        if (sku.isNotEmpty) 'SKU': sku,
      },
      sku: sku,
      slug: str(json['slug']),
      categoryName: categoryName,
      isFeatured: isFeatured,
      isBulkOnly: isBulk,
      isBulkPricing: isBulk,
      bulkDiscountPercentage: bulkDiscount,
    );
  }

  int get discountPercentage {
    if (originalPrice <= price) return 0;
    return (((originalPrice - price) / originalPrice) * 100).round();
  }

  /// Returns imageUrls if populated, otherwise wraps imageUrl in a list
  List<String> get allImages =>
      imageUrls.isNotEmpty ? imageUrls : [imageUrl];

  ProductModel copyWith({
    String? id,
    String? name,
    String? categoryId,
    String? subCategoryId,
    String? subcategory,
    double? price,
    double? originalPrice,
    String? unit,
    String? description,
    String? imageUrl,
    List<String>? imageUrls,
    double? rating,
    int? reviewCount,
    bool? inStock,
    int? stockCount,
    bool? isVeg,
    bool? isOrganic,
    bool? isBestseller,
    String? deliveryTime,
    Map<String, String>? keyFeatures,
    bool? isWishlisted,
    bool? isBulkOnly,
    bool? isBulkPricing,
    double? bulkDiscountPercentage,
  }) {
    return ProductModel(
      id: id ?? this.id,
      name: name ?? this.name,
      categoryId: categoryId ?? this.categoryId,
      subCategoryId: subCategoryId ?? this.subCategoryId,
      subcategory: subcategory ?? this.subcategory,
      price: price ?? this.price,
      originalPrice: originalPrice ?? this.originalPrice,
      unit: unit ?? this.unit,
      description: description ?? this.description,
      imageUrl: imageUrl ?? this.imageUrl,
      imageUrls: imageUrls ?? this.imageUrls,
      rating: rating ?? this.rating,
      reviewCount: reviewCount ?? this.reviewCount,
      inStock: inStock ?? this.inStock,
      stockCount: stockCount ?? this.stockCount,
      isVeg: isVeg ?? this.isVeg,
      isOrganic: isOrganic ?? this.isOrganic,
      isBestseller: isBestseller ?? this.isBestseller,
      deliveryTime: deliveryTime ?? this.deliveryTime,
      keyFeatures: keyFeatures ?? this.keyFeatures,
      isWishlisted: isWishlisted ?? this.isWishlisted,
      sku: sku,
      slug: slug,
      categoryName: categoryName,
      isFeatured: isFeatured,
      isBulkOnly: isBulkOnly ?? this.isBulkOnly,
      isBulkPricing: isBulkPricing ?? this.isBulkPricing,
      bulkDiscountPercentage:
          bulkDiscountPercentage ?? this.bulkDiscountPercentage,
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        categoryId,
        subCategoryId,
        subcategory,
        price,
        originalPrice,
        unit,
        description,
        imageUrl,
        imageUrls,
        rating,
        reviewCount,
        inStock,
        stockCount,
        isVeg,
        isOrganic,
        isBestseller,
        deliveryTime,
        keyFeatures,
        isWishlisted,
        sku,
        slug,
        categoryName,
        isFeatured,
        isBulkOnly,
        isBulkPricing,
        bulkDiscountPercentage,
      ];
}
