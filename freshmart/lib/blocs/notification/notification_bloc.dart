import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/token_storage.dart';
import '../../core/services/firebase_notification_service.dart';
import '../../data/models/notification_model.dart';
import '../../data/repositories/notification_repository.dart';
import 'notification_event.dart';
import 'notification_state.dart';

class NotificationBloc extends Bloc<NotificationEvent, NotificationState> {
  NotificationBloc({NotificationRepository? repository})
      : _repository = repository ?? NotificationRepository(),
        super(const NotificationState()) {
    on<StartNotificationsEvent>(_onStart);
    on<LoadNotificationsEvent>(_onLoad);
    on<LoadMoreNotificationsEvent>(_onLoadMore);
    on<RefreshUnreadCountEvent>(_onRefreshUnread);
    on<MarkNotificationReadEvent>(_onMarkRead);
    on<MarkAllNotificationsReadEvent>(_onMarkAllRead);
    on<DeleteNotificationEvent>(_onDelete);
    on<ResetNotificationsEvent>(_onReset);
  }

  final NotificationRepository _repository;
  final Set<String> _seenNotificationIds = <String>{};
  bool _initialSeedDone = false;
  Timer? _poll;
  StreamSubscription? _fcmSub;
  StreamSubscription? _resumeSub;

  static const _pageSize = 20;
  static const _pollInterval = Duration(seconds: 8);

  String _err(Object e) => e is ApiException
      ? e.message
      : 'Unable to load notifications. Please try again.';

  Future<bool> _loggedIn() async {
    final t = await TokenStorage.instance.readTokens();
    return t != null && t.isValid;
  }

  /// Syncs FCM device token, subscribes to real-time push messages, and keeps
  /// notifications & unread badge count fresh while signed in.
  void _onStart(
    StartNotificationsEvent event,
    Emitter<NotificationState> emit,
  ) {
    _poll?.cancel();
    _fcmSub?.cancel();
    _resumeSub?.cancel();

    // Sync Firebase Cloud Messaging token with backend API
    FirebaseNotificationService.instance.syncDeviceTokenWithBackend();

    // Refresh notifications immediately when a real-time push message arrives
    _fcmSub = FirebaseNotificationService.instance.onForegroundMessage.listen(
      (_) {
        if (!isClosed) {
          add(LoadNotificationsEvent());
        }
      },
    );

    // Back from the background: re-sync right away. Notifications created
    // while the app was away were already shown by the system tray (or are
    // backlog), so the service keeps them silent for a few seconds.
    _resumeSub = FirebaseNotificationService.instance.onAppResumed.listen(
      (_) {
        if (!isClosed) add(LoadNotificationsEvent());
      },
    );

    add(LoadNotificationsEvent());
    _poll = Timer.periodic(_pollInterval, (_) {
      if (!isClosed) add(RefreshUnreadCountEvent());
    });
  }

  /// Detects any newly created unread notification from the backend.
  NotificationModel? _detectNewlyArrived(List<NotificationModel> items) {
    if (!_initialSeedDone) {
      for (final n in items) {
        if (n.id.isNotEmpty) _seenNotificationIds.add(n.id);
      }
      _initialSeedDone = true;
      return null;
    }

    NotificationModel? newestUnread;
    for (final n in items) {
      if (n.id.isEmpty) continue;
      final isNew = _seenNotificationIds.add(n.id);
      if (isNew && !n.isRead && newestUnread == null) {
        newestUnread = n;
      }
    }
    return newestUnread;
  }

  /// GET /notifications?page=1
  Future<void> _onLoad(
    LoadNotificationsEvent event,
    Emitter<NotificationState> emit,
  ) async {
    if (!await _loggedIn()) {
      emit(const NotificationState(hasLoaded: true));
      return;
    }
    emit(state.copyWith(
      isLoading: !state.hasLoaded,
      clearError: true,
      clearIncoming: true,
    ));
    try {
      final pageFuture = _repository.getNotifications(
        page: 1,
        limit: _pageSize,
      );
      final countFuture = _repository.getUnreadCount();
      final pageResult = await pageFuture;
      final unread = await countFuture;
      final incoming = _detectNewlyArrived(pageResult.items);

      emit(state.copyWith(
        notifications: List.of(pageResult.items),
        unreadCount: unread,
        page: 1,
        hasMore: pageResult.hasMore,
        hasLoaded: true,
        isLoading: false,
        latestIncomingNotification: incoming,
        clearIncoming: incoming == null,
      ));
    } catch (e) {
      emit(state.copyWith(
        isLoading: false,
        hasLoaded: true,
        errorMessage: _err(e),
      ));
    }
  }

