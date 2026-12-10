import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../../core/network/api_config.dart';
import '../../../../core/network/token_storage.dart';
import '../../../../data/models/chat_models.dart';
import '../../../../data/repositories/chat_repository.dart';

class OrderChatController extends ChangeNotifier {
  final String orderId;
  final String currentUserRole; // 'CUSTOMER'
  final ChatRepository _repository;

  ChatRoomModel? room;
  final List<ChatMessageModel> messages = [];
  bool isLoading = true;
  bool isPeerTyping = false;
  String? errorMessage;

  WebSocket? _ws;
  Timer? _reconnectTimer;
  Timer? _pollTimer;
  bool _isDisposed = false;
  bool _isScreenVisible = true;

  OrderChatController({
    required this.orderId,
    this.currentUserRole = 'CUSTOMER',
    ChatRepository? repository,
  }) : _repository = repository ?? ChatRepository();

  /// Initialize chat: load history from MySQL via REST, mark unread as read, and connect WebSocket / polling.
  Future<void> initialize() async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    await loadMessagesFromApi();
    room ??= await _repository.getChatRoom(orderId);

    if (room?.isAvailable != false) {
      unawaited(markAllAsRead());
      if (kIsWeb) {
        _startWebPolling();
      } else {
        await connectWebSocket();
      }
    }

