import 'package:equatable/equatable.dart';

class ChatRoomModel extends Equatable {
  final int? id;
  final int orderId;
  final String orderNumber;
  final String orderStatus;
  final String? status; // 'ACTIVE', 'READ_ONLY', 'CLOSED'
  final bool isAvailable;
  final bool canSendMessages;
  final int unreadCount;
  final String? reason;
  final String customerName;
  final String customerPhone;
  final String? customerProfileImage;
  final String deliveryPartnerName;
  final String deliveryPartnerPhone;
  final String? deliveryPartnerProfileImage;
  final String? deliveryPartnerVehicle;
  final String? lastMessageText;
  final DateTime? lastMessageAt;

  const ChatRoomModel({
    required this.id,
    required this.orderId,
    required this.orderNumber,
    required this.orderStatus,
    this.status,
    required this.isAvailable,
    required this.canSendMessages,
    required this.unreadCount,
    this.reason,
    required this.customerName,
    required this.customerPhone,
    this.customerProfileImage,
    required this.deliveryPartnerName,
    required this.deliveryPartnerPhone,
    this.deliveryPartnerProfileImage,
    this.deliveryPartnerVehicle,
    this.lastMessageText,
    this.lastMessageAt,
  });

  factory ChatRoomModel.fromJson(Map<String, dynamic> json) {
    return ChatRoomModel(
      id: json['chatRoomId'] is int
          ? json['chatRoomId'] as int
          : (json['id'] is int
              ? json['id'] as int
              : int.tryParse('${json['chatRoomId'] ?? json['id'] ?? ''}')),
      orderId: int.tryParse(json['orderId']?.toString() ?? '0') ?? 0,
      orderNumber: json['orderNumber']?.toString() ?? '',
      orderStatus: json['orderStatus']?.toString() ?? '',
      status: json['status']?.toString(),
      isAvailable: json['isAvailable'] == true,
      canSendMessages: json['canSendMessages'] == true,
      unreadCount: int.tryParse(json['unreadCount']?.toString() ?? '0') ?? 0,
      reason: json['reason']?.toString(),
      customerName: json['customerName']?.toString() ?? 'Customer',
      customerPhone: json['customerPhone']?.toString() ?? '',
      customerProfileImage: json['customerProfileImage']?.toString(),
      deliveryPartnerName:
          json['deliveryPartnerName']?.toString() ?? 'Delivery Partner',
      deliveryPartnerPhone: json['deliveryPartnerPhone']?.toString() ?? '',
      deliveryPartnerProfileImage:
          json['deliveryPartnerProfileImage']?.toString(),
      deliveryPartnerVehicle: json['deliveryPartnerVehicle']?.toString(),
      lastMessageText: json['lastMessageText']?.toString(),
      lastMessageAt: json['lastMessageAt'] != null
          ? DateTime.tryParse(json['lastMessageAt'].toString())
          : null,
    );
  }

  ChatRoomModel copyWith({
    int? id,
    int? orderId,
    String? orderNumber,
    String? orderStatus,
    String? status,
    bool? isAvailable,
    bool? canSendMessages,
    int? unreadCount,
    String? reason,
    String? customerName,
    String? customerPhone,
    String? customerProfileImage,
    String? deliveryPartnerName,
    String? deliveryPartnerPhone,
    String? deliveryPartnerProfileImage,
    String? deliveryPartnerVehicle,
    String? lastMessageText,
    DateTime? lastMessageAt,
  }) {
    return ChatRoomModel(
      id: id ?? this.id,
      orderId: orderId ?? this.orderId,
      orderNumber: orderNumber ?? this.orderNumber,
      orderStatus: orderStatus ?? this.orderStatus,
      status: status ?? this.status,
      isAvailable: isAvailable ?? this.isAvailable,
      canSendMessages: canSendMessages ?? this.canSendMessages,
      unreadCount: unreadCount ?? this.unreadCount,
      reason: reason ?? this.reason,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      customerProfileImage: customerProfileImage ?? this.customerProfileImage,
      deliveryPartnerName: deliveryPartnerName ?? this.deliveryPartnerName,
      deliveryPartnerPhone: deliveryPartnerPhone ?? this.deliveryPartnerPhone,
      deliveryPartnerProfileImage:
          deliveryPartnerProfileImage ?? this.deliveryPartnerProfileImage,
      deliveryPartnerVehicle:
          deliveryPartnerVehicle ?? this.deliveryPartnerVehicle,
      lastMessageText: lastMessageText ?? this.lastMessageText,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
    );
  }

