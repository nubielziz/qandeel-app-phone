import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/device/app_lock.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/application/notification_controllers.dart';
import 'package:imei_hub/features/notifications/domain/notification_list.dart';
import 'package:imei_hub/features/notifications/presentation/notifications_page.dart';
import 'package:imei_hub/features/notifications/presentation/notifications_row.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart' hide LockState;

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'inbox_answers.dart';

Widget _page() => const NotificationsPage();

const _name = 'Griffin-Unlocker Create New Account 6 Months';

/// A price notice of several services, of which one got dearer and one has no page.
Map<String, Object?> _prices(int id, {int services = 7}) => {
  ...itemJson(
    id,
    category: 'price',
    title: 'Prices of services you buy changed',
    body: '7 prices',
    link: '/services',
    createdAt: '2026-11-09T12:00:00.000Z',
    event: 'service.price_changed',
  ),
  'prices': [
    priceJson(1, _name),
    priceJson(2, 'Samsung USA unlock', slug: 'samsung-usa-unlock', before: '12.0000', now: '13.5000'),
    priceJson(3, 'iCloud status check', slug: null, before: '0.9000', now: '0.8000'),
    priceJson(4, 'Xiaomi account check', slug: 'xiaomi-account-check'),
    priceJson(5, 'Motorola unlock code', slug: 'motorola-unlock-code'),
  ],
  'pricesTotal': services,
};

/// Plain unread rows, the newest first.
List<Map<String, Object?>> _many(int count) => [
  for (var id = count; id > 0; id--)
    itemJson(id, title: 'Item $id.', createdAt: DateTime.utc(2026, 11, 9, 0, id).toIso8601String()),
];

/// What a screen reader says of a whole row, for which a test keeps the semantics on.
bool _isUnread(LiveScreen screen, String title) =>
    screen.tester.getSemantics(find.text(title)).label.split('\n').contains('Unread');

Finder _button(String label) => find.byWidgetPredicate((widget) => widget is AppIconButton && widget.label == label);

