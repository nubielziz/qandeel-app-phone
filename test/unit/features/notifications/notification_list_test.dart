import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/application/notification_controllers.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/notifications/domain/notification_list.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'inbox_harness.dart';

final _now = DateTime.utc(2026, 12, 7, 12);

void main() {
  late TestApp app;
  late Streams streams;
  late List<LiveEvent> notices;

  setUp(() {
    app = TestApp(clock: () => _now);
    streams = Streams(app);
    notices = [];
  });

  /// Signs in, listens to the feed as the app does, and opens a list.
  Future<void> open(AccountFamily family, {NotificationView view = NotificationView.all}) async {
    await app.signIn(family);
    app.container.read(liveBusProvider).events.listen(notices.add);
    app.watch(notificationFeedProvider);
    app.watch(notificationListProvider(view));
    await pumpEventQueue();
  }

  PagedState<NotificationItem> shown([NotificationView view = NotificationView.all]) =>
      app.container.read(notificationListProvider(view)).requireValue;
  List<int> ids([NotificationView view = NotificationView.all]) => [for (final item in shown(view).items) item.id];
  Future<void> deliver(void Function() send) async {
    send();
    await pumpEventQueue();
  }

  group('the list', () {
    test('reads 20 a page from the inbox of the account family, unread only in the unread view', () async {
      answerItems(app, clientInbox, [itemJson(2), itemJson(1)]);
      await open(AccountFamily.client);
      app.watch(notificationListProvider(NotificationView.unread));
      await pumpEventQueue();

      expect(
        [for (final request in app.api.sent('GET', clientInbox)) request.query],
        [
          {
            '_start': ['0'],
            '_end': ['20'],
          },
          {
            '_start': ['0'],
            '_end': ['20'],
            'unread': ['true'],
          },
        ],
      );
      expect(ids(), [2, 1]);
      expect(app.api.sent('GET', storeInbox), isEmpty);
    });

    test('takes a live item at its place, replaces one it shows and counts it once', () async {
      answerItems(app, storeInbox, [itemJson(2), itemJson(1)]);
      await open(AccountFamily.store);

      await deliver(() => streams.created(itemJson(3)));
      expect(ids(), [3, 2, 1]);
      expect(shown().total, 3);

      await deliver(() => streams.created(itemJson(3, title: 'Again')));
      await deliver(
        () => streams.send('ticket.message.created', {
          'message': {'id': 1},
        }),
      );
      await deliver(() => streams.created(itemJson(2, title: 'Changed')));
      expect(ids(), [3, 2, 1]);
      expect(shown().items[1].title, 'Changed');
      expect(shown().total, 3);
    });

    test('marks what another device read, keeping the time of what was read before', () async {
      answerItems(app, storeInbox, [itemJson(3), itemJson(2), itemJson(1, readAt: '2026-12-06T09:00:00.000Z')]);
      await open(AccountFamily.store);

      await deliver(() => streams.read(ids: [3, 1]));
      expect([for (final item in shown().items) item.readAt], [_now, null, DateTime.utc(2026, 12, 6, 9)]);

      await deliver(() => streams.read(all: true));
      expect(shown().items.map((item) => item.isUnread), everyElement(isFalse));
    });

    test('drops what was read from the unread view and keeps the total right', () async {
      answerItems(app, storeInbox, [itemJson(3), itemJson(2)]);
      await open(AccountFamily.store, view: NotificationView.unread);

      await deliver(() => streams.created(itemJson(4, readAt: '2026-12-07T11:00:00.000Z')));
      await deliver(() => streams.read(ids: [3]));
      expect(ids(NotificationView.unread), [2]);
      expect(shown(NotificationView.unread).total, 1);
      expect(app.api.sent('GET', storeInbox), hasLength(1));
    });

    test('reads the unread view again when everything was read and some of it was not loaded', () async {
      answerItems(app, storeInbox, [itemJson(30), itemJson(29)], total: 40);
      await open(AccountFamily.store, view: NotificationView.unread);

      answerItems(app, storeInbox, const []);
      await deliver(() => streams.read(all: true));
      expect(ids(NotificationView.unread), isEmpty);
      expect(shown(NotificationView.unread).total, 0);
      expect(shown(NotificationView.unread).hasMore, isFalse);
    });

    test('loads the next page after an item arrived meanwhile, with nothing doubled or lost', () async {
      answerItems(app, storeInbox, [itemJson(5), itemJson(4)], total: 4);
      await open(AccountFamily.store);
      final page = Completer<FakeReply>();
      app.api.on('GET', storeInbox, (_) => page.future);
      final loading = app.container.read(notificationListProvider(NotificationView.all).notifier).loadMore();
      await pumpEventQueue();

      await deliver(() => streams.created(itemJson(6)));
      expect(ids(), [6, 5, 4]);

      // The new item pushed the rows down by one, so the page repeats the last row of the one before.
      page.complete(FakeReply(200, [itemJson(4), itemJson(3)], {'x-total-count': '5'}));
      await loading;
      expect(ids(), [6, 5, 4, 3]);
      expect(app.api.requests.last.query['_start'], ['2']);
    });

    test('is read again after a resync and a reconnect, and keeps its rows meanwhile', () async {
      answerItems(app, storeInbox, [itemJson(1)]);
      await open(AccountFamily.store);
      await deliver(streams.ready);
      expect(app.api.sent('GET', storeInbox), hasLength(1));

      final page = Completer<FakeReply>();
      app.api.on('GET', storeInbox, (_) => page.future);
      await deliver(() => streams.send('resync', {'topics': <String>[]}));
      expect(app.api.sent('GET', storeInbox), hasLength(2));
      expect(ids(), [1]);
      page.complete(FakeReply(200, [itemJson(2), itemJson(1)], {'x-total-count': '2'}));
      await pumpEventQueue();
      expect(ids(), [2, 1]);

      await deliver(() => streams.ready(resumed: true));
      expect(app.api.sent('GET', storeInbox), hasLength(3));
      expect(notices.whereType<LiveResync>(), hasLength(2));
    });

    test('is read again as long as it is, with what arrived by itself, at most 100 at once', () async {
      var newest = 100;
      app.api.on('GET', storeInbox, (request) => pageOf([for (var id = newest; id > 0; id--) itemJson(id)], request));
      await open(AccountFamily.store);
      await deliver(streams.ready);
      for (var page = 1; page < 4; page++) {
        await app.container.read(notificationListProvider(NotificationView.all).notifier).loadMore();
      }
      while (newest < 125) {
        streams.created(itemJson(++newest));
      }
      await pumpEventQueue();
      final onScreen = [for (var id = 125; id > 20; id--) id];
      expect(ids(), onScreen);

      final before = app.api.sent('GET', storeInbox).length;
      await deliver(() => streams.send('resync', {'topics': <String>[]}));
      expect(ids(), onScreen);
      expect(
        [
          for (final request in app.api.sent('GET', storeInbox).skip(before))
            (request.query['_start']!.single, request.query['_end']!.single),
        ],
        [('0', '100'), ('100', '105')],
      );
    });

    test('keeps what arrived and what was read while it was read again, over the older answer', () async {
      answerItems(app, storeInbox, [itemJson(3), itemJson(2)]);
      await open(AccountFamily.store);
      app.watch(notificationListProvider(NotificationView.unread));
      await pumpEventQueue();
      final pages = [Completer<FakeReply>(), Completer<FakeReply>()];
      var asked = 0;
      app.api.on('GET', storeInbox, (_) => pages[asked++].future);
      await deliver(() => streams.send('resync', {'topics': <String>[]}));

      await deliver(() => streams.created(itemJson(4)));
      await deliver(() => streams.read(ids: [3]));
      // Each answer was made before both.
      for (final page in pages) {
        page.complete(FakeReply(200, [itemJson(3), itemJson(2)], {'x-total-count': '2'}));
      }
      await pumpEventQueue();

      expect(ids(), [4, 3, 2]);
      expect([for (final item in shown().items) item.isUnread], [true, false, true]);
      expect(shown().total, 3);
      expect(ids(NotificationView.unread), [4, 2]);
      expect(shown(NotificationView.unread).total, 2);
    });

    /// An unread inbox of items 60 to 1 that pages like the API, without the ids in [stored].
    FakeReply unreadPage(SentRequest request, Set<int> stored) {
      final rows = [
        for (var id = 60; id > 0; id--)
          if (!stored.contains(id)) itemJson(id),
      ];
      final start = int.parse(request.query['_start']!.single);
      final end = int.parse(request.query['_end']!.single);
      return FakeReply(200, rows.sublist(min(start, rows.length), min(end, rows.length)), {
        'x-total-count': '${rows.length}',
      });
    }

    Future<void> loadToTheEnd() async {
      final list = app.container.read(notificationListProvider(NotificationView.unread).notifier);
      while (shown(NotificationView.unread).hasMore) {
        await list.loadMore();
      }
    }

    final allButItem55 = [
      for (var id = 60; id > 0; id--)
        if (id != 55) id,
    ];

    test('misses no unread row when a page is answered before the API stored a read shown here', () async {
      final stored = <int>{};
      app.api.on('GET', storeInbox, (request) => unreadPage(request, stored));
      app.api.on('GET', '$storeInbox/unread-count', (_) => FakeReply(200, {'unread': 59}));
      final post = Completer<FakeReply>();
      app.api.on('POST', '$storeInbox/{id}/read', (_) => post.future);
      await open(AccountFamily.store, view: NotificationView.unread);

      final item = shown(NotificationView.unread).items.firstWhere((item) => item.id == 55);
      final marking = app.container.read(notificationReaderProvider).markRead(item);
      await app.container.read(notificationListProvider(NotificationView.unread).notifier).loadMore();
      stored.add(55);
      post.complete(FakeReply(204, null));
      await marking;
      await loadToTheEnd();

      expect(ids(NotificationView.unread), allButItem55);
      expect(shown(NotificationView.unread).total, 59);
    });

    test('misses no unread row when a row above was read while the next page was on its way', () async {
      final stored = <int>{};
      app.api.on('GET', storeInbox, (request) => unreadPage(request, stored));
      await open(AccountFamily.store, view: NotificationView.unread);
      final answer = Completer<void>();
      app.api.on('GET', storeInbox, (request) async {
        await answer.future;
        return unreadPage(request, stored);
      });
      final loading = app.container.read(notificationListProvider(NotificationView.unread).notifier).loadMore();
      await pumpEventQueue();

      // Read on another device, and stored before the page was answered.
      stored.add(55);
      await deliver(() => streams.read(ids: [55]));
      answer.complete();
      await loading;
      await loadToTheEnd();

      expect(ids(NotificationView.unread), allButItem55);
      expect(shown(NotificationView.unread).total, 59);
    });

    test('takes what was read while the next page was on its way', () async {
      answerItems(app, storeInbox, [itemJson(5), itemJson(4)], total: 4);
      await open(AccountFamily.store);
      final page = Completer<FakeReply>();
      app.api.on('GET', storeInbox, (_) => page.future);
      final loading = app.container.read(notificationListProvider(NotificationView.all).notifier).loadMore();
      await pumpEventQueue();

      await deliver(() => streams.read(all: true, upToId: 3));
      page.complete(FakeReply(200, [itemJson(3), itemJson(2)], {'x-total-count': '4'}));
      await loading;
      expect([for (final item in shown().items) item.isUnread], [true, true, false, false]);
      expect(shown().hasMore, isFalse);
    });

    test('shows nothing before its first page is there, which then takes what came meanwhile', () async {
      final page = Completer<FakeReply>();
      app.api.on('GET', storeInbox, (_) => page.future);
      await open(AccountFamily.store);

      await deliver(() => streams.created(itemJson(9)));
      await deliver(() => streams.read(ids: [1]));
      expect(app.container.read(notificationListProvider(NotificationView.all)), isA<AsyncLoading<Object?>>());

      page.complete(FakeReply(200, [itemJson(1)], {'x-total-count': '1'}));
      await pumpEventQueue();
      expect(ids(), [9, 1]);
      expect([for (final item in shown().items) item.isUnread], [true, false]);
      expect(shown().total, 2);
    });

    test('reads the unread view again when everything was read during its first page', () async {
      final page = Completer<FakeReply>();
      app.api.on('GET', storeInbox, (_) => page.future);
      answerItems(app, storeInbox, const []);
      await open(AccountFamily.store, view: NotificationView.unread);

      await deliver(() => streams.read(all: true));
      page.complete(FakeReply(200, [itemJson(30), itemJson(29)], {'x-total-count': '40'}));
      await pumpEventQueue();
      expect(ids(NotificationView.unread), isEmpty);
      expect(shown(NotificationView.unread).total, 0);
    });

    test('keeps nothing of an account after a sign-out, and another account reads its own', () async {
      answerItems(app, storeInbox, [itemJson(1)]);
      await open(AccountFamily.store);
      answerSignOut(app);
      await app.container.read(sessionControllerProvider.notifier).signOut();
      await pumpEventQueue();

      final signedOut = app.container.read(notificationListProvider(NotificationView.all));
      expect(signedOut.value, isNull);
      expect(signedOut.error, isA<ApiFailure>());

      answerItems(app, clientInbox, [itemJson(7)]);
      await app.signIn(AccountFamily.client, account: {'id': 99});
      await pumpEventQueue();
      expect(ids(), [7]);
      await deliver(() => streams.created(itemJson(8)));
      expect(ids(), [8, 7]);
    });
  });

  group('the feed', () {
    test(
      'listened to from the start, tells the app about every new item, live or repeated, with no list open',
      () async {
        app.watch(notificationFeedProvider);
        app.container.read(liveBusProvider).events.listen(notices.add);
        await app.signIn(AccountFamily.store);
        await pumpEventQueue();

        await deliver(() => streams.created(itemJson(1, category: 'raffle', link: null)));
        await deliver(() => streams.created(itemJson(2), live: false));
        await deliver(() => streams.read(ids: [1]));
        await deliver(() => streams.send('unread.changed', {'unread': 1}));
        await deliver(
          () => streams.send('notification.created', {
            'item': {'id': 3},
          }),
        );
        await deliver(() => streams.send('resync', {'topics': <String>[]}));

        expect(notices, hasLength(3));
        expect(
          notices.first,
          isA<LiveNotice>()
              .having((notice) => notice.category, 'category', 'raffle')
              .having((notice) => notice.event, 'event', 'order.completed')
              .having((notice) => notice.link, 'link', isNull),
        );
        expect((notices[1] as LiveNotice).link, '/account/orders');
        expect(notices.last, isA<LiveResync>());
      },
    );
  });
}
