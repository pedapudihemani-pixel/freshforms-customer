import 'package:equatable/equatable.dart';

class CouponModel extends Equatable {
  final String? id;
  final String code;
  final String title;
  final String description;
  final double? discountPercentage;
  final double? flatDiscount;
  final double minOrderAmount;
  final double maxDiscount;
  final bool isActive;

  /// Discount confirmed by POST /coupons/validate for the cart amount at the
  /// time of validation. When set, it takes precedence over local maths.
  final double? validatedDiscount;

  const CouponModel({
    this.id,
    required this.code,
    required this.title,
    required this.description,
    this.discountPercentage,
    this.flatDiscount,
    this.minOrderAmount = 199.0,
    this.maxDiscount = 100.0,
    this.isActive = true,
    this.validatedDiscount,
  });

  /// Parses a coupon record from GET /coupons?page=1&limit=20&sortOrder=DESC.
  factory CouponModel.fromJson(Map<String, dynamic> json) {
    double? n(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
    String s(dynamic v) => v == null ? '' : v.toString();

    final code = s(json['code']);
    final description = s(json['description']);
    final discountType = s(json['discountType']).toUpperCase();
    final discountValue = n(json['discountValue']) ?? 0;
    final minOrderAmount = n(json['minOrderAmount']) ?? 0;
    final maxDiscountAmount = n(json['maxDiscountAmount']) ?? discountValue;
    final isPercentage = discountType == 'PERCENTAGE';

    final title = s(json['title']).isNotEmpty
        ? s(json['title'])
        : (isPercentage
            ? '${discountValue.toInt()}% OFF${maxDiscountAmount > 0 ? ' up to ₹${maxDiscountAmount.toInt()}' : ''}'
            : 'FLAT ₹${discountValue.toInt()} OFF');

    return CouponModel(
      id: s(json['id']).isNotEmpty ? s(json['id']) : null,
      code: code,
      title: title,
      description: description.isNotEmpty
          ? description
          : (minOrderAmount > 0
              ? 'Valid on orders above ₹${minOrderAmount.toInt()}'
              : 'Apply at checkout'),
      discountPercentage: isPercentage ? discountValue : null,
      flatDiscount: isPercentage ? null : discountValue,
      minOrderAmount: minOrderAmount,
      maxDiscount: maxDiscountAmount > 0 ? maxDiscountAmount : discountValue,
      isActive: json['isActive'] != false,
    );
  }

  /// Builds a coupon from the POST /coupons/validate response, keeping the
  /// display fields of [base] (the coupon the user tapped).
  ///
  /// Response: `{ valid, code, discountType, discountValue, discountAmount,
  /// finalAmount, message }`. The server-calculated `discountAmount` is used
  /// as-is (the cart re-validates whenever its subtotal changes).
  factory CouponModel.fromValidation(
      Map<String, dynamic> json, CouponModel base) {
    double? n(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
    final coupon = json['coupon'] is Map
        ? Map<String, dynamic>.from(json['coupon'] as Map)
        : json;
    final discount = n(json['discountAmount']) ??
        n(json['discount']) ??
        n(coupon['discountAmount']) ??
        0;

    return CouponModel(
      id: (coupon['id'] ?? base.id)?.toString(),
      code: (coupon['code'] ?? base.code).toString(),
      title: base.title,
      description: (coupon['description'] ?? '').toString().isNotEmpty
          ? coupon['description'].toString()
          : base.description,
      discountPercentage: base.discountPercentage,
      flatDiscount: discount,
      // Eligibility is enforced by the server.
      minOrderAmount: n(coupon['minOrderAmount']) ?? base.minOrderAmount,
      maxDiscount: n(coupon['maxDiscountAmount']) ?? discount,
      isActive: base.isActive,
      validatedDiscount: discount,
    );
  }

  double calculateDiscount(double subtotal) {
    if (subtotal < minOrderAmount) return 0.0;
    if (validatedDiscount != null) {
      return validatedDiscount!;
    }
    if (flatDiscount != null) {
      return flatDiscount!;
    }
    if (discountPercentage != null) {
      final calculated = subtotal * (discountPercentage! / 100.0);
      return calculated > maxDiscount ? maxDiscount : calculated;
    }
    return 0.0;
  }

  @override
  List<Object?> get props => [
        id,
        code,
        title,
        description,
        discountPercentage,
        flatDiscount,
        minOrderAmount,
        maxDiscount,
        isActive,
        validatedDiscount,
      ];
}
