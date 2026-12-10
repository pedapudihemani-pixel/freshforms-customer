import 'package:equatable/equatable.dart';

abstract class NotificationEvent extends Equatable {
  const NotificationEvent();
  @override
  List<Object?> get props => [];
}

/// Loads the first page (pull-to-refresh / screen open).
class LoadNotificationsEvent extends NotificationEvent {}

/// Loads the next page when the list is scrolled to the end.
class LoadMoreNotificationsEvent extends NotificationEvent {}

/// Refreshes only the unread badge count (home icon).
class RefreshUnreadCountEvent extends NotificationEvent {}

class MarkNotificationReadEvent extends NotificationEvent {
  final String id;
  const MarkNotificationReadEvent(this.id);
  @override
  List<Object?> get props => [id];
}

class MarkAllNotificationsReadEvent extends NotificationEvent {}

class DeleteNotificationEvent extends NotificationEvent {
  final String id;
  const DeleteNotificationEvent(this.id);
  @override
  List<Object?> get props => [id];
}

/// Starts badge polling after login.
class StartNotificationsEvent extends NotificationEvent {}

/// Clears everything on logout.
class ResetNotificationsEvent extends NotificationEvent {}

