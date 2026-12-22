import 'dart:async';
import 'dart:convert';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

const storeInbox = '/store/v1/me/notifications';
const clientInbox = '/client/notifications';

/// An inbox item as the API sends it: unread, and newer the higher its id.
Map<String, Object?> itemJson(
  int id, {
  String category = 'order',
  String? title,
  String body = 'Your order is complete.',
  String? link = '/account/orders',
  String? readAt,
  String? createdAt,
  String? event = 'order.completed',
}) => {
  'id': id,
  'category': category,
  'title': title ?? 'Item $id',
  'body': body,
  'link': link,
  'readAt': readAt,
  'createdAt': createdAt ?? DateTime.utc(2026, 12, 7, 10, 0, id).toIso8601String(),
  'campaignId': null,
  'event': event,
  'prices': null,
  'pricesTotal': null,
};

/// The live streams of both families, played by the test.
final class Streams {
  Streams(TestApp app) {
    for (final path in ['/store/v1/me/stream', '/client/stream']) {
      app.api.on('GET', path, (_) {
        _bodies.add(StreamController<String>());
        return FakeReply.stream(_bodies.last.stream);
      });
    }
  }

  final _bodies = <StreamController<String>>[];

  /// Writes one frame on the stream that was opened last.
  void send(String name, Object? data) => _bodies.last.add('event: $name\ndata: ${jsonEncode(data)}\n\n');

  void ready({bool resumed = false}) => send('ready', {'v': 1, 'resumed': resumed});

  void created(Map<String, Object?> item, {int unread = 1, bool live = true}) =>
      send('notification.created', {'item': item, 'unread': unread, 'live': live});

  void read({List<int> ids = const [], bool all = false, int? upToId, int unread = 0}) =>
      send('notification.read', {'ids': ids, 'all': all, 'upToId': upToId, 'unread': unread});
}

/// Answers a list route with these rows.
void answerItems(TestApp app, String inbox, List<Map<String, Object?>> items, {int? total}) =>
    app.api.reply('GET', inbox, items, headers: {'x-total-count': '${total ?? items.length}'});

/// Lets the next sign-out through.
void answerSignOut(TestApp app) => app.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