void main() {
  setUpAll(loadAppFont);

  screenPictures(
    'alerts_inbox',
    prepare: (screen) async {
      prepareInbox(screen, items: boardItems);
      await screen.signIn(AccountFamily.client);
    },
    page: _page,
  );

  screenPictures(
    'alerts_empty',
    prepare: (screen) async {
      prepareInbox(screen, items: const [], family: AccountFamily.store);
      await screen.signIn(AccountFamily.store);
    },
    page: _page,
  );

  screenPictures(
    'alerts_caught_up',
    prepare: (screen) async {
      prepareInbox(screen, items: boardItems.sublist(3));
      await screen.signIn(AccountFamily.client);
    },
    page: _page,
    after: (screen) => screen.tap(find.text('Unread')),
  );

  screenPictures(
    'alerts_offline',
    prepare: (screen) async {
      prepareInbox(screen, items: null);
      await screen.signIn(AccountFamily.client);
    },
    page: _page,
  );

  screenPictures(
    'alerts_loading',
    prepare: (screen) async {
      prepareInbox(screen, items: const []);
      await screen.signIn(AccountFamily.client);
      screen.api.on('GET', clientInbox, (_) => Completer<FakeReply>().future);
    },
    page: _page,
    after: (screen) async {
      await screen.tap(find.text('Unread'));
      await screen.pass();
    },
  );

  screenPictures(
    'alerts_prices',
    prepare: (screen) async {
      prepareInbox(
        screen,
        items: [
          _prices(9),
          itemJson(
            8,
            category: 'something_new',
            title: 'A notice of a kind the app does not know yet, with a title of two lines',
            body: 'First line.\nSecond line.',
            createdAt: '2026-11-07T09:05:00.000Z',
            event: null,
          ),
        ],
        unread: 100,
      );
      await screen.signIn(AccountFamily.client);
    },
    page: _page,
    after: (screen) => screen.tap(find.text('Show 2 more')),
  );

  Future<Streams> open(
    LiveScreen screen, {
    required List<Map<String, Object?>>? items,
    AccountFamily family = AccountFamily.client,
    int? unread,
  }) async {
    final streams = prepareInbox(screen, items: items, family: family, unread: unread);
    // The lock stands over every page of the app, so it is there before the sign-in.
    screen.container.listen(appLockProvider, (_, _) {});
    await screen.signIn(family);
    await screen.show(_page());
    return streams;
  }

  for (final family in AccountFamily.values) {
    testScreen('a tap marks a notification of a ${family.name} account read and follows its link', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      await open(screen, items: boardItems, family: family);
      screen.api.on('POST', '${inboxOf(family)}/{id}/read', (_) => FakeReply(204, null));
      expect(_isUnread(screen, 'Deposit approved'), isFalse);
      expect(_isUnread(screen, 'Order #2479 is completed'), isTrue);
      await screen.tap(find.text('Order #2479 is completed'));
      expect(screen.api.sent('POST', '${inboxOf(family)}/{id}/read').single.path, '${inboxOf(family)}/45/read');
      expect(screen.routes.visited, [const AppDestination.order('2479')]);
      expect(_isUnread(screen, 'Order #2479 is completed'), isFalse);
      semantics.dispose();
    });
  }

  testScreen('a read notification still leads on, and tells the API nothing', (screen) async {
    await open(screen, items: boardItems);
    await screen.tap(find.text('Deposit approved'));
    expect(screen.routes.visited, [const AppDestination.wallet()]);
    expect(screen.api.sent('POST', '$clientInbox/{id}/read'), isEmpty);
  });

  testScreen('without a link a tap only marks it read, and says when that failed', (screen) async {
    final semantics = screen.tester.ensureSemantics();
    await open(screen, items: [itemJson(3, title: 'Planned work tonight', link: null, event: null)]);
    screen.api
      ..on('POST', '$clientInbox/{id}/read', (_) => FakeReply.unreachable())
      ..on('POST', '$clientInbox/{id}/read', (_) => FakeReply(204, null));
    await screen.tap(find.text('Planned work tonight'));
    await screen.pass();
    expect(find.textContaining('Could not reach the server'), findsOneWidget);
    expect(_isUnread(screen, 'Planned work tonight'), isTrue);
    await screen.tap(find.text('Planned work tonight'));
    expect(_isUnread(screen, 'Planned work tonight'), isFalse);
    // Nothing is left to do with it.
    await screen.tap(find.text('Planned work tonight'));
    expect(screen.api.sent('POST', '$clientInbox/{id}/read'), hasLength(2));
    expect(screen.routes.visited, isEmpty);
    semantics.dispose();
  });

  testScreen('a link to this very page opens no second one', (screen) async {
    await open(
      screen,
      items: [itemJson(3, title: 'Look here', link: '/account/notifications', event: null)],
    );
    screen.api.on('POST', '$clientInbox/{id}/read', (_) => FakeReply(204, null));
    await screen.tap(find.text('Look here'));
    expect(screen.api.sent('POST', '$clientInbox/{id}/read'), hasLength(1));
    expect(screen.routes.visited, isEmpty);
  });

  testScreen('one price leads to its service, several each to their own', (screen) async {
    await open(screen, items: [_prices(50), ...boardItems]);
    screen.api.on('POST', '$clientInbox/{id}/read', (_) => FakeReply(204, null));
    await screen.tap(find.text('Samsung USA unlock'));
    // A service without a page leads to where the notice does.
    await screen.tap(find.text('iCloud status check'));
    await screen.tap(find.text('A service you buy costs less'));
    expect(screen.routes.visited, [
      const AppDestination.service('samsung-usa-unlock'),
      const AppDestination.services(),
      const AppDestination.service('griffin-unlocker-6-months'),
    ]);
    expect(find.text('Xiaomi account check'), findsNothing);
    await screen.tap(find.text('Show 2 more'));
    expect(find.text('Xiaomi account check'), findsOneWidget);
    expect(find.text('And 2 more on the services page'), findsOneWidget);
  });

  testScreen('opened prices stay open while the person reads further down', (screen) async {
    await open(screen, items: [_prices(50), ..._many(20)]);
    await screen.tap(find.text('Show 2 more'));
    await screen.tester.drag(find.byType(ListView), const Offset(0, -1600));
    await screen.pass();
    await screen.tester.drag(find.byType(ListView), const Offset(0, 1600));
    await screen.pass();
    expect(find.text('Motorola unlock code'), findsOneWidget);
  });

  testScreen('prices are read out in words', (screen) async {
    final semantics = screen.tester.ensureSemantics();
    await open(screen, items: [_prices(50)]);
    expect(find.bySemanticsLabel(RegExp(r'Was \$36\.50, now \$33\.70, 8% lower')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Was \$12\.00, now \$13\.50, 13% higher')), findsOneWidget);
    semantics.dispose();
  });

  testScreen('prices are buttons of their own in a notice that leads nowhere itself', (screen) async {
    final semantics = screen.tester.ensureSemantics();
    final notice = {..._prices(50), 'link': null, 'readAt': '2026-11-09T13:00:00.000Z'};
    await open(screen, items: [notice]);
    final price = screen.tester.getSemantics(find.text('Samsung USA unlock'));
    expect(price.label, isNot(contains('Prices of services you buy changed')));
    expect(price.flagsCollection.isButton, isTrue);
    semantics.dispose();
  });

  testScreen('all are marked read up to the newest on screen, once', (screen) async {
    await open(screen, items: boardItems);
    final answer = Completer<FakeReply>();
    screen.api
      ..on('POST', '$clientInbox/read-all', (_) => answer.future)
      ..reply('GET', '$clientInbox/unread-count', {'unread': 0});
    await screen.tap(_button('Mark all as read'));
    expect(screen.tester.widget<AppIconButton>(_button('Mark all as read')).onTap, isNull);
    answer.complete(FakeReply(200, {'updated': 3}));
    await screen.settle();
    expect(screen.api.sent('POST', '$clientInbox/read-all').single.body, {'upToId': 45});
    expect(find.text('3 marked as read'), findsOneWidget);
    expect(find.text('3'), findsNothing);
    expect(screen.tester.widget<AppIconButton>(_button('Mark all as read')).onTap, isNull);
  });

  testScreen('one that waits above the rows on screen is not marked read with them', (screen) async {
    final streams = await open(screen, items: _many(20));
    await screen.tester.drag(find.byType(ListView), const Offset(0, -600));
    await screen.pass();
    streams.created(itemJson(21, title: 'Item 21.', createdAt: '2026-11-09T17:44:00.000Z'), unread: 21);
    await screen.pass();
    screen.api
      ..reply('POST', '$clientInbox/read-all', {'updated': 20})
      ..reply('GET', '$clientInbox/unread-count', {'unread': 1});
    await screen.tap(_button('Mark all as read'));
    expect(screen.api.sent('POST', '$clientInbox/read-all').single.body, {'upToId': 20});
  });

  testScreen('marking all says when it failed, and can be tried again', (screen) async {
    await open(screen, items: boardItems);
    screen.api.on('POST', '$clientInbox/read-all', (_) => FakeReply.unreachable());
    await screen.tap(_button('Mark all as read'));
    await screen.pass();
    expect(find.textContaining('Could not reach the server'), findsOneWidget);
    expect(screen.tester.widget<AppIconButton>(_button('Mark all as read')).onTap, isNotNull);
  });

  testScreen('one that arrives slides in on top, counts and is read out', (screen) async {
    final streams = await open(screen, items: boardItems);
    final before = screen.tester.getTopLeft(find.text('Order #2479 is completed')).dy;
    streams.created(
      itemJson(46, title: 'Invoice 91 is paid', createdAt: '2026-11-09T17:44:00.000Z', event: 'invoice.paid'),
      unread: 4,
    );
    await screen.tester.runAsync(pumpEventQueue);
    await screen.tester.pump();
    await screen.tester.pump(const Duration(milliseconds: 60));
    final during = screen.tester.getTopLeft(find.text('Order #2479 is completed')).dy;
    await screen.pass();
    final after = screen.tester.getTopLeft(find.text('Order #2479 is completed')).dy;
    expect(during, inExclusiveRange(before, after));
    expect(screen.tester.getTopLeft(find.text('Invoice 91 is paid')).dy, closeTo(before, 0.5));
    expect(find.text('4'), findsOneWidget);
    expect(screen.tester.takeAnnouncements().single.message, 'New notification: Invoice 91 is paid');
  });

  for (final live in [true, false]) {
    var now = testNow;
    testScreen('locked, one that ${live ? 'arrives' : 'comes with the read after the return'} is not read out', (
      screen,
    ) async {
      final streams = await open(screen, items: boardItems);
      screen.container.read(phoneSettingsProvider);
      await screen.pass();
      screen.container.read(phoneSettingsProvider.notifier).change((settings) => settings.copyWith(unlock: true));
      final activity = screen.container.read(appActiveProvider.notifier)..report(active: false);
      now = now.add(const Duration(minutes: 5));
      // The live stream comes back as well.
      await screen.tester.runAsync(() async {
        activity.report(active: true);
        await pumpEventQueue();
        streams.ready(resumed: true);
      });
      await screen.pass();
      expect(screen.container.read(appLockProvider), LockState.locked);

      final item = itemJson(46, title: 'Invoice 91 is paid', createdAt: '2026-11-09T17:44:00.000Z');
      if (live) {
        streams.created(item);
      } else {
        prepareInbox(screen, items: [item, ...boardItems]);
        await screen.tester.runAsync(
          screen.container.read(notificationListProvider(NotificationView.all).notifier).refresh,
        );
      }
      await screen.pass();
      expect(find.text('Invoice 91 is paid'), findsOneWidget);
      expect(screen.tester.takeAnnouncements(), isEmpty);
    }, clock: () => now);
  }

  testScreen('without motion one that arrives is simply on top', (screen) async {
    final streams = await open(screen, items: boardItems);
    final before = screen.tester.getTopLeft(find.text('Order #2479 is completed')).dy;
    streams.created(itemJson(46, title: 'Invoice 91 is paid', createdAt: '2026-11-09T17:44:00.000Z'), unread: 4);
    await screen.pass(50);
    expect(screen.tester.getTopLeft(find.text('Invoice 91 is paid')).dy, closeTo(before, 0.5));
  }, stillMotion: true);

  testScreen('the first one takes the place of the empty page', (screen) async {
    final streams = await open(screen, items: const []);
    streams.created(itemJson(1, title: 'Welcome'));
    await screen.pass();
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('No notifications yet'), findsNothing);
  });

  testScreen('one that arrives while the person reads further down moves nothing', (screen) async {
    final streams = await open(screen, items: _many(20));
    await screen.tester.drag(find.byType(ListView), const Offset(0, -600));
    await screen.pass();
    final row = find.text('Item 12.');
    final before = screen.tester.getTopLeft(row).dy;
    streams.created(itemJson(21, title: 'Item 21.', createdAt: '2026-11-09T17:44:00.000Z'), unread: 21);
    await screen.pass();
    expect(screen.tester.getTopLeft(row).dy, closeTo(before, 0.5));
    expect(find.text('21'), findsOneWidget);
    // Pulled past the top the list is read again too, now with the new one.
    screen.api.on(
      'GET',
      clientInbox,
      (request) =>
          pageReply(request, [itemJson(21, title: 'Item 21.', createdAt: '2026-11-09T17:44:00.000Z'), ..._many(20)]),
    );
    await screen.tester.drag(find.byType(ListView), const Offset(0, 2000));
    await screen.settle();
    expect(find.text('Item 21.'), findsOneWidget);
    expect(
      screen.tester.getTopLeft(find.text('Item 21.')).dy,
      lessThan(screen.tester.getTopLeft(find.text('Item 20.')).dy),
    );
  });

  testScreen('one that waits shows when the rows above it are gone', (screen) async {
    final streams = await open(screen, items: _many(20));
    await screen.tap(find.text('Unread'));
    await screen.tester.drag(find.byType(ListView), const Offset(0, -600));
    await screen.pass();
    final newest = itemJson(21, title: 'Item 21.', createdAt: '2026-11-09T17:44:00.000Z');
    streams.created(newest, unread: 21);
    await screen.pass();
    expect(find.text('Item 21.'), findsNothing);
    screen.api.on('GET', clientInbox, (request) => pageReply(request, [newest]));
    streams.read(all: true, upToId: 20, unread: 1);
    await screen.pass();
    expect(find.text('Item 21.'), findsOneWidget);
    expect(find.text('Item 12.'), findsNothing);
  });

  testScreen('older ones load before the end is there, and a failure can be tried again', (screen) async {
    final items = _many(45);
    prepareInbox(screen, items: items);
    var broken = true;
    screen.api.on(
      'GET',
      clientInbox,
      (request) => broken ? problemReply(500, 'INTERNAL_ERROR') : pageReply(request, items),
    );
    await screen.signIn(AccountFamily.client);
    await screen.show(_page());
    await screen.tester.drag(find.byType(ListView), const Offset(0, -3000));
    await screen.settle();
    // One that failed is not asked for again with every move of the finger.
    expect(screen.api.sent('GET', clientInbox), hasLength(2));
    broken = false;
    await screen.tap(find.text('Try again'));
    await screen.tester.drag(find.byType(ListView), const Offset(0, -6000));
    await screen.settle();
    await screen.tester.drag(find.byType(ListView), const Offset(0, -6000));
    await screen.settle();
    expect(find.text('Item 1.'), findsOneWidget);
    expect(find.text('Yesterday'), findsNothing);
  });

  testScreen('a pull reads the list and the count again', (screen) async {
    await open(screen, items: boardItems);
    screen.api
      ..on('GET', clientInbox, (request) => pageReply(request, [itemJson(46, title: 'Welcome back'), ...boardItems]))
      ..reply('GET', '$clientInbox/unread-count', {'unread': 4});
    await screen.tester.drag(find.byType(ListView), const Offset(0, 400));
    await screen.settle();
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
  });

  testScreen('a pull that fails keeps the list', (screen) async {
    await open(screen, items: boardItems);
    screen.api.on('GET', clientInbox, (_) => FakeReply.unreachable());
    await screen.tester.drag(find.byType(ListView), const Offset(0, 400));
    await screen.settle();
    expect(find.textContaining('Could not reach the server'), findsOneWidget);
    expect(find.text('Order #2479 is completed'), findsOneWidget);
  });

  testScreen('the unread ones have their own list, and read ones leave it', (screen) async {
    await open(screen, items: boardItems);
    await screen.tap(find.text('Unread'));
    expect(find.text('Support replied to ticket 318'), findsOneWidget);
    expect(find.text('Deposit approved'), findsNothing);
    screen.api
      ..reply('POST', '$clientInbox/read-all', {'updated': 3})
      ..on('GET', clientInbox, (request) => pageReply(request, const []));
    await screen.tap(_button('Mark all as read'));
    await screen.settle();
    expect(find.text('You are all caught up'), findsOneWidget);
    await screen.tap(find.text('All'));
    expect(find.text('Deposit approved'), findsOneWidget);
  });

  testScreen('an inbox that could not be read is read again', (screen) async {
    await open(screen, items: null);
    screen.api.on('GET', clientInbox, (request) => pageReply(request, boardItems));
    await screen.tap(find.text('Try again'));
    await screen.settle();
    expect(find.text('Order #2479 is completed'), findsOneWidget);
  });

  testScreen('only an account with such settings has the way to them', (screen) async {
    await open(screen, items: boardItems);
    await screen.tap(_button('Notification settings'));
    expect(screen.routes.visited, [const AppDestination.notificationPreferences()]);
  });

  testScreen('nothing of an account stays after it is signed out', (screen) async {
    await open(screen, items: boardItems, family: AccountFamily.store);
    expect(_button('Notification settings'), findsNothing);
    screen.api.on('POST', '/store/v1/auth/logout', (_) => FakeReply(204, null));
    unawaited(screen.container.read(sessionControllerProvider.notifier).signOut());
    await screen.settle();
    expect(find.byType(NotificationRow), findsNothing);
  });
}
