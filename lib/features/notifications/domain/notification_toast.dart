import 'package:imei_hub/features/notifications/domain/notification_item.dart';

/// The most characters of a body that a toast shows.
const _toastLength = 120;

/// What is shown for a moment when something arrives while the app is open.
sealed class NotificationToast {
  const NotificationToast();
}

/// One new item.
final class ItemToast extends NotificationToast {
  const ItemToast(this.item);

  final NotificationItem item;

  String get title => item.title;

  /// The body as [toastText] writes it; can be empty.
  String get text => toastText(item.body);

  /// A site path for `AppLinks.fromPath`; without one the toast leads to the notifications.
  String? get link => item.link;
}

/// Several new items at once.
final class SummaryToast extends NotificationToast {
  const SummaryToast(this.count);

  final int count;
}

/// A body on one line, cut after 120 characters with an ellipsis. It counts code points, so an emoji is never cut in two.
String toastText(String body) {
  final line = body.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (line.runes.length <= _toastLength) return line;
  return '${String.fromCharCodes(line.runes.take(_toastLength)).trimRight()}…';
}