    isLoading = false;
    notifyListeners();
  }

  /// Fetch chat room status and complete message history from MySQL.
  Future<void> loadMessagesFromApi({bool silent = false}) async {
    try {
      final result = await _repository.getMessages(orderId, limit: 100);
      if (result.room != null) {
        room = result.room;
      }
      for (final item in result.items) {
        _upsertMessage(item);
      }
      errorMessage = null;
    } catch (e) {
      if (!silent) {
        errorMessage = 'Failed to load chat history. Tap to retry.';
      }
    }
    if (!_isDisposed && !silent) notifyListeners();
  }

  void _startWebPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!_isDisposed && _isScreenVisible) {
        loadMessagesFromApi(silent: true);
      }
    });
  }

  /// Connect to NestJS Real-Time WebSocket Gateway with JWT authentication (Mobile/Desktop).
  Future<void> connectWebSocket() async {
    if (kIsWeb) return;
    if (_isDisposed || !_isScreenVisible) return;
    await disconnectWebSocket();

    try {
      final tokens = await TokenStorage.instance.readTokens();
      final accessToken = tokens?.accessToken ?? '';
      if (accessToken.isEmpty) return;

      final wsUri = Uri.parse(
        '${ApiConfig.wsChatUrl}?token=${Uri.encodeComponent(accessToken)}&orderId=${Uri.encodeComponent(orderId)}',
      );

      _ws = await WebSocket.connect(
        wsUri.toString(),
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      _sendWsEvent('join_chat', {'orderId': orderId, 'markRead': true});

      _ws!.listen(
        (dynamic rawFrame) {
          if (_isDisposed) return;
          try {
            final decoded =
                jsonDecode(rawFrame.toString()) as Map<String, dynamic>;
            final event = decoded['event']?.toString();
            final data = decoded['data'];

            if (event == 'joined_chat' && data is Map<String, dynamic>) {
              room = ChatRoomModel.fromJson(data);
              notifyListeners();
            } else if (event == 'new_message' &&
                data is Map<String, dynamic>) {
              final incoming = ChatMessageModel.fromJson(data);
              _upsertMessage(incoming);

              if (incoming.senderType != currentUserRole && _isScreenVisible) {
                markMessageAsRead(incoming.id);
              }
              notifyListeners();
            } else if (event == 'message_read' &&
                data is Map<String, dynamic>) {
              final msgId =
                  int.tryParse(data['messageId']?.toString() ?? '0') ?? 0;
              final readAt = data['readAt'] != null
                  ? DateTime.tryParse(data['readAt'].toString())
                  : DateTime.now();
              final idx = messages.indexWhere((m) => m.id == msgId);
              if (idx != -1) {
                messages[idx] =
                    messages[idx].copyWith(isRead: true, readAt: readAt);
                notifyListeners();
              }
            } else if (event == 'messages_read_all' &&
                data is Map<String, dynamic>) {
              final readAt = data['readAt'] != null
                  ? DateTime.tryParse(data['readAt'].toString())
                  : DateTime.now();
              for (int i = 0; i < messages.length; i++) {
                if (!messages[i].isRead) {
                  messages[i] =
                      messages[i].copyWith(isRead: true, readAt: readAt);
                }
              }
              notifyListeners();
            } else if (event == 'message_updated' &&
                data is Map<String, dynamic>) {
              final updated = ChatMessageModel.fromJson(data);
              _upsertMessage(updated);
              notifyListeners();
            } else if (event == 'message_deleted' &&
                data is Map<String, dynamic>) {
              final deletedId =
                  int.tryParse(data['messageId']?.toString() ?? '0') ?? 0;
              if (deletedId > 0) {
                messages.removeWhere((m) => m.id == deletedId);
                notifyListeners();
              }
            } else if (event == 'room_status_changed') {
              loadMessagesFromApi();
            } else if (event == 'user_typing' &&
                data is Map<String, dynamic>) {
              isPeerTyping = data['isTyping'] == true;
              notifyListeners();
            }
          } catch (_) {}
        },
        onDone: _scheduleReconnect,
        onError: (_) => _scheduleReconnect(),
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _sendWsEvent(String event, Map<String, dynamic> data) {
    if (!kIsWeb && _ws != null && _ws!.readyState == WebSocket.open) {
      _ws!.add(jsonEncode({'event': event, 'data': data}));
    }
  }

  void _scheduleReconnect() {
    if (kIsWeb || _isDisposed || !_isScreenVisible) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      if (!_isDisposed && _isScreenVisible) {
        connectWebSocket();
      }
    });
  }

  Future<void> disconnectWebSocket() async {
    _reconnectTimer?.cancel();
    _pollTimer?.cancel();
    if (!kIsWeb && _ws != null) {
      try {
        _sendWsEvent('leave_chat', {
          'orderId': orderId,
          'chatRoomId': room?.id,
        });
        await _ws!.close();
      } catch (_) {}
      _ws = null;
    }
  }

  /// Optimistically send a new text message.
  /// Instantly renders in chat, sends to server, and updates status in-place.
  Future<bool> sendMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || room?.canSendMessages == false) {
      return false;
    }

    final clientMessageId =
        'msg-${DateTime.now().microsecondsSinceEpoch}-$currentUserRole';

    // 1. Optimistic message insertion
    final pendingMsg = ChatMessageModel(
      id: -DateTime.now().millisecondsSinceEpoch,
      chatRoomId: room?.id ?? 0,
      orderId: int.tryParse(orderId) ?? 0,
      senderId: 0,
      senderType: currentUserRole,
      senderName: 'You',
      messageText: trimmed,
      messageType: 'TEXT',
      clientMessageId: clientMessageId,
      isRead: false,
      createdAt: DateTime.now(),
      isPending: true,
      isFailed: false,
    );

    _upsertMessage(pendingMsg);
    notifyListeners();

    // 2. Also emit over WebSocket if connected
    _sendWsEvent('send_message', {
      'orderId': orderId,
      'chatRoomId': room?.id,
      'messageText': trimmed,
      'clientMessageId': clientMessageId,
    });

    // 3. Persist via REST in background
    try {
      final saved = await _repository.sendMessage(
        orderId: orderId,
        messageText: trimmed,
        clientMessageId: clientMessageId,
      );

      if (saved != null) {
        _upsertMessage(saved.copyWith(isPending: false, isFailed: false));
        notifyListeners();
        return true;
      } else {
        _markMessageFailed(clientMessageId);
      }
    } catch (_) {
      _markMessageFailed(clientMessageId);
    }

    return false;
  }

  /// Retry sending a failed message
  Future<void> retryMessage(ChatMessageModel msg) async {
    final clientMsgId = msg.clientMessageId;
    if (clientMsgId == null) return;

    final idx = messages.indexWhere((m) => m.clientMessageId == clientMsgId);
    if (idx != -1) {
      messages[idx] = messages[idx].copyWith(isPending: true, isFailed: false);
      notifyListeners();
    }

    try {
      final saved = await _repository.sendMessage(
        orderId: orderId,
        messageText: msg.messageText,
        clientMessageId: clientMsgId,
      );
      if (saved != null) {
        _upsertMessage(saved.copyWith(isPending: false, isFailed: false));
        notifyListeners();
      } else {
        _markMessageFailed(clientMsgId);
      }
    } catch (_) {
      _markMessageFailed(clientMsgId);
    }
  }

  void _markMessageFailed(String clientMessageId) {
    final idx = messages.indexWhere((m) => m.clientMessageId == clientMessageId);
    if (idx != -1) {
      messages[idx] = messages[idx].copyWith(isPending: false, isFailed: true);
      notifyListeners();
    }
  }

  /// Mark an individual message as read.
  Future<void> markMessageAsRead(int messageId) async {
    try {
      if (!kIsWeb && _ws != null && _ws!.readyState == WebSocket.open) {
        _sendWsEvent('mark_read', {'messageId': messageId});
        return;
      }
      await _repository.markMessageRead(messageId.toString());
    } catch (_) {}
  }

  /// Mark all unread messages in this order's chat room as read.
  Future<void> markAllAsRead() async {
    try {
      if (!kIsWeb && _ws != null && _ws!.readyState == WebSocket.open) {
        _sendWsEvent('mark_all_read', {'orderId': orderId});
      }
      await _repository.markAllRead(orderId);
    } catch (_) {}
  }

  /// Edit a sent message
  Future<bool> editMessage(int messageId, String newText) async {
    final trimmed = newText.trim();
    if (trimmed.isEmpty) return false;

    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return false;

    final original = messages[idx];
    messages[idx] = original.copyWith(
      messageText: trimmed,
      updatedAt: DateTime.now(),
    );
    notifyListeners();

    try {
      final updated = await _repository.editMessage(
        messageId: messageId.toString(),
        orderId: orderId,
        newText: trimmed,
      );
      if (updated != null) {
        _upsertMessage(updated);
        notifyListeners();
        return true;
      }
    } catch (_) {
      messages[idx] = original;
      notifyListeners();
    }
    return false;
  }

  /// Delete a single message sent by the user
  Future<bool> deleteMessage(int messageId) async {
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return false;

    final removed = messages.removeAt(idx);
    notifyListeners();

    try {
      final ok = await _repository.deleteMessage(
        messageId: messageId.toString(),
        orderId: orderId,
      );
      if (ok) return true;
      messages.insert(idx, removed);
      notifyListeners();
    } catch (_) {
      messages.insert(idx, removed);
      notifyListeners();
    }
    return false;
  }

  /// Clear all messages sent by this user in this order
  Future<bool> clearMyMessages() async {
    final original = List<ChatMessageModel>.from(messages);
    messages.removeWhere((m) => m.senderType == currentUserRole);
    notifyListeners();

    try {
      final ok = await _repository.clearMyMessages(orderId);
      if (ok) return true;
      messages.clear();
      messages.addAll(original);
      notifyListeners();
    } catch (_) {
      messages.clear();
      messages.addAll(original);
      notifyListeners();
    }
    return false;
  }

  /// Notify typing status to the other participant.
  void sendTypingStatus(bool isTyping) {
    _sendWsEvent('typing', {
      'orderId': orderId,
      'chatRoomId': room?.id,
      'isTyping': isTyping,
    });
  }

  /// Handle app lifecycle changes (foreground / background)
  void onAppLifecycleChanged(bool isForeground) {
    _isScreenVisible = isForeground;
    if (isForeground) {
      loadMessagesFromApi();
      markAllAsRead();
      if (kIsWeb) {
        _startWebPolling();
      } else {
        connectWebSocket();
      }
    } else {
      disconnectWebSocket();
    }
  }

  void _upsertMessage(ChatMessageModel incoming) {
    final existingIdx = messages.indexWhere(
      (m) =>
          (incoming.id > 0 && m.id == incoming.id) ||
          (incoming.clientMessageId != null &&
              incoming.clientMessageId!.isNotEmpty &&
              m.clientMessageId == incoming.clientMessageId),
    );
    if (existingIdx != -1) {
      messages[existingIdx] = incoming;
    } else {
      messages.add(incoming);
      messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    disconnectWebSocket();
    super.dispose();
  }
}
