import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/features/notifications/data/stream_frames.dart';
import 'package:imei_hub/features/notifications/domain/notification_event.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';

import 'inbox_harness.dart';

NotificationEvent? _read(String name, Object? data) => notificationEventOf(LiveStreamEvent(name: name, data: data));

void main() {
  test('reads a new item with its count, live only when the API says exactly true', () {
    final arrived = _read('notification.created', {'item': itemJson(41), 'unread': 3, 'live': true});
    expect(
      arrived,
      isA<NotificationArrived>()
          .having((event) => event.item.id, 'id', 41)
          .having((event) => event.category, 'category', 'order')
          .having((event) => event.unread, 'unread', 3)
          .having((event) => event.isLive, 'live', true),
    );
    for (final live in [null, false, 'true', 1]) {
      final replayed = _read('notification.created', {'item': itemJson(41), 'unread': 3, 'live': live});
      expect((replayed! as NotificationArrived).isLive, isFalse, reason: '$live');
    }
  });

  test(
    'reads an item as the lists do, with or without the keys of a price notice and with a word it does not know',
    () {
      final item = itemJson(41, category: 'raffle')
        ..remove('prices')
        ..remove('pricesTotal')
        ..['locale'] = 'fr';
      final arrived = _read('notification.created', {'item': item, 'unread': 1})! as NotificationArrived;
      expect(arrived.category, 'raffle');
      expect(arrived.item.category, NotificationCategory.unknown);
      expect(arrived.item.prices, isEmpty);
    },
  );

  test('drops a new item of another shape', () {
    for (final data in [
      null,
      'text',
      {'unread': 3},
      {'item': itemJson(1)},
      {'item': itemJson(1), 'unread': '3'},
      {'item': itemJson(1)..['id'] = '1', 'unread': 3},
      {'item': itemJson(1)..['id'] = 0, 'unread': 3},
      {'item': itemJson(1)..['id'] = 1.5, 'unread': 3},
      {'item': itemJson(1)..['title'] = 5, 'unread': 3},
      {'item': itemJson(1)..['body'] = null, 'unread': 3},
      {'item': itemJson(1)..['link'] = 5, 'unread': 3},
      {'item': itemJson(1)..remove('link'), 'unread': 3},
      {'item': itemJson(1)..['createdAt'] = 'yesterday', 'unread': 3},
    ]) {
      expect(_read('notification.created', data), isNull, reason: '$data');
    }
  });

  test('reads a read, keeping only the ids that are ids', () {
    final named =
        _read('notification.read', {
              'ids': [4, 'x', -1, 5],
              'all': false,
              'upToId': null,
              'unread': 2,
            })!
            as NotificationsRead;
    expect(named.ids, {4, 5});
    expect((named.all, named.upToId, named.unread), (false, null, 2));

    final all =
        _read('notification.read', {'ids': <int>[], 'all': true, 'upToId': 9, 'unread': 0})! as NotificationsRead;
    expect((all.all, all.upToId, all.unread), (true, 9, 0));

    expect(_read('notification.read', {'all': true, 'unread': 0}), isNull);
    expect(_read('notification.read', {'ids': <int>[]}), isNull);
  });

  test('reads a count, and leaves other events alone', () {
    expect((_read('unread.changed', {'unread': 7})! as UnreadChanged).unread, 7);
    expect((_read('unread.changed', {'unread': 250})! as UnreadChanged).unread, 100);
    expect(_read('unread.changed', {'unread': null}), isNull);
    expect(
      _read('ticket.message.created', {
        'message': {'id': 1},
      }),
      isNull,
    );
    expect(_read('message.created', <String, Object?>{}), isNull);
  });
}
