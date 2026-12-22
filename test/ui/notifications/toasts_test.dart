import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/device/app_lock.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/presentation/notification_toasts.dart';
import 'package:imei_hub/features/notifications/presentation/notifications_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'inbox_answers.dart';

/// Some page of the app, under the toasts.
Widget _app() => const NotificationToasts(
  child: AppPage(bar: TopBar('Wallet'), child: SizedBox.expand()),
);

void main() {
  setUpAll(loadAppFont);

  Future<Streams> open(LiveScreen screen, {AccountFamily family = AccountFamily.client, Widget? page}) async {
    final streams = prepareInbox(screen, items: boardItems, family: family);
    await screen.signIn(family);
    await screen.show(page ?? _app());
    return streams;
  }

  late Streams pictured;
  screenPictures(
    'alerts_toast',
    prepare: (screen) async {
      pictured = prepareInbox(screen, items: const []);
      await screen.signIn(AccountFamily.client);
    },
    page: _app,
    after: (screen) async {
      pictured.created(
        itemJson(50, title: 'Order #2479 is completed', body: 'Full GSX Check. The result is ready to copy.'),
      );
      await screen.pass();
    },
  );

  for (final family in AccountFamily.values) {
    testScreen('a ${family.name} account is told what arrived, with a way to it', (screen) async {
      final streams = await open(screen, family: family);
      streams.created(itemJson(50, title: 'Deposit approved', body: r'$250.00 was added.', link: '/account/wallet'));
      await screen.pass();
      expect(find.text('Deposit approved\n\$250.00 was added.'), findsOneWidget);
      await screen.tap(find.text('View'));
      expect(screen.routes.visited, [const AppDestination.wallet()]);
      expect(find.text('View'), findsNothing);
    });
  }

  testScreen('one without a link or a text leads to the notifications', (screen) async {
    final streams = await open(screen);
    streams.created(itemJson(50, title: 'Planned work tonight', body: '', link: null));
    await screen.pass();
    expect(find.text('Planned work tonight'), findsOneWidget);
    await screen.tap(find.text('View'));
    expect(screen.routes.visited, [const AppDestination.notifications()]);
  });

  testScreen('several at once become one number', (screen) async {
    final streams = await open(screen);
    for (var id = 50; id < 54; id++) {
      streams.created(itemJson(id));
    }
    await screen.pass();
    expect(find.textContaining('Item 50'), findsOneWidget);
    await screen.pass(3000);
    expect(find.text('3 new notifications'), findsOneWidget);
    await screen.tap(find.text('View'));
    expect(screen.routes.visited, [const AppDestination.notifications()]);
  });

  testScreen('what only comes late, after a reconnect, is not told', (screen) async {
    final streams = await open(screen);
    streams.created(itemJson(50), live: false);
    await screen.pass();
    expect(find.text('View'), findsNothing);
  });

  testScreen('the open notifications show it themselves, and a page over them does not', (screen) async {
    final streams = await open(screen, page: const NotificationToasts(child: NotificationsPage()));
    streams.created(itemJson(50, title: 'First', createdAt: '2026-11-09T17:44:00.000Z'));
    await screen.pass();
    expect(find.text('First'), findsOneWidget);
    expect(find.text('View'), findsNothing);
    unawaited(
      Navigator.of(screen.tester.element(find.byType(NotificationsPage))).push(
        MaterialPageRoute<void>(
          builder: (_) => const AppPage(bar: TopBar('Wallet'), child: SizedBox.expand()),
        ),
      ),
    );
    await screen.settle();
    streams.created(itemJson(51, title: 'Second', body: '', createdAt: '2026-11-09T17:44:30.000Z'));
    await screen.pass();
    expect(find.text('Second'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);
  });

  testScreen('nothing is told while the app is locked', (screen) async {
    final streams = prepareInbox(screen, items: boardItems);
    await screen.signIn(AccountFamily.client);
    screen.owner.answer = OwnerAnswer.dismissed;
    screen.container.read(phoneSettingsProvider.notifier).change((settings) => settings.copyWith(unlock: true));
    await screen.show(const NotificationToasts(child: AppLockGate(child: SizedBox.expand())));
    expect(find.text('IMEI-HUB is locked'), findsOneWidget);
    streams.created(itemJson(50));
    await screen.pass();
    expect(find.textContaining('Item 50'), findsNothing);
    screen.owner.answer = OwnerAnswer.confirmed;
    await screen.tap(find.text('Unlock'));
    await screen.pass(3000);
    streams.created(itemJson(51));
    await screen.pass();
    expect(find.textContaining('Item 51'), findsOneWidget);
  });

  testScreen('what was told last leaves with the account', (screen) async {
    final streams = await open(screen, family: AccountFamily.store);
    screen.api.on('POST', '/store/v1/auth/logout', (_) => FakeReply(204, null));
    streams.created(itemJson(50));
    await screen.pass();
    expect(find.text('View'), findsOneWidget);
    unawaited(screen.container.read(sessionControllerProvider.notifier).signOut());
    await screen.pass(1000);
    expect(find.text('View'), findsNothing);
  });

  testScreen('nobody is told after the account is signed out', (screen) async {
    final streams = await open(screen, family: AccountFamily.store);
    screen.api.on('POST', '/store/v1/auth/logout', (_) => FakeReply(204, null));
    unawaited(screen.container.read(sessionControllerProvider.notifier).signOut());
    await screen.settle();
    streams.created(itemJson(50));
    await screen.pass();
    expect(find.text('View'), findsNothing);
  });
}
