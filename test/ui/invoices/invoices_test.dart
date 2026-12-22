import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/invoices/application/invoices_controllers.dart';
import 'package:imei_hub/features/invoices/presentation/invoices_page.dart';

import '../../support/fake_api.dart';
import '../../unit/features/invoices/samples.dart';
import '../../unit/features/wallet/samples.dart' show signOut;
import '../support/live.dart';
import '../support/pump.dart';
import 'invoices_samples.dart';

void main() {
  setUpAll(loadAppFont);

  screenPictures(
    'money_add_invoices',
    prepare: (screen) => merchantWithInvoices(screen, designInvoices),
    page: InvoicesPage.new,
  );

  screenPictures(
    'money_add_invoices_none_unpaid',
    prepare: (screen) => merchantWithInvoices(screen, designInvoices.sublist(1)),
    page: InvoicesPage.new,
    after: (screen) => screen.tap(find.text('Unpaid')),
  );

  screenPictures(
    'money_add_invoices_loading',
    prepare: (screen) async {
      screen.api.on('GET', invoicesRoute, (_) => Completer<FakeReply>().future);
      await screen.signIn(AccountFamily.client);
    },
    page: InvoicesPage.new,
  );

  screenPictures(
    'money_add_invoices_offline',
    prepare: (screen) async {
      screen.api.on('GET', invoicesRoute, (_) => FakeReply.unreachable());
      await screen.signIn(AccountFamily.client);
    },
    page: InvoicesPage.new,
  );

  Future<void> pull(LiveScreen screen) async {
    await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
    await screen.pass(3000);
  }

  List<SentRequest> lists(LiveScreen screen) => [
    for (final request in screen.api.sent('GET', invoicesRoute))
      if (request.query['_end']?.single != '1') request,
  ];

  testScreen('leads to an invoice and to adding funds', (screen) async {
    await merchantWithInvoices(screen, designInvoices);
    await screen.show(const InvoicesPage());

    await screen.tap(find.text('Invoice 1041'));
    await screen.tap(find.text('Add funds'));

    expect(screen.routes.visited, const [AppDestination.invoice(1041), AppDestination.addFunds()]);
    expect(screen.routes.replaced, isEmpty);
  });

  testScreen('narrows the list to one state and shows how many there are', (screen) async {
    await merchantWithInvoices(screen, designInvoices);
    await screen.show(const InvoicesPage());
    expect(find.text('4'), findsOneWidget);

    await screen.tap(find.text('Void').first);

    expect(lists(screen).last.query['status'], ['void']);
    expect(find.text('Invoice 1029'), findsOneWidget);
    expect(find.text('Invoice 1042'), findsNothing);
  });

  testScreen('an empty state leads back to all invoices', (screen) async {
    await merchantWithInvoices(screen, designInvoices.sublist(1));
    await screen.show(const InvoicesPage());
    await screen.tap(find.text('Unpaid'));
    expect(find.text('Nothing to pay'), findsOneWidget);

    await screen.tap(find.text('Show all invoices'));

    expect(find.text('Invoice 1041'), findsOneWidget);
  });

  testScreen('a merchant without invoices reads what will be here', (screen) async {
    await merchantWithInvoices(screen, []);
    await screen.show(const InvoicesPage());

    expect(find.text('No invoices yet'), findsOneWidget);
    expect(find.text('Show all invoices'), findsNothing);
  });

  testScreen('loads the next page before the end is on screen', (screen) async {
    await merchantWithInvoices(screen, [
      for (var number = 45; number > 0; number--) {...designInvoices.first, 'id': number, 'number': '$number'},
    ]);
    await screen.show(const InvoicesPage());
    expect(lists(screen), hasLength(1));

    await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
    await screen.settle();
    expect([for (final request in lists(screen)) request.query['_start']?.single], ['0', '20']);

    await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, -6000));
    await screen.settle();
    await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, -6000));
    await screen.settle();
    expect(find.text('Invoice 1'), findsOneWidget);
    expect(find.text('Show more'), findsNothing);
  });

  testScreen('a page that fails is asked for again with a tap', (screen) async {
    final many = [
      for (var number = 30; number > 0; number--) {...designInvoices.first, 'id': number, 'number': '$number'},
    ];
    await merchantWithInvoices(screen, many);
    await screen.show(const InvoicesPage());
    var online = false;
    screen.api.on('GET', invoicesRoute, (request) => online ? listReply(request, many) : FakeReply.unreachable());

    await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, -6000));
    await screen.settle();
    expect(find.textContaining('Could not reach the server'), findsOneWidget);
    // Only the tap asks again, and not every move of the list.
    final asked = lists(screen).length;
    await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, 100));
    await screen.settle();
    expect(lists(screen), hasLength(asked));
    await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, -6000));
    await screen.settle();
    expect(lists(screen), hasLength(asked));

    online = true;
    await screen.tester.tap(find.text('Try again'));
    await screen.settle();
    expect(find.text('Try again'), findsNothing);
    expect(find.text('Invoice 10'), findsOneWidget);
  });

  testScreen('a pull reads the list and the numbers again', (screen) async {
    await merchantWithInvoices(screen, designInvoices);
    await screen.show(const InvoicesPage());
    screen.api.on('GET', invoicesRoute, (request) => listReply(request, designInvoices.sublist(0, 2)));

    await pull(screen);

    expect(find.text('Invoice 1042'), findsOneWidget);
    expect(find.text('Invoice 1037'), findsNothing);
    expect(find.text('4'), findsNothing);
  });

  testScreen('an invoice that comes while the list is open slides in above the others', (screen) async {
    await merchantWithInvoices(screen, designInvoices.sublist(1));
    await screen.show(const InvoicesPage());
    double top(String invoice) => screen.tester.getTopLeft(find.text(invoice)).dy;
    final first = top('Invoice 1041');
    screen.api.on('GET', invoicesRoute, (request) => listReply(request, designInvoices));

    await screen.tester.runAsync(() => screen.container.read(invoicesProvider.notifier).refresh());
    await screen.tester.pump();
    await screen.tester.pump(const Duration(milliseconds: 50));
    expect(top('Invoice 1041') - first, inExclusiveRange(1, 74));

    await screen.pass();
    expect(top('Invoice 1042'), first);
    expect(top('Invoice 1041') - first, 75);
  });

  testScreen('a pull that fails keeps the list and says so', (screen) async {
    await merchantWithInvoices(screen, designInvoices);
    await screen.show(const InvoicesPage());
    screen.api.on('GET', invoicesRoute, (_) => FakeReply.unreachable());

    await pull(screen);

    expect(find.text('Invoice 1042'), findsOneWidget);
    expect(find.textContaining('Could not reach the server'), findsOneWidget);
  });

  testScreen('tries again after a failure', (screen) async {
    screen.api
      ..example('GET', '/store/v1/config')
      ..reply('GET', methodsRoute, const <Object>[]);
    var online = false;
    screen.api.on(
      'GET',
      invoicesRoute,
      (request) => online ? listReply(request, designInvoices) : FakeReply.unreachable(),
    );
    await screen.signIn(AccountFamily.client);
    await screen.show(const InvoicesPage());
    expect(find.text('You are offline'), findsOneWidget);

    online = true;
    await screen.tap(find.text('Try again'));
    await screen.settle();

    expect(find.text('Invoice 1042'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
  });

  testScreen('grey rows stand there while the list is read', (screen) async {
    final answer = Completer<void>();
    screen.api
      ..example('GET', '/store/v1/config')
      ..reply('GET', methodsRoute, const <Object>[])
      ..on('GET', invoicesRoute, (request) async {
        await answer.future;
        return listReply(request, designInvoices);
      });
    await screen.signIn(AccountFamily.client);
    await screen.show(const InvoicesPage());
    expect(find.byType(Breathing), findsOneWidget);
    expect(find.text('Add funds'), findsOneWidget);

    answer.complete();
    await screen.settle();
    expect(find.byType(Breathing), findsNothing);
    expect(find.text('Invoice 1042'), findsOneWidget);
  });

  testScreen('a customer is led to the wallet and no invoice is asked for', (screen) async {
    await screen.signIn(AccountFamily.store);
    await screen.show(const InvoicesPage());

    await screen.tap(find.text('Open wallet'));

    expect(screen.routes.replaced, const [AppDestination.wallet()]);
    expect(screen.api.sent('GET', invoicesRoute), isEmpty);
  });

  testScreen('a sign-out clears the page', (screen) async {
    await merchantWithInvoices(screen, designInvoices);
    await screen.show(const InvoicesPage());

    await screen.tester.runAsync(() => signOut(screen.app));
    await screen.settle();

    expect(find.textContaining('Invoice'), findsNothing);
  });

  testScreen('each row is one button that says everything', (screen) async {
    final semantics = screen.tester.ensureSemantics();
    await merchantWithInvoices(screen, designInvoices);
    await screen.show(const InvoicesPage());

    expect(
      screen.tester.getSemantics(find.text('Invoice 1042')),
      isSemantics(label: 'Invoice 1042\n2 hours ago · InstaPay\n\$50.00\nUnpaid', isButton: true, hasTapAction: true),
    );
    semantics.dispose();
  });
}
