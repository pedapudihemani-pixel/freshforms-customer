import 'package:equatable/equatable.dart';

/// A user notification from GET /notifications.
class NotificationModel extends Equatable {
  final String id;
  final String title;
  final String body;

  /// e.g. PROMOTION, ORDER_UPDATE, PAYMENT, DELIVERY, SYSTEM
  final String type;
  final Map<String, dynamic> metadata;
  final bool isRead;
  final DateTime createdAt;

  const NotificationModel({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.metadata,
    required this.isRead,
    required this.createdAt,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    String s(dynamic v) => v == null ? '' : v.toString();
    return NotificationModel(
      id: s(json['id']),
      title: s(json['title']),
      body: s(json['body'] ?? json['message']),
      type: s(json['type']).toUpperCase(),
      metadata: json['metadata'] is Map
          ? Map<String, dynamic>.from(json['metadata'] as Map)
          : const {},
      isRead: json['isRead'] == true,
      createdAt:
          DateTime.tryParse(s(json['createdAt']))?.toLocal() ?? DateTime.now(),
    );
  }

  /// Order id referenced by order / delivery notifications, if any.
  String? get orderId {
    final v = metadata['orderId'] ?? metadata['orderNumber'];
    return v == null || v.toString().isEmpty ? null : v.toString();
  }

  /// Coupon code referenced by promotion notifications, if any.
  String? get discountCode {
    final v = metadata['discountCode'] ?? metadata['couponCode'];
    return v == null || v.toString().isEmpty ? null : v.toString();
  }

  NotificationModel copyWith({bool? isRead}) => NotificationModel(
        id: id,
        title: title,
        body: body,
        type: type,
        metadata: metadata,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
      );

  @override
  List<Object?> get props => [id, title, body, type, metadata, isRead, createdAt];
}

