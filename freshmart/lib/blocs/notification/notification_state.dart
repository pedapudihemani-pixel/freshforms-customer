import 'package:equatable/equatable.dart';
import '../../data/models/notification_model.dart';

class NotificationState extends Equatable {
  final List<NotificationModel> notifications;
  final int unreadCount;

  /// First page has been fetched at least once.
  final bool hasLoaded;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final int page;
  final String? errorMessage;

  /// Newly arrived notification from the backend to display as a live alert.
  final NotificationModel? latestIncomingNotification;

  const NotificationState({
    this.notifications = const [],
    this.unreadCount = 0,
    this.hasLoaded = false,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.page = 0,
    this.errorMessage,
    this.latestIncomingNotification,
  });

  NotificationState copyWith({
    List<NotificationModel>? notifications,
    int? unreadCount,
    bool? hasLoaded,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? page,
    String? errorMessage,
    bool clearError = false,
    NotificationModel? latestIncomingNotification,
    bool clearIncoming = false,
  }) {
    return NotificationState(
      notifications: notifications ?? this.notifications,
      unreadCount: unreadCount ?? this.unreadCount,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      page: page ?? this.page,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      latestIncomingNotification: clearIncoming
          ? null
          : (latestIncomingNotification ?? this.latestIncomingNotification),
    );
  }

  @override
  List<Object?> get props => [
        notifications,
        unreadCount,
        hasLoaded,
        isLoading,
        isLoadingMore,
        hasMore,
        page,
        errorMessage,
        latestIncomingNotification,
      ];
}
