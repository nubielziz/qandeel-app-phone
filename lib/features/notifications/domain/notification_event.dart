import 'package:imei_hub/features/notifications/domain/notification_item.dart';

/// What changes the inbox of the signed-in account: a frame of its live stream, or a read in this app.
sealed class NotificationEvent {
  const NotificationEvent();
}

/// A new item, or one that a reconnect repeats.
final class NotificationArrived extends NotificationEvent {
  const NotificationArrived({required this.item, required this.category, required this.unread, required this.isLive});

  final NotificationItem item;

  /// The API's own word, also one that [NotificationItem.category] does not know.
  final String category;
  final int unread;

  /// False for a repeated item: it is not news.
  final bool isLive;
}

/// Items were read, here or on another device. The same read can be told twice.
final class NotificationsRead extends NotificationEvent {
  const NotificationsRead({this.ids = const {}, this.all = false, this.upToId, this.unread});

  final Set<int> ids;

  /// Everything up to [upToId] was read, or everything while that is null.
  final bool all;
  final int? upToId;

  /// The count after the read, when the API told it.
  final int? unread;
}

/// The count of unread items, told by itself.
final class UnreadChanged extends NotificationEvent {
  const UnreadChanged(this.unread);

  final int unread;
}

/// What is on screen can no longer be trusted: events were missed, or a read was refused. It is read again.
final class NotificationsOutdated extends NotificationEvent {
  const NotificationsOutdated();
}
