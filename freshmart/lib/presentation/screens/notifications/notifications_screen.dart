import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../blocs/notification/notification_bloc.dart';
import '../../../blocs/notification/notification_event.dart';
import '../../../blocs/notification/notification_state.dart';
import '../../../blocs/order/order_bloc.dart';
import '../../../blocs/order/order_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_animations.dart';
import '../../../core/utils/app_ui.dart';
import '../../../core/utils/page_transitions.dart';
import '../../../data/models/notification_model.dart';
import '../../../data/repositories/order_repository.dart';
import '../order/track_order_screen.dart';
import '../../../core/utils/app_navigation.dart';

/// Lists the signed-in user's notifications (GET /notifications) with
/// mark-as-read (PATCH /notifications/{id}/read) and mark-all-read
/// (PATCH /notifications/read-all).
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    context.read<NotificationBloc>().add(LoadNotificationsEvent());
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.extentAfter < 300) {
      context.read<NotificationBloc>().add(LoadMoreNotificationsEvent());
    }
  }

  Future<void> _refresh() async {
    final bloc = context.read<NotificationBloc>();
    bloc.add(LoadNotificationsEvent());
    await bloc.stream.firstWhere((s) => !s.isLoading);
  }

  Future<void> _onTap(NotificationModel n) async {
    context.read<NotificationBloc>().add(MarkNotificationReadEvent(n.id));

    // Order notifications open the order's tracking screen from OrderBloc or GET /orders/{id}.
    final orderId = n.orderId;
    if (orderId == null || orderId.isEmpty) return;
    final orderState = context.read<OrderBloc>().state;
    if (orderState is OrdersLoaded) {
      final match = orderState.orders
          .where((o) => o.id == orderId || o.remoteId == orderId);
      if (match.isNotEmpty) {
        AppNav.push(
          context,
          SmoothPageRoute(
            page: TrackOrderScreen(order: match.first),
            dedupeKey: match.first.apiId,
          ),
        );
        return;
      }
    }
    try {
      final order = await OrderRepository().getOrder(orderId);
      if (mounted) {
        AppNav.push(
          context,
          SmoothPageRoute(
            page: TrackOrderScreen(order: order),
            dedupeKey: order.apiId,
          ),
        );
      }
    } catch (_) {}
  }

  void _copyCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    AppSnackBar.success(context, 'Code $code copied');
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<NotificationBloc, NotificationState>(
      listenWhen: (prev, curr) =>
          curr.errorMessage != null &&
          prev.errorMessage != curr.errorMessage &&
          curr.notifications.isNotEmpty,
      listener: (context, state) =>
          AppSnackBar.error(context, state.errorMessage!),
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0.5,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text('Notifications',
              style: AppTextStyles.heading2.copyWith(fontSize: 18)),
          actions: [
            BlocBuilder<NotificationBloc, NotificationState>(
              buildWhen: (p, c) => p.unreadCount != c.unreadCount,
              builder: (context, state) {
                if (state.unreadCount == 0) return const SizedBox.shrink();
                return TextButton(
                  onPressed: () => context
                      .read<NotificationBloc>()
                      .add(MarkAllNotificationsReadEvent()),
                  child: Text(
                    'Mark all read',
                    style: AppTextStyles.button.copyWith(
                      color: AppColors.primary,
                      fontSize: 13,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: BlocBuilder<NotificationBloc, NotificationState>(
          builder: (context, state) {
            // First load
            if (!state.hasLoaded || (state.isLoading && state.notifications.isEmpty)) {
              return const _LoadingList();
            }

            // Error with nothing to show
            if (state.errorMessage != null && state.notifications.isEmpty) {
              return _MessageView(
                icon: Icons.wifi_off_rounded,
                title: 'Couldn\'t load notifications',
                subtitle: state.errorMessage!,
                actionLabel: 'Try Again',
                onAction: () => context
                    .read<NotificationBloc>()
                    .add(LoadNotificationsEvent()),
              );
            }

            if (state.notifications.isEmpty) {
              return RefreshIndicator(
                color: AppColors.primary,
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: const [
                    SizedBox(height: 120),
                    _MessageView(
                      icon: Icons.notifications_none_rounded,
                      title: 'No notifications yet',
                      subtitle:
                          'We\'ll let you know about offers and order updates here.',
                    ),
                  ],
                ),
              );
            }

            final rows = _buildRows(state.notifications);
            return RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _refresh,
              child: ListView.builder(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics()),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                itemCount: rows.length + (state.isLoadingMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index >= rows.length) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.2, color: AppColors.primary),
                        ),
                      ),
                    );
                  }
                  final row = rows[index];
                  if (row is String) return _SectionHeader(row);
                  final n = row as NotificationModel;
                  return StaggeredItem(
                    index: index,
                    baseDelay: const Duration(milliseconds: 30),
                    slideFrom: const Offset(0, 10),
                    child: Dismissible(
                      key: ValueKey('notif_${n.id}'),
                      direction: DismissDirection.endToStart,
                      onDismissed: (_) => context
                          .read<NotificationBloc>()
                          .add(DeleteNotificationEvent(n.id)),
                      child: _NotificationTile(
                        notification: n,
                        onTap: () => _onTap(n),
                        onCopyCode: _copyCode,
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  /// Interleaves "Today / Yesterday / Earlier" headers with notifications.
  List<Object> _buildRows(List<NotificationModel> items) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    String sectionOf(DateTime d) {
      final day = DateTime(d.year, d.month, d.day);
      if (!day.isBefore(today)) return 'Today';
      if (!day.isBefore(yesterday)) return 'Yesterday';
      return 'Earlier';
    }

    final rows = <Object>[];
    String? current;
    for (final n in items) {
      final section = sectionOf(n.createdAt);
      if (section != current) {
        rows.add(section);
        current = section;
      }
      rows.add(n);
    }
    return rows;
  }
}

// ─── Notification tile ───────────────────────────────────────────────────────

class _NotificationTile extends StatelessWidget {
  final NotificationModel notification;
  final VoidCallback onTap;
  final ValueChanged<String> onCopyCode;

  const _NotificationTile({
    required this.notification,
    required this.onTap,
    required this.onCopyCode,
  });

  static ({IconData icon, Color color}) _styleFor(NotificationModel n) {
    final type = n.type.toUpperCase();
    final title = n.title.toLowerCase();
    final body = n.body.toLowerCase();
    final status = (n.metadata['status'] ?? '').toString().toUpperCase();
    final text = '$type $title $body $status';

    // 1. Cancelled
    if (text.contains('CANCEL') ||
        text.contains('REJECT') ||
        text.contains('FAILED')) {
      return (icon: Icons.cancel_rounded, color: const Color(0xFFEF4444));
    }

    // 2. Delivered
    if (text.contains('DELIVERED') || text.contains('COMPLETED')) {
      return (icon: Icons.check_circle_rounded, color: const Color(0xFF10B981));
    }

    // 3. Picked Up / Out for Delivery / On the Way
    if (text.contains('PICKED_UP') ||
        text.contains('PICKED UP') ||
        text.contains('OUT_FOR_DELIVERY') ||
        text.contains('OUT FOR DELIVERY') ||
        text.contains('ON THE WAY') ||
        text.contains('DISPATCHED')) {
      return (icon: Icons.moped_rounded, color: const Color(0xFF6366F1));
    }

    // 4. Partner Assigned / Driver Assigned
    if (text.contains('ASSIGN') ||
        text.contains('DRIVER') ||
        text.contains('RIDER') ||
        text.contains('PARTNER')) {
      return (
        icon: Icons.sports_motorsports_rounded,
        color: const Color(0xFF0D9488)
      );
    }

    // 5. Success / Order Placed / Confirmed
    if (text.contains('SUCCESS') ||
        text.contains('ORDER_PLACED') ||
        text.contains('ORDER PLACED') ||
        text.contains('CONFIRMED')) {
      return (
        icon: Icons.shopping_bag_rounded,
        color: const Color(0xFF0C831F)
      );
    }

    // 6. Payment & Refund
    if (text.contains('PAYMENT') ||
        text.contains('REFUND') ||
        text.contains('WALLET') ||
        text.contains('CASHBACK') ||
        text.contains('CREDITED')) {
      return (
        icon: Icons.account_balance_wallet_rounded,
        color: const Color(0xFF0284C7)
      );
    }

    // 7. Promo / Coupon / Offer
    if (text.contains('PROMO') ||
        text.contains('OFFER') ||
        text.contains('COUPON') ||
        text.contains('DISCOUNT') ||
        text.contains('SALE')) {
      return (icon: Icons.local_offer_rounded, color: const Color(0xFFF59E0B));
    }

    // 8. Order Updates (general)
    if (text.contains('ORDER')) {
      return (icon: Icons.receipt_long_rounded, color: const Color(0xFF0C831F));
    }

    return (
      icon: Icons.notifications_active_rounded,
      color: const Color(0xFF64748B)
    );
  }

  static String _timeAgo(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday, ${DateFormat('hh:mm a').format(t)}';
    return DateFormat('dd MMM, hh:mm a').format(t);
  }

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final style = _styleFor(n);
    final unread = !n.isRead;
    final code = n.discountCode;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PressableScale(
        pressScale: 0.98,
        duration: const Duration(milliseconds: 140),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: unread
                ? AppColors.primaryLight.withOpacity(0.35)
                : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: unread
                  ? AppColors.primary.withOpacity(0.25)
                  : AppColors.border,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: style.color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(style.icon, color: style.color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            n.title,
                            style: AppTextStyles.heading3.copyWith(
                              fontSize: 14,
                              fontWeight:
                                  unread ? FontWeight.w800 : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (unread)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(left: 8, top: 5),
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    if (n.body.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        n.body,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodySmall.copyWith(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                          height: 1.35,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          _timeAgo(n.createdAt),
                          style: AppTextStyles.bodySmall.copyWith(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const Spacer(),
                        if (code != null)
                          GestureDetector(
                            onTap: () => onCopyCode(code),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(code,
                                      style: AppTextStyles.discountBadge
                                          .copyWith(fontSize: 11)),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.copy_rounded,
                                      size: 12, color: Colors.white),
                                ],
                              ),
                            ),
                          )
                        else if (n.orderId != null)
                          Row(
                            children: [
                              Text(
                                'View order',
                                style: AppTextStyles.bodySmall.copyWith(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded,
                                  size: 16, color: AppColors.primary),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Small pieces ────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String label;
  const _SectionHeader(this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
      child: Text(
        label.toUpperCase(),
        style: AppTextStyles.bodySmall.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: AppColors.textMuted,
        ),
      ),
    );
  }
}

class _LoadingList extends StatelessWidget {
  const _LoadingList();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, __) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ShimmerBox(width: 42, height: 42, borderRadius: 12),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerBox(width: 160, height: 13, borderRadius: 6),
                  SizedBox(height: 8),
                  ShimmerBox(width: double.infinity, height: 10, borderRadius: 5),
                  SizedBox(height: 6),
                  ShimmerBox(width: 200, height: 10, borderRadius: 5),
                  SizedBox(height: 10),
                  ShimmerBox(width: 60, height: 9, borderRadius: 5),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _MessageView({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 48, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center, style: AppTextStyles.heading3),
            const SizedBox(height: 6),
            Text(subtitle,
                textAlign: TextAlign.center, style: AppTextStyles.subtitle),
            if (actionLabel != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

