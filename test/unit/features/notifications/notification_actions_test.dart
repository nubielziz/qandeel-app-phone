import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/notifications/application/notification_controllers.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/notifications/application/unread_count_controller.dart';
import 'package:imei_hub/features/notifications/domain/notification_event.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/notifications/domain/notification_list.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'inbox_harness.dart';

const _readOne = '$storeInbox/{id}/read';
const _readAll = '$storeInbox/read-all';

void main() {
  late TestApp app;

  setUp(() {
    app = TestApp();
    Streams(app);
    app.api.reply('GET', '$storeInbox/unread-count', {'unread': 2});
  });

  /// Signs in a retail account with both views on screen: items 3 and 2 are unread, item 1 is read.
  Future<void> open() async {
    answerItems(app, storeInbox, [itemJson(3), itemJson(2), itemJson(1, readAt: '2026-12-06T09:00:00.000Z')]);
    app.api.on('GET', storeInbox, (request) {
      final rows = [itemJson(3), itemJson(2), itemJson(1, readAt: '2026-12-06T09:00:00.000Z')];
      final shown = request.query.containsKey('unread') ? rows.sublist(0, 2) : rows;
      return FakeReply(200, shown, {'x-total-count': '${shown.length}'});
    });
    await app.signIn(AccountFamily.store);
    app.watch(notificationFeedProvider);
    app.watch(unreadCountProvider);
    app.watch(notificationListProvider(NotificationView.all));
    app.watch(notificationListProvider(NotificationView.unread));
    await pumpEventQueue();
  }

  List<NotificationItem> items(NotificationView view) =>
      app.container.read(notificationListProvider(view)).requireValue.items;
  List<int> unreadIds() => [
    for (final item in items(NotificationView.all))
      if (item.isUnread) item.id,
  ];
  NotificationItem item(int id) => items(NotificationView.all).firstWhere((item) => item.id == id);
  NotificationReader reader() => app.container.read(notificationReaderProvider);
  int countReads() => app.api.sent('GET', '$storeInbox/unread-count').length;
  int listReads() => app.api.sent('GET', storeInbox).length;

  group('marking one read', () {
    test('shows at once in every view, sends once and then reads the count', () async {
      await open();
      final answer = Completer<FakeReply>();
      app.api.on('POST', _readOne, (_) => answer.future);
      final before = countReads();
      final target = item(3);

      final first = reader().markRead(target);
      expect(unreadIds(), [2]);
      expect([for (final row in items(NotificationView.unread)) row.id], [2]);
      expect(await reader().markRead(target), isNull);
      await pumpEventQueue();
      expect(countReads(), before);

      answer.complete(FakeReply(204, null));
      expect(await first, isNull);
      await pumpEventQueue();
      expect(app.api.sent('POST', _readOne).single.path, '$storeInbox/3/read');
      expect(countReads(), before + 1);
      expect(listReads(), 2);
    });

    test('sends nothing for an item that is read', () async {
      await open();
      final before = countReads();
      expect(await reader().markRead(item(1)), isNull);
      reader().opened(item(1));
      await pumpEventQueue();
      expect(app.api.sent('POST', _readOne), isEmpty);
      expect(countReads(), before);
    });

    test('reads the lists again and tells the failure when the API refuses', () async {
      await open();
      app.api.problem('POST', _readOne, 500, 'INTERNAL_ERROR');
      final before = countReads();

      final failure = await reader().markRead(item(3));
      await pumpEventQueue();
      expect(failure, isA<ApiFailure>().having((failure) => failure.status, 'status', 500));
      expect(listReads(), 4);
      expect(unreadIds(), [3, 2]);
      expect(countReads(), before + 1);
    });

    test('only reads the lists again when the item is gone', () async {
      await open();
      app.api.problem('POST', _readOne, 404, 'NOT_FOUND');
      final before = countReads();

      expect(await reader().markRead(item(3)), isNull);
      await pumpEventQueue();
      expect(listReads(), 4);
      expect(countReads(), before + 1);
    });

    test('tells it again when it succeeds, for a list that was read while it was on its way', () async {
      await open();
      final answer = Completer<FakeReply>();
      app.api.on('POST', _readOne, (_) => answer.future);
      app.api.problem('POST', _readOne, 404, 'NOT_FOUND');
      final second = reader().markRead(item(2));
      await pumpEventQueue();
      // This read fails, so the lists are read again, before the API has stored the other one.
      await reader().markRead(item(3));
      await pumpEventQueue();
      expect(unreadIds(), [3, 2]);

      answer.complete(FakeReply(204, null));
      expect(await second, isNull);
      await pumpEventQueue();
      expect(unreadIds(), [3]);
      expect([for (final row in items(NotificationView.unread)) row.id], [3]);
    });

    test('tells nothing when its answer ends the session while the lists are on screen', () async {
      await open();
      app.api.problem('POST', _readOne, 401, 'UNAUTHENTICATED');

      expect(await reader().markRead(item(3)), isNull);
      await pumpEventQueue();
      expect(app.container.read(accountScopeOrNullProvider), isNull);
      expect(app.container.read(notificationListProvider(NotificationView.all)).value, isNull);
    });

    test('by following its link nobody waits for it and no failure comes out', () async {
      await open();
      app.api.on('POST', _readOne, (_) => FakeReply.unreachable());

      reader().opened(item(3));
      expect(unreadIds(), [2]);
      await pumpEventQueue();
      expect(app.api.sent('POST', _readOne), hasLength(1));
      expect(unreadIds(), [3, 2]);
    });

    test('tells nothing to the next account when the person signs out meanwhile', () async {
      await open();
      final answer = Completer<FakeReply>();
      app.api.on('POST', _readOne, (_) => answer.future);
      final marking = reader().markRead(item(3));
      await pumpEventQueue();

      answerSignOut(app);
      await app.container.read(sessionControllerProvider.notifier).signOut();
      await pumpEventQueue();
      final before = app.api.requests.length;
      answer.complete(problemReply(500, 'INTERNAL_ERROR'));

      expect(await marking, isNull);
      await pumpEventQueue();
      expect(app.api.requests, hasLength(before));
    });
  });

  test('a merchant marks one and then all in the inbox of merchants', () async {
    answerItems(app, clientInbox, [itemJson(2), itemJson(1)]);
    app.api
      ..reply('GET', '$clientInbox/unread-count', {'unread': 2})
      ..on('POST', '$clientInbox/{id}/read', (_) => FakeReply(204, null))
      ..reply('POST', '$clientInbox/read-all', {'updated': 1});
    await app.signIn(AccountFamily.client);
    app
      ..watch(notificationListProvider(NotificationView.all))
      ..watch(markAllReadProvider);
    await pumpEventQueue();

    expect(await reader().markRead(item(1)), isNull);
    expect(app.api.sent('POST', '$clientInbox/{id}/read').single.path, '$clientInbox/1/read');
    expect(unreadIds(), [2]);
    await app.container.read(markAllReadProvider.notifier).markAll(items(NotificationView.all));
    expect(app.api.sent('POST', '$clientInbox/read-all').single.body, {'upToId': 2});
    expect(unreadIds(), isEmpty);
  });

  test('the feed may be closed from inside one of its events', () async {
    final feed = NotificationFeed(null);
    var heard = 0;
    feed.events.listen((_) {
      heard++;
      feed.dispose();
    });

    feed.add(const NotificationsOutdated());
    feed.add(const NotificationsOutdated());
    await pumpEventQueue();
    expect(heard, 1);
  });

  group('marking all read', () {
    ActionState<int> state() => app.container.read(markAllReadProvider);
    Future<void> markAll() => app.container.read(markAllReadProvider.notifier).markAll(items(NotificationView.all));

    test('marks up to the newest item on screen and says how many it was', () async {
      await open();
      app.watch(markAllReadProvider);
      final answer = Completer<FakeReply>();
      app.api.on('POST', _readAll, (_) => answer.future);
      final before = countReads();

      final marking = markAll();
      await pumpEventQueue();
      expect(state().isRunning, isTrue);
      expect(unreadIds(), [3, 2]);
      answer.complete(FakeReply(200, {'updated': 2}));
      await marking;
      await pumpEventQueue();

      expect(app.api.sent('POST', _readAll).single.body, {'upToId': 3});
      expect(state(), isA<ActionDone<int>>().having((done) => done.value, 'marked', 2));
      expect(unreadIds(), isEmpty);
      expect(items(NotificationView.unread), isEmpty);
      expect(countReads(), before + 1);
    });

    test('sends nothing for an empty list', () async {
      await open();
      app.watch(markAllReadProvider);
      await app.container.read(markAllReadProvider.notifier).markAll(const []);
      expect(app.api.sent('POST', _readAll), isEmpty);
      expect(state(), isA<ActionIdle<int>>());
    });

    test('keeps the list as it was when it fails', () async {
      await open();
      app.watch(markAllReadProvider);
      app.api.problem('POST', _readAll, 500, 'INTERNAL_ERROR');

      await markAll();
      await pumpEventQueue();
      expect(state().failure, isA<ApiFailure>());
      expect(unreadIds(), [3, 2]);
      expect(listReads(), 2);
    });
  });
}
