import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/device/app_lock.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/navigation/shell.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/checkout/presentation/placed_page.dart';
import 'package:imei_hub/features/invoices/presentation/invoice_page.dart';
import 'package:imei_hub/features/notifications/presentation/notification_toasts.dart';
import 'package:imei_hub/features/notifications/presentation/notifications_page.dart';
import 'package:imei_hub/features/orders/presentation/merchant_order_page.dart';
import 'package:imei_hub/features/orders/presentation/orders_page.dart';
import 'package:imei_hub/features/orders/presentation/tracked_order_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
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

  for (final (name, category, page) in <(String, String, Widget Function())>[
    ('Order placed', 'order', () => const PlacedPage(PlacedOrder.merchant(7, service: 'S', type: ServiceType.imei))),
    ('the page of a merchant order', 'order', () => const MerchantOrderPage(7)),
    ('the page of a tracked order', 'order', () => const TrackedOrderPage('guest-token')),
    ('the Orders tab', 'order', () => const AppPage(child: OrdersPage())),
    ('the page of an invoice', 'billing', () => const InvoicePage(7)),
  ]) {
    testScreen('$name tells its own news, and no notice says it again', (screen) async {
      for (final path in [
        '/client/orders',
        '/client/orders/{id}',
        '/client/invoices/{id}',
        '/store/v1/orders/{token}',
      ]) {
        screen.api.problem('GET', path, 404, 'NOT_FOUND');
      }
      final streams = await open(screen, page: NotificationToasts(child: page()));
      streams.created(itemJson(50, category: category, title: 'Told by the page'));
      await screen.pass();
      expect(find.textContaining('Told by the page'), findsNothing);
      streams.created(itemJson(51, category: 'support', title: 'A reply'));
      await screen.pass();
      expect(find.textContaining('A reply'), findsOneWidget);

      await screen.cover();
      await screen.pass(3000);
      streams.created(itemJson(52, category: category, title: 'Heard elsewhere'));
      await screen.pass();
      expect(find.textContaining('Heard elsewhere'), findsOneWidget);
    });
  }

  testScreen('the Orders tab is quiet only while it is the open one', (screen) async {
    screen.api.problem('GET', '/client/orders', 404, 'NOT_FOUND');
    final streams = await open(
      screen,
      page: NotificationToasts(
        child: Shell(pageOf: (tab) => tab == AppTab.orders ? const OrdersPage() : const SizedBox.expand()),
      ),
    );
    final shell = screen.tester.state<ShellState>(find.byType(Shell));
    Future<void> arrives(int id, String title) async {
      await screen.pass(3000);
      streams.created(itemJson(id, title: title));
      await screen.pass();
    }

    shell.open(AppTab.orders);
    await screen.pass();
    await arrives(50, 'On the tab');
    expect(find.textContaining('On the tab'), findsNothing);
    shell.open(AppTab.home);
    await screen.pass();
    await arrives(51, 'At home');
    expect(find.textContaining('At home'), findsOneWidget);
  });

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
