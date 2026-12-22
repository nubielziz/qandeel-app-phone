import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/features/notifications/data/notification_dto.dart';
import 'package:imei_hub/features/notifications/domain/notification_event.dart';
import 'package:imei_hub/features/notifications/domain/unread_count.dart';

/// A frame of the account's stream as the inbox understands it; null for a frame of another shape and for an event it does
/// not read.
NotificationEvent? notificationEventOf(LiveStreamEvent frame) => switch ((frame.name, frame.data)) {
  ('notification.created', final Json data) => _arrived(data),
  ('notification.read', {'ids': final List<dynamic> ids, 'unread': final num unread} && final Json data) =>
    NotificationsRead(
      ids: {...ids.map(_id).nonNulls},
      all: data['all'] == true,
      upToId: _id(data['upToId']),
      unread: clampUnread(unread),
    ),
  ('unread.changed', {'unread': final num unread}) => UnreadChanged(clampUnread(unread)),
  _ => null,
};

int? _id(Object? value) => value is int && value > 0 ? value : null;

NotificationArrived? _arrived(Json data) {
  if (data case {'item': final Json item, 'unread': final num unread}) {
    if (item case {'id': final int id, 'link': String? _} when id > 0) {
      try {
        final dto = NotificationDto.fromJson(item);
        return NotificationArrived(
          item: dto.toDomain(),
          category: dto.category,
          unread: clampUnread(unread),
          isLive: data['live'] == true,
        );
      } on Object {
        // A missing or mistyped key fails as a TypeError inside the generated reader: the frame is dropped.
        return null;
      }
    }
  }
  return null;
}