  /// GET /notifications?page=N
  Future<void> _onLoadMore(
    LoadMoreNotificationsEvent event,
    Emitter<NotificationState> emit,
  ) async {
    if (!state.hasMore || state.isLoadingMore || state.isLoading) return;
    emit(state.copyWith(isLoadingMore: true, clearError: true));
    try {
      final next = state.page + 1;
      final result =
          await _repository.getNotifications(page: next, limit: _pageSize);
      for (final n in result.items) {
        if (n.id.isNotEmpty) _seenNotificationIds.add(n.id);
      }
      final existing = {for (final n in state.notifications) n.id};
      emit(state.copyWith(
        notifications: [
          ...state.notifications,
          ...result.items.where((n) => !existing.contains(n.id)),
        ],
        page: next,
        hasMore: result.hasMore,
        isLoadingMore: false,
      ));
    } catch (e) {
      emit(state.copyWith(isLoadingMore: false, errorMessage: _err(e)));
    }
  }

  /// Polls GET /notifications?page=1&limit=5 to detect new notifications & update badge.
  Future<void> _onRefreshUnread(
    RefreshUnreadCountEvent event,
    Emitter<NotificationState> emit,
  ) async {
    if (!await _loggedIn()) return;
    try {
      final count = await _repository.getUnreadCount();
      final latestTop = await _repository.getNotifications(page: 1, limit: 5);
      final incoming = _detectNewlyArrived(latestTop.items);

      if (incoming != null || count != state.unreadCount) {
        emit(state.copyWith(
          unreadCount: count,
          latestIncomingNotification: incoming,
          clearIncoming: incoming == null,
        ));
        add(LoadNotificationsEvent());
      }
    } catch (_) {}
  }

  /// PATCH /notifications/{id}/read (optimistic).
  Future<void> _onMarkRead(
    MarkNotificationReadEvent event,
    Emitter<NotificationState> emit,
  ) async {
    final index = state.notifications.indexWhere((n) => n.id == event.id);
    if (index < 0 || state.notifications[index].isRead) return;

    final before = state;
    final updated = List.of(state.notifications)
      ..[index] = state.notifications[index].copyWith(isRead: true);
    emit(state.copyWith(
      notifications: updated,
      unreadCount: (state.unreadCount - 1).clamp(0, 1 << 30),
      clearError: true,
      clearIncoming: true,
    ));

    try {
      await _repository.markAsRead(event.id);
    } catch (e) {
      emit(before.copyWith(errorMessage: _err(e)));
    }
  }

  /// PATCH /notifications/read-all (optimistic).
  Future<void> _onMarkAllRead(
    MarkAllNotificationsReadEvent event,
    Emitter<NotificationState> emit,
  ) async {
    if (state.unreadCount == 0 &&
        state.notifications.every((n) => n.isRead)) {
      return;
    }
    final before = state;
    emit(state.copyWith(
      notifications:
          state.notifications.map((n) => n.copyWith(isRead: true)).toList(),
      unreadCount: 0,
      clearError: true,
      clearIncoming: true,
    ));
    try {
      await _repository.markAllAsRead();
    } catch (e) {
      emit(before.copyWith(errorMessage: _err(e)));
    }
  }

  /// DELETE /notifications/{id} (optimistic).
  Future<void> _onDelete(
    DeleteNotificationEvent event,
    Emitter<NotificationState> emit,
  ) async {
    final index = state.notifications.indexWhere((n) => n.id == event.id);
    if (index < 0) return;

    final before = state;
    final removed = state.notifications[index];
    final updated = List.of(state.notifications)..removeAt(index);
    emit(state.copyWith(
      notifications: updated,
      unreadCount: removed.isRead
          ? state.unreadCount
          : (state.unreadCount - 1).clamp(0, 1 << 30),
      clearError: true,
      clearIncoming: true,
    ));

    try {
      await _repository.deleteNotification(event.id);
    } catch (e) {
      emit(before.copyWith(errorMessage: _err(e)));
    }
  }

  void _onReset(
    ResetNotificationsEvent event,
    Emitter<NotificationState> emit,
  ) {
    _poll?.cancel();
    _poll = null;
    _fcmSub?.cancel();
    _fcmSub = null;
    _resumeSub?.cancel();
    _resumeSub = null;
    _seenNotificationIds.clear();
    _initialSeedDone = false;
    emit(const NotificationState());
  }

  @override
  Future<void> close() {
    _poll?.cancel();
    _fcmSub?.cancel();
    _resumeSub?.cancel();
    return super.close();
  }
}