  String? get deliveryPersonnelName => deliveryPartnerName;
  String? get deliveryPersonnelPhone => deliveryPartnerPhone;
  String? get deliveryPersonnelProfileImage => deliveryPartnerProfileImage;
  String? get deliveryPersonnelVehicle => deliveryPartnerVehicle;

  @override
  List<Object?> get props => [
        id,
        orderId,
        orderNumber,
        orderStatus,
        status,
        isAvailable,
        canSendMessages,
        unreadCount,
        reason,
        customerName,
        customerPhone,
        customerProfileImage,
        deliveryPartnerName,
        deliveryPartnerPhone,
        deliveryPartnerProfileImage,
        deliveryPartnerVehicle,
        lastMessageText,
        lastMessageAt,
      ];
}

class ChatMessageModel extends Equatable {
  final int id;
  final int chatRoomId;
  final int orderId;
  final int senderId;
  final String senderType; // 'CUSTOMER' | 'DELIVERY_PARTNER' | 'SYSTEM'
  final String senderName;
  final String? senderProfileImage;
  final String messageText;
  final String messageType; // 'TEXT' | 'IMAGE' | 'SYSTEM'
  final String? clientMessageId;
  final bool isRead;
  final DateTime? readAt;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final bool isPending;
  final bool isFailed;

  const ChatMessageModel({
    required this.id,
    required this.chatRoomId,
    required this.orderId,
    required this.senderId,
    required this.senderType,
    required this.senderName,
    this.senderProfileImage,
    required this.messageText,
    required this.messageType,
    this.clientMessageId,
    required this.isRead,
    this.readAt,
    required this.createdAt,
    this.updatedAt,
    this.isPending = false,
    this.isFailed = false,
  });

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    return ChatMessageModel(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      chatRoomId: int.tryParse(json['chatRoomId']?.toString() ?? '0') ?? 0,
      orderId: int.tryParse(json['orderId']?.toString() ?? '0') ?? 0,
      senderId: int.tryParse(json['senderId']?.toString() ?? '0') ?? 0,
      senderType: json['senderType']?.toString() ?? 'CUSTOMER',
      senderName: json['senderName']?.toString() ?? '',
      senderProfileImage: json['senderProfileImage']?.toString(),
      messageText: json['messageText']?.toString() ?? '',
      messageType: json['messageType']?.toString() ?? 'TEXT',
      clientMessageId: json['clientMessageId']?.toString(),
      isRead: json['isRead'] == true,
      readAt: json['readAt'] != null
          ? DateTime.tryParse(json['readAt'].toString())
          : null,
      createdAt: json['createdAt'] != null
          ? (DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now())
          : DateTime.now(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
      isPending: false,
      isFailed: false,
    );
  }

  ChatMessageModel copyWith({
    int? id,
    int? chatRoomId,
    int? orderId,
    int? senderId,
    String? senderType,
    String? senderName,
    String? senderProfileImage,
    String? messageText,
    String? messageType,
    String? clientMessageId,
    bool? isRead,
    DateTime? readAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isPending,
    bool? isFailed,
  }) {
    return ChatMessageModel(
      id: id ?? this.id,
      chatRoomId: chatRoomId ?? this.chatRoomId,
      orderId: orderId ?? this.orderId,
      senderId: senderId ?? this.senderId,
      senderType: senderType ?? this.senderType,
      senderName: senderName ?? this.senderName,
      senderProfileImage: senderProfileImage ?? this.senderProfileImage,
      messageText: messageText ?? this.messageText,
      messageType: messageType ?? this.messageType,
      clientMessageId: clientMessageId ?? this.clientMessageId,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isPending: isPending ?? this.isPending,
      isFailed: isFailed ?? this.isFailed,
    );
  }

  bool get isCustomer => senderType.toUpperCase() == 'CUSTOMER';
  bool get isDeliveryPartner =>
      senderType.toUpperCase() == 'DELIVERY_PARTNER' ||
      senderType.toUpperCase() == 'DRIVER';
  bool get isSystem =>
      senderType.toUpperCase() == 'SYSTEM' ||
      messageType.toUpperCase() == 'SYSTEM';

  @override
  List<Object?> get props => [
        id,
        chatRoomId,
        orderId,
        senderId,
        senderType,
        senderName,
        senderProfileImage,
        messageText,
        messageType,
        clientMessageId,
        isRead,
        readAt,
        createdAt,
        updatedAt,
      ];
}
