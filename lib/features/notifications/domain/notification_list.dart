import 'package:imei_hub/features/notifications/domain/notification_event.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';

/// Which items of the inbox a list holds.
enum NotificationView { all, unread }

/// The list with an item that arrived, at its place (newest first). An item already there is replaced, never doubled; the
/// unread view takes only an unread one.
List<NotificationItem> withArrived(List<NotificationItem> items, NotificationItem item, NotificationView view) {
  if (view == NotificationView.unread && !item.isUnread) return items;
  return [
    for (final shown in items)
      if (shown.id != item.id) shown,
    item,
  ]..sort(_newestFirst);
}

/// The list after a read: the items it names are read since [at] (the unread view drops them). An item that was read before
/// keeps its time.
List<NotificationItem> withRead(
  List<NotificationItem> items,
  NotificationsRead read,
  NotificationView view,
  DateTime at,
) {
  bool isNamed(int id) => read.ids.contains(id) || (read.all && id <= (read.upToId ?? id));
  final next = [for (final item in items) item.isUnread && isNamed(item.id) ? item.copyWith(readAt: at) : item];
  return view == NotificationView.unread ? [...next.where((item) => item.isUnread)] : next;
}

/// The newest id of [items], 0 for none: "mark all read" goes up to it, so what arrives meanwhile stays unread.
int newestIdOf(List<NotificationItem> items) => items.fold(0, (newest, item) => item.id > newest ? item.id : newest);

int _newestFirst(NotificationItem a, NotificationItem b) {
  final byTime = b.createdAt.compareTo(a.createdAt);
  return byTime != 0 ? byTime : b.id.compareTo(a.id);
}
