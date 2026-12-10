import 'package:flutter/material.dart';
import 'package:equatable/equatable.dart';

class CategoryModel extends Equatable {
  final String id;
  final String name;
  final String imageUrl;
  final String icon;
  final int itemCount;
  final List<String> subcategories;
  final List<CategoryModel> children;
  final Color backgroundColor;
  final String? discountBadge;

  final String slug;
  final String description;
  final String? parentId;
  final int displayOrder;
  final bool isActive;

  const CategoryModel({
    required this.id,
    required this.name,
    required this.imageUrl,
    this.icon = '',
    this.itemCount = 0,
    this.subcategories = const [],
    this.children = const [],
    this.backgroundColor = const Color(0xFFF3E8FF),
    this.discountBadge,
    this.slug = '',
    this.description = '',
    this.parentId,
    this.displayOrder = 0,
    this.isActive = true,
  });

  /// Parses a category from `GET /categories`, `GET /categories/{id}/subcategories`,
  /// and `GET /subcategories/{id}`.
  factory CategoryModel.fromJson(
    Map<String, dynamic> json, {
    String icon = '',
    Color backgroundColor = const Color(0xFFF3E8FF),
  }) {
    final dynamic rawKids =
        json['children'] ?? json['subcategories'] ?? json['subCategories'];
    final childrenRaw = rawKids is List
        ? rawKids
            .whereType<Map>()
            .map((c) => Map<String, dynamic>.from(c))
            .where((c) => c['isActive'] != false)
            .toList()
        : <Map<String, dynamic>>[];
    childrenRaw.sort((a, b) {
      final ao = a['displayOrder'] is num
          ? (a['displayOrder'] as num).toInt()
          : (int.tryParse('${a['displayOrder'] ?? ''}') ?? 0);
      final bo = b['displayOrder'] is num
          ? (b['displayOrder'] as num).toInt()
          : (int.tryParse('${b['displayOrder'] ?? ''}') ?? 0);
      return ao.compareTo(bo);
    });
    final childModels = childrenRaw
        .map((c) => CategoryModel.fromJson(
              c,
              backgroundColor: backgroundColor,
            ))
        .where((c) => c.name.isNotEmpty)
        .toList();
    final childrenNames = childModels.map((c) => c.name).toList();
    final order = json['displayOrder'];
    final rawParent = json['parentId'] ??
        json['categoryId'] ??
        (json['category'] is Map ? json['category']['id'] : null);

    return CategoryModel(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      imageUrl: (json['imageUrl'] ?? '').toString(),
      icon: (json['icon'] ?? icon).toString(),
      backgroundColor: backgroundColor,
      subcategories: childrenNames,
      children: childModels,
      slug: (json['slug'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      parentId: rawParent?.toString(),
      displayOrder:
          order is num ? order.toInt() : int.tryParse('${order ?? ''}') ?? 0,
      isActive: json['isActive'] != false,
    );
  }

  CategoryModel copyWith({
    String? name,
    String? imageUrl,
    String? icon,
    int? itemCount,
    List<String>? subcategories,
    List<CategoryModel>? children,
    Color? backgroundColor,
    String? discountBadge,
    String? description,
  }) {
    return CategoryModel(
      id: id,
      name: name ?? this.name,
      imageUrl: imageUrl ?? this.imageUrl,
      icon: icon ?? this.icon,
      itemCount: itemCount ?? this.itemCount,
      subcategories: subcategories ?? this.subcategories,
      children: children ?? this.children,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      discountBadge: discountBadge ?? this.discountBadge,
      slug: slug,
      description: description ?? this.description,
      parentId: parentId,
      displayOrder: displayOrder,
      isActive: isActive,
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        imageUrl,
        icon,
        itemCount,
        subcategories,
        children,
        backgroundColor,
        discountBadge,
        slug,
        description,
        parentId,
        displayOrder,
        isActive,
      ];
}
