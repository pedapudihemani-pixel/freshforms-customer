import '../../core/network/api_client.dart';
import '../../core/network/api_config.dart';
import '../models/chat_models.dart';

class ChatMessagesResult {
  final ChatRoomModel? room;
  final List<ChatMessageModel> items;
  final int unreadCount;

  const ChatMessagesResult({
    this.room,
    required this.items,
    required this.unreadCount,
  });
}

class ChatRepository {
  ChatRepository({ApiClient? client}) : _client = client ?? ApiClient.instance;

  final ApiClient _client;

  /// `GET /api/v1/chat/orders/:orderId/room`
  Future<ChatRoomModel?> getChatRoom(String orderId) async {
    try {
      final res = await _client.get(CustomerEndpoints.orderChatRoom(orderId));
      if (res.dataMap.isNotEmpty) {
        return ChatRoomModel.fromJson(res.dataMap);
      }
    } catch (_) {}
    return null;
  }

  /// `GET /api/v1/chat/orders/:orderId/messages?limit=100`
  Future<ChatMessagesResult> getMessages(
    String orderId, {
    int limit = 100,
  }) async {
    // Backend schema strictly validates limit between 1 and 100
    final safeLimit = limit.clamp(1, 100);
    final res = await _client.get(
      CustomerEndpoints.orderChatMessages(orderId),
      query: {'limit': safeLimit},
    );

    // Unpack data wrapper if present
    final dynamic rawData = res.dataMap['data'] ?? res.dataMap;
    final Map<String, dynamic> data =
        rawData is Map ? Map<String, dynamic>.from(rawData) : res.dataMap;

    ChatRoomModel? room;
    final dynamic roomRaw = data['room'] ?? res.dataMap['room'];
    if (roomRaw is Map) {
      try {
        room = ChatRoomModel.fromJson(
            Map<String, dynamic>.from(roomRaw));
      } catch (_) {}
    }

    final dynamic rawList = data['items'] ??
        data['messages'] ??
        data['list'] ??
        res.data;
    final List<ChatMessageModel> items = [];

    if (rawList is List) {
      for (final raw in rawList) {
        if (raw is Map) {
          try {
            items.add(ChatMessageModel.fromJson(
                Map<String, dynamic>.from(raw)));
          } catch (_) {}
        }
      }
    }

    final unread = int.tryParse(data['unreadCount']?.toString() ?? '0') ?? 0;

    return ChatMessagesResult(room: room, items: items, unreadCount: unread);
  }

  /// `POST /api/v1/chat/orders/:orderId/messages`
  Future<ChatMessageModel?> sendMessage({
    required String orderId,
    required String messageText,
    required String clientMessageId,
    String messageType = 'TEXT',
  }) async {
    final res = await _client.post(
      CustomerEndpoints.orderChatMessages(orderId),
      data: {
        'messageText': messageText.trim(),
        'messageType': messageType,
        'clientMessageId': clientMessageId,
      },
    );
    final dynamic raw =
        res.dataMap['message'] ?? res.dataMap['item'] ?? res.dataMap;
    if (raw is Map && raw.isNotEmpty) {
      return ChatMessageModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  /// `PATCH /api/v1/chat/orders/:orderId/read-all`
  Future<void> markAllRead(String orderId) async {
    try {
      await _client.patch(CustomerEndpoints.orderChatReadAll(orderId));
    } catch (_) {}
  }

  /// `PATCH /api/v1/chat/messages/:messageId/read`
  Future<void> markMessageRead(String messageId) async {
    try {
      await _client.patch(CustomerEndpoints.markChatMessageRead(messageId));
    } catch (_) {}
  }

  /// `PATCH /api/v1/chat/messages/:messageId` (or `/orders/:orderId/messages/:messageId`)
  Future<ChatMessageModel?> editMessage({
    required String messageId,
    String? orderId,
    required String newText,
  }) async {
    final endpoint = (orderId != null && orderId.isNotEmpty)
        ? ChatEndpoints.editOrderMessage(orderId, messageId)
        : ChatEndpoints.editMessage(messageId);

    final res = await _client.patch(
      endpoint,
      data: {'messageText': newText.trim()},
    );

    final dynamic rawData = res.dataMap['data'] ?? res.dataMap;
    if (rawData is Map) {
      return ChatMessageModel.fromJson(Map<String, dynamic>.from(rawData));
    }
    return null;
  }

  /// `DELETE /api/v1/chat/messages/:messageId` (or `/orders/:orderId/messages/:messageId`)
  Future<bool> deleteMessage({
    required String messageId,
    String? orderId,
  }) async {
    try {
      final endpoint = (orderId != null && orderId.isNotEmpty)
          ? ChatEndpoints.deleteOrderMessage(orderId, messageId)
          : ChatEndpoints.deleteMessage(messageId);
      final res = await _client.delete(endpoint);
      final dynamic raw = res.dataMap['data'] ?? res.dataMap;
      if (raw is Map && raw['deleted'] == false) return false;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// `DELETE /api/v1/chat/orders/:orderId/messages`
  Future<bool> clearMyMessages(String orderId) async {
    try {
      final res = await _client.delete(ChatEndpoints.clearOrderMessages(orderId));
      final dynamic raw = res.dataMap['data'] ?? res.dataMap;
      if (raw is Map && raw['cleared'] == false) return false;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// `GET /api/v1/chat/orders/:orderId/unread-count`
  Future<int> getUnreadCount(String orderId) async {
    try {
      final res = await _client.get(CustomerEndpoints.orderChatUnreadCount(orderId));
      final unread = res.dataMap['unreadCount'];
      if (unread is num) return unread.toInt();
      return int.tryParse(unread?.toString() ?? '0') ?? 0;
    } catch (_) {
      return 0;
    }
  }
}
