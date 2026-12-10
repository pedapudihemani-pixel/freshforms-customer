import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/api_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../data/models/chat_models.dart';
import 'order_chat_controller.dart';

class OrderChatScreen extends StatefulWidget {
  final String orderId;
  final String? orderNumber;
  final String? initialDriverName;
  final String? initialDriverPhone;
  final String? initialDriverPhoto;
  final String? initialDriverVehicle;

  const OrderChatScreen({
    super.key,
    required this.orderId,
    this.orderNumber,
    this.initialDriverName,
    this.initialDriverPhone,
    this.initialDriverPhoto,
    this.initialDriverVehicle,
  });

  @override
  State<OrderChatScreen> createState() => _OrderChatScreenState();
}

class _OrderChatScreenState extends State<OrderChatScreen>
    with WidgetsBindingObserver {
  late final OrderChatController _controller;
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();

  Timer? _typingDebounce;
  bool _isCurrentlyTyping = false;
  bool _hasInputText = false;

  final List<String> _quickReplies = [
    'Please call before arriving',
    'I am waiting at the gate',
    'Leave at the door / security',
    'Please ring the doorbell',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _controller = OrderChatController(
      orderId: widget.orderId,
      currentUserRole: 'CUSTOMER',
    );
    _controller.addListener(_onControllerUpdated);
    _controller.initialize();

    _textController.addListener(_handleTextChange);
  }

  void _onControllerUpdated() {
    if (mounted) {
      setState(() {});
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _handleTextChange() {
    final text = _textController.text;
    final hasContent = text.trim().isNotEmpty;

    if (hasContent != _hasInputText) {
      setState(() => _hasInputText = hasContent);
    }

    if (hasContent && !_isCurrentlyTyping) {
      _isCurrentlyTyping = true;
      _controller.sendTypingStatus(true);
    }

    _typingDebounce?.cancel();
    _typingDebounce = Timer(const Duration(seconds: 2), () {
      if (_isCurrentlyTyping) {
        _isCurrentlyTyping = false;
        _controller.sendTypingStatus(false);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _controller.onAppLifecycleChanged(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _typingDebounce?.cancel();
    if (_isCurrentlyTyping) {
      _controller.sendTypingStatus(false);
    }
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    _controller.removeListener(_onControllerUpdated);
    _controller.dispose();
    super.dispose();
  }

  void _handleSendMessage([String? customText]) {
    final textToSend = (customText ?? _textController.text).trim();
    if (textToSend.isEmpty) return;

    if (customText == null) {
      _textController.clear();
      setState(() => _hasInputText = false);
    }

    if (_isCurrentlyTyping) {
      _isCurrentlyTyping = false;
      _controller.sendTypingStatus(false);
    }

    _controller.sendMessage(textToSend);
    _scrollToBottom();
  }

  Future<void> _makePhoneCall(String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleanPhone.isEmpty) return;
    final uri = Uri.parse('tel:$cleanPhone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _showMessageOptions(ChatMessageModel msg) {
    final isMe = msg.isCustomer;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.copy_rounded, color: AppColors.textPrimary),
              title: const Text('Copy Text'),
              onTap: () {
                Navigator.of(ctx).pop();
                Clipboard.setData(ClipboardData(text: msg.messageText));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Copied to clipboard'),
                    duration: Duration(seconds: 2),
                  ),
                );
              },
            ),
            if (isMe && !msg.isPending && msg.id > 0) ...[
              ListTile(
                leading:
                    const Icon(Icons.edit_rounded, color: AppColors.primary),
                title: const Text('Edit Message'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _showEditDialog(msg);
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded,
                    color: Color(0xFFEF4444)),
                title: const Text(
                  'Delete Message',
                  style: TextStyle(color: Color(0xFFEF4444)),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _confirmDelete(msg);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showEditDialog(ChatMessageModel msg) {
    final editController = TextEditingController(text: msg.messageText);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Edit Message',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: editController,
          autofocus: true,
          maxLines: 4,
          minLines: 1,
          decoration: InputDecoration(
            hintText: 'Edit your message...',
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              final newText = editController.text.trim();
              if (newText.isNotEmpty && newText != msg.messageText) {
                Navigator.of(ctx).pop();
                final ok = await _controller.editMessage(msg.id, newText);
                if (!ok && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content:
                            Text('Failed to edit message. Please try again.')),
                  );
                }
              } else {
                Navigator.of(ctx).pop();
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(ChatMessageModel msg) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Delete Message?',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content:
            const Text('This message will be removed from the chat history.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              final ok = await _controller.deleteMessage(msg.id);
              if (!ok && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Failed to delete message.')),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _confirmClearAll() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Clear My Messages?',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: const Text(
            'All messages sent by you in this order chat will be deleted. This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              final ok = await _controller.clearMyMessages();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(ok
                        ? 'Your messages have been cleared.'
                        : 'Failed to clear messages.'),
                  ),
                );
              }
            },
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime dateTime) {
    try {
      return DateFormat('hh:mm a').format(dateTime.toLocal());
    } catch (_) {
      return '';
    }
  }

  String _formatDateHeader(DateTime dateTime) {
    final now = DateTime.now();
    final local = dateTime.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final messageDate = DateTime(local.year, local.month, local.day);

    if (messageDate == today) {
      return 'Today';
    } else if (messageDate == today.subtract(const Duration(days: 1))) {
      return 'Yesterday';
    } else {
      return DateFormat('MMM dd, yyyy').format(local);
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = _controller.room;
    final driverName = room?.deliveryPersonnelName?.trim().isNotEmpty == true
        ? room!.deliveryPersonnelName!
        : (widget.initialDriverName?.trim().isNotEmpty == true
            ? widget.initialDriverName!
            : 'Delivery Partner');

    final driverPhone = room?.deliveryPersonnelPhone?.trim().isNotEmpty == true
        ? room!.deliveryPersonnelPhone!
        : (widget.initialDriverPhone?.trim().isNotEmpty == true
            ? widget.initialDriverPhone!
            : '');

    final driverPhoto =
        room?.deliveryPersonnelProfileImage?.trim().isNotEmpty == true
            ? room!.deliveryPersonnelProfileImage!
            : (widget.initialDriverPhoto?.trim().isNotEmpty == true
                ? widget.initialDriverPhoto!
                : '');

    final canSend = room == null || room.canSendMessages;
    final isClosed = room?.status == 'CLOSED' || room?.canSendMessages == false;

    final rawNum = (widget.orderNumber != null && widget.orderNumber!.isNotEmpty)
        ? widget.orderNumber!
        : widget.orderId;
    final cleanOrderNum = rawNum.replaceAll(RegExp(r'^#+'), '');
    final orderLabel = 'Order #$cleanOrderNum';

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              size: 19, color: AppColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            // Driver Avatar with Online Indicator
            Stack(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: AppColors.primaryLight,
                  child: ClipOval(
                    child: driverPhoto.isNotEmpty
                        ? Image.network(
                            ApiConfig.resolveImageUrl(driverPhoto),
                            width: 38,
                            height: 38,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.two_wheeler_rounded,
                              color: AppColors.primary,
                              size: 20,
                            ),
                          )
                        : const Icon(
                            Icons.two_wheeler_rounded,
                            color: AppColors.primary,
                            size: 20,
                          ),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: isClosed
                          ? AppColors.textMuted
                          : const Color(0xFF22C55E),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.8),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 10),
            // Driver Name & Status
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          driverName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.heading3.copyWith(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.verified_rounded,
                        size: 13,
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(
                    _controller.isPeerTyping
                        ? 'typing...'
                        : (isClosed ? 'Order Completed' : 'Delivery Partner'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: _controller.isPeerTyping
                          ? AppColors.primary
                          : AppColors.textSecondary,
                      fontSize: 11,
                      fontWeight: _controller.isPeerTyping
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (driverPhone.isNotEmpty)
            IconButton(
              tooltip: 'Call Driver',
              icon: Container(
                padding: const EdgeInsets.all(7.5),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.primary.withOpacity(0.15),
                    width: 1,
                  ),
                ),
                child: const Icon(
                  Icons.phone_rounded,
                  color: AppColors.primary,
                  size: 17,
                ),
              ),
              onPressed: () => _makePhoneCall(driverPhone),
            ),
          PopupMenuButton<String>(
            tooltip: 'Chat Options',
            icon: const Icon(
              Icons.more_vert_rounded,
              color: AppColors.textPrimary,
              size: 20,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onSelected: (value) {
              if (value == 'clear') {
                _confirmClearAll();
              } else if (value == 'refresh') {
                _controller.loadMessagesFromApi();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'refresh',
                child: Row(
                  children: [
                    Icon(Icons.refresh_rounded,
                        size: 18, color: AppColors.textPrimary),
                    SizedBox(width: 8),
                    Text('Refresh Chat'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'clear',
                child: Row(
                  children: [
                    Icon(Icons.delete_sweep_rounded,
                        size: 18, color: Color(0xFFEF4444)),
                    SizedBox(width: 8),
                    Text(
                      'Clear My Messages',
                      style: TextStyle(color: Color(0xFFEF4444)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Message Area
            Expanded(
              child: _controller.isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(AppColors.primary),
                      ),
                    )
                  : _controller.errorMessage != null &&
                          _controller.messages.isEmpty
                      ? _buildErrorView()
                      : _buildMessageList(orderLabel, driverName),
            ),

            // Peer typing bubble
            if (_controller.isPeerTyping)
              Container(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 10,
                        height: 10,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(AppColors.primary),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$driverName is typing...',
                        style: AppTextStyles.bodySmall.copyWith(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Bottom bar: either input or closed message
            if (!canSend || isClosed)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.lock_outline_rounded,
                        size: 15, color: AppColors.textSecondary),
                    const SizedBox(width: 6),
                    Text(
                      'Chat closed • Order delivered',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              )
            else
              _buildInputArea(),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 44,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 12),
            Text(
              'Could not load messages',
              style: AppTextStyles.heading3.copyWith(fontSize: 14.5),
            ),
            const SizedBox(height: 6),
            Text(
              _controller.errorMessage ?? 'Please check your connection.',
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: () => _controller.initialize(),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageList(String orderLabel, String driverName) {
    if (_controller.messages.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: const BoxDecoration(
                  color: AppColors.primaryLight,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.chat_bubble_outline_rounded,
                  color: AppColors.primary,
                  size: 28,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Direct Chat with $driverName',
                style: AppTextStyles.heading3.copyWith(fontSize: 14.5),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                'Coordinate delivery, drop-off location, or directions.',
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    DateTime? lastDate;

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      itemCount: _controller.messages.length + 1,
      itemBuilder: (context, index) {
        // First item: Clean system info pill
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 12),
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFEDF2F7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '🔒 $orderLabel • Assigned to $driverName',
                  style: AppTextStyles.bodySmall.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF4A5568),
                  ),
                ),
              ),
            ),
          );
        }

        final msg = _controller.messages[index - 1];
        final msgDate = msg.createdAt.toLocal();

        final showDateHeader = lastDate == null ||
            lastDate!.year != msgDate.year ||
            lastDate!.month != msgDate.month ||
            lastDate!.day != msgDate.day;

        lastDate = msgDate;

        return Column(
          children: [
            if (showDateHeader) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _formatDateHeader(msg.createdAt),
                      style: AppTextStyles.bodySmall.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            _buildMessageBubble(msg),
          ],
        );
      },
    );
  }

  Widget _buildMessageBubble(ChatMessageModel msg) {
    if (msg.isSystem) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            msg.messageText,
            style: AppTextStyles.bodySmall.copyWith(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      );
    }

    final isMe = msg.isCustomer;

    final isEdited = msg.updatedAt != null &&
        msg.updatedAt!.isAfter(msg.createdAt.add(const Duration(seconds: 1)));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.78,
            ),
            child: GestureDetector(
              onLongPress: () => _showMessageOptions(msg),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                decoration: BoxDecoration(
                  color: isMe ? AppColors.primary : Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(14),
                    topRight: const Radius.circular(14),
                    bottomLeft: Radius.circular(isMe ? 14 : 3),
                    bottomRight: Radius.circular(isMe ? 3 : 14),
                  ),
                  border: isMe ? null : Border.all(color: const Color(0xFFE5E7EB)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment:
                      isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  children: [
                    Text(
                      msg.messageText,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: isMe ? Colors.white : AppColors.textPrimary,
                        fontSize: 13.5,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _formatTime(msg.createdAt),
                          style: TextStyle(
                            fontSize: 9.5,
                            color: isMe
                                ? Colors.white.withOpacity(0.75)
                                : AppColors.textSecondary,
                          ),
                        ),
                        if (isEdited) ...[
                          Text(
                            ' • edited',
                            style: TextStyle(
                              fontSize: 9,
                              fontStyle: FontStyle.italic,
                              color: isMe
                                  ? Colors.white.withOpacity(0.75)
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ],
                        if (isMe) ...[
                        const SizedBox(width: 4),
                        if (msg.isFailed)
                          GestureDetector(
                            onTap: () => _controller.retryMessage(msg),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.error_outline_rounded,
                                    size: 12, color: Color(0xFFFCA5A5)),
                                SizedBox(width: 2),
                                Text(
                                  'Retry',
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: Color(0xFFFCA5A5),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else if (msg.isPending)
                          Icon(
                            Icons.access_time_rounded,
                            size: 11,
                            color: Colors.white.withOpacity(0.7),
                          )
                        else
                          Icon(
                            msg.isRead
                                ? Icons.done_all_rounded
                                : Icons.done_rounded,
                            size: 13,
                            color: msg.isRead
                                ? const Color(0xFF86EFAC)
                                : Colors.white.withOpacity(0.7),
                          ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
  }

  Widget _buildInputArea() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Quick suggestion chips
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              itemCount: _quickReplies.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final reply = _quickReplies[index];
                return InkWell(
                  onTap: () => _handleSendMessage(reply),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Center(
                      child: Text(
                        reply,
                        style: AppTextStyles.bodySmall.copyWith(
                          fontSize: 11,
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Message input field + send button
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: TextField(
                      controller: _textController,
                      focusNode: _focusNode,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Type a message...',
                        hintStyle: TextStyle(
                          color: Color(0xFF9CA3AF),
                          fontSize: 13.5,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 9),
                      ),
                      style: AppTextStyles.bodyMedium.copyWith(fontSize: 13.5),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: _hasInputText ? () => _handleSendMessage() : null,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: _hasInputText
                          ? AppColors.primary
                          : const Color(0xFFD1D5DB),
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.send_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
