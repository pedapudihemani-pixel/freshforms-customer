import 'package:equatable/equatable.dart';

class BannerModel extends Equatable {
  final String id;
  final String title;
  final String subtitle;
  final String discountText;
  final String buttonText;
  final String imageUrl;
  final String categoryTarget;
  final String subcategoryTarget;
  final int gradientColor1;
  final int gradientColor2;

  // ── Fields populated from GET /banners ────────────────────────────────────
  final String linkType;
  final String linkValue;
  final String position;
  final int displayOrder;
  final bool isActive;
  final DateTime? startDate;
  final DateTime? endDate;

  const BannerModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.discountText,
    required this.buttonText,
    required this.imageUrl,
    required this.categoryTarget,
    this.subcategoryTarget = 'All',
    required this.gradientColor1,
    required this.gradientColor2,
    this.linkType = 'CATEGORY',
    this.linkValue = '',
    this.position = 'HOME_HERO_TOP',
    this.displayOrder = 0,
    this.isActive = true,
    this.startDate,
    this.endDate,
  });

  static const List<(int, int)> _defaultGradients = [
    (0xFF0C831F, 0xFF14532D),
    (0xFFE65100, 0xFFBF360C),
    (0xFF0D47A1, 0xFF1565C0),
  ];

  static const List<String> _defaultButtons = [
    'Shop Now',
    'Explore',
    'Grab Now',
  ];

  /// Parses a banner object from `GET /api/v1/banners`.
  factory BannerModel.fromJson(
    Map<String, dynamic> json, {
    int index = 0,
  }) {
    final title = (json['title'] ?? '').toString();
    final description =
        (json['description'] ?? json['subtitle'] ?? '').toString();
    final linkType = (json['linkType'] ?? 'CATEGORY').toString().toUpperCase();
    final linkValue = (json['linkValue'] ?? '').toString();
    final orderRaw = json['displayOrder'];
    final displayOrder = orderRaw is num
        ? orderRaw.toInt()
        : (int.tryParse('${orderRaw ?? ''}') ?? (index + 1));

    final paletteIndex =
        ((displayOrder > 0 ? displayOrder - 1 : index) % _defaultGradients.length)
            .abs();
    final (c1, c2) = _defaultGradients[paletteIndex];
    final buttonText = (json['buttonText'] ?? '').toString().trim().isNotEmpty
        ? json['buttonText'].toString().trim()
        : _defaultButtons[paletteIndex % _defaultButtons.length];

    final explicitDiscount = (json['discountText'] ?? '').toString().trim();
    final discountText = explicitDiscount.isNotEmpty
        ? explicitDiscount
        : _extractDiscountBadge(
            title: title,
            description: description,
            linkType: linkType,
            linkValue: linkValue,
          );

    return BannerModel(
      id: (json['id'] ?? '').toString(),
      title: title,
      subtitle: description,
      discountText: discountText,
      buttonText: buttonText,
      imageUrl: (json['imageUrl'] ?? '').toString(),
      categoryTarget:
          linkType == 'CATEGORY' && linkValue.isNotEmpty ? linkValue : 'all',
      gradientColor1: c1,
      gradientColor2: c2,
      linkType: linkType,
      linkValue: linkValue,
      position: (json['position'] ?? 'HOME_HERO_TOP').toString(),
      displayOrder: displayOrder,
      isActive: json['isActive'] != false,
      startDate: json['startDate'] != null
          ? DateTime.tryParse(json['startDate'].toString())
          : null,
      endDate: json['endDate'] != null
          ? DateTime.tryParse(json['endDate'].toString())
          : null,
    );
  }

  static String _extractDiscountBadge({
    required String title,
    required String description,
    required String linkType,
    required String linkValue,
  }) {
    final combined = '$title $description';
    final flatOrUpTo = RegExp(
      r'((?:flat|up\s*to)\s*₹?\s*\d+\s*%?\s*off)',
      caseSensitive: false,
    ).firstMatch(combined);
    if (flatOrUpTo != null) {
      return flatOrUpTo.group(1)!.replaceAll(RegExp(r'\s+'), ' ').toUpperCase();
    }

    final percentOrRupeeOff = RegExp(
      r'(₹?\s*\d+\s*%?\s*off)',
      caseSensitive: false,
    ).firstMatch(combined);
    if (percentOrRupeeOff != null) {
      return percentOrRupeeOff
          .group(1)!
          .replaceAll(RegExp(r'\s+'), ' ')
          .toUpperCase();
    }

    if (linkType == 'COUPON' && linkValue.isNotEmpty) {
      return 'CODE: ${linkValue.toUpperCase()}';
    }

    return 'FRESH DEALS';
  }

  BannerModel copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? discountText,
    String? buttonText,
    String? imageUrl,
    String? categoryTarget,
    String? subcategoryTarget,
    int? gradientColor1,
    int? gradientColor2,
    String? linkType,
    String? linkValue,
    String? position,
    int? displayOrder,
    bool? isActive,
    DateTime? startDate,
    DateTime? endDate,
  }) {
    return BannerModel(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      discountText: discountText ?? this.discountText,
      buttonText: buttonText ?? this.buttonText,
      imageUrl: imageUrl ?? this.imageUrl,
      categoryTarget: categoryTarget ?? this.categoryTarget,
      subcategoryTarget: subcategoryTarget ?? this.subcategoryTarget,
      gradientColor1: gradientColor1 ?? this.gradientColor1,
      gradientColor2: gradientColor2 ?? this.gradientColor2,
      linkType: linkType ?? this.linkType,
      linkValue: linkValue ?? this.linkValue,
      position: position ?? this.position,
      displayOrder: displayOrder ?? this.displayOrder,
      isActive: isActive ?? this.isActive,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
    );
  }

  @override
  List<Object?> get props => [
        id,
        title,
        subtitle,
        discountText,
        buttonText,
        imageUrl,
        categoryTarget,
        subcategoryTarget,
        gradientColor1,
        gradientColor2,
        linkType,
        linkValue,
        position,
        displayOrder,
        isActive,
        startDate,
        endDate,
      ];
}
