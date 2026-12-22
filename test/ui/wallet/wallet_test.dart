import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/wallet/domain/return_check.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_top_ups.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/golden.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'wallet_answers.dart';

void main() {
  setUpAll(loadAppFont);

  screenPictures('wallet_merchant', prepare: (screen) => screen.merchant(), page: () => const WalletTab());

  screenPictures(
    'wallet_customer',
    prepare: (screen) async {
      await screen.customer(
        wallet: {
          'balance': '83.5000',
          'available': '83.5000',
          'pendingTopUps': {'count': 2, 'amount': '100.0000'},
        },
      );
      await screen.tester.runAsync(() => screen.container.read(currencyProvider.notifier).follow('GBP'));
    },
    page: () => const WalletTab(),
    height: 1240,
  );

  screenPictures(
    'wallet_returned',
    prepare: (screen) async {
      await screen.customer(
        wallet: {
          'balance': '-12.5000',
          'available': '0.0000',
          'frozen': {'at': '2026-11-06T09:00:00.000Z'},
        },
        topUpRows: [],
        lines: [],
      );
      screen.api.reply('GET', topUp, {...screen.detail('rejected'), 'rejectionReason': 'The amount did not match.'});
    },
    page: () => const WalletTab(returnedTopUp: 42),
    height: 1240,
  );

  screenPictures(
    'wallet_offline',
    prepare: (screen) async {
      screen.offline(merchantWallet);
      await screen.merchant(reads: false);
    },
    page: () => const WalletTab(),
  );

  screenPictures(
    'wallet_loading',
    prepare: (screen) async {
      for (final route in [merchantWallet, merchantStatement]) {
        screen.api.on('GET', route, (_) => Completer<FakeReply>().future);
      }
      await screen.merchant();
    },
    page: () => const WalletTab(),
  );

  screenPictures('wallet_visitor', prepare: (_) async {}, page: () => const WalletTab());

  screenPictures(
    'wallet_days',
    prepare: (screen) => screen.customer(),
    page: () => const WalletTab(),
    after: (screen) async {
      await screen.reach(find.bySemanticsLabel('Choose the days'));
      await screen.tap(find.bySemanticsLabel('Choose the days'));
      await screen.tap(find.bySemanticsLabel('Nov 3, 2026'));
      await screen.tap(find.bySemanticsLabel('Nov 8, 2026'));
    },
  );

  screenPictures('wallet_top_ups', prepare: (screen) => screen.customer(), page: () => const WalletTopUpsPage());

  group('merchant', () {
    testScreen('the buttons and the bell lead on', (screen) async {
      await screen.merchant();
      await screen.show(const WalletTab());
      await screen.tap(find.text('Add funds'));
      await screen.tap(find.text('Invoices'));
      await screen.tap(find.bySemanticsLabel('Notifications, 3 unread'));
      expect(screen.routes.visited, const [
        AppDestination.addFunds(),
        AppDestination.invoices(),
        AppDestination.notifications(),
      ]);
    });

    testScreen('a wallet that cannot be read is asked for again', (screen) async {
      screen.offline(merchantWallet);
      await screen.merchant(reads: false);
      await screen.show(const WalletTab());
      expect(find.text('You are offline'), findsOneWidget);
      expect(find.text('Account statement'), findsNothing);
      screen.api.reply('GET', merchantWallet, merchantWalletJson(const {}));
      await screen.tap(find.text('Try again'));
      await screen.settle();
      expect(find.text(r'$3,193.85'), findsOneWidget);
      expect(find.text('Order charge'), findsWidgets);
    });

    testScreen('asks for nothing that only customers have', (screen) async {
      await screen.merchant();
      await screen.show(const WalletTab(returnedTopUp: 42));
      expect(screen.api.requests.where((request) => request.path.startsWith('/store/v1/me')), isEmpty);
      expect(find.text('Top-ups'), findsNothing);
      expect(find.bySemanticsLabel('Choose the days'), findsNothing);
    });

    testScreen('a balance below zero uses up the credit', (screen) async {
      await screen.merchant(wallet: {'balance': '-120.0000', 'creditLimit': '500.0000', 'available': '380.0000'});
      await screen.show(const WalletTab());
      expect(find.text(r'$380.00'), findsOneWidget);
      expect(find.text(r'−$120.00'), findsOneWidget);
    });

    testScreen('downloads the statement once and saves it', (screen) async {
      await screen.merchant();
      final answer = Completer<FakeReply>();
      await screen.show(const WalletTab());
      screen.api.on('GET', merchantStatement, (_) => answer.future);
      await screen.tap(find.bySemanticsLabel('Download statement (CSV)'));
      expect(find.bySemanticsLabel('Preparing the statement'), findsOneWidget);
      await screen.tap(find.bySemanticsLabel('Preparing the statement'));
      answer.complete(
        FakeReply(200, 'id\n1\n', {
          'content-type': 'text/csv',
          'content-disposition': 'attachment; filename="account-statement.csv"',
        }),
      );
      await screen.pass();
      final exports = screen.api.sent('GET', merchantStatement).where((request) => request.query.containsKey('format'));
      expect(exports.single.query['format'], ['csv']);
      expect(screen.phone.saved.single.name, 'account-statement.csv');
      expect(find.text('File saved'), findsOneWidget);
      expect(find.bySemanticsLabel('Download statement (CSV)'), findsOneWidget);
    });

    testScreen('tells why the statement was not saved', (screen) async {
      await screen.merchant();
      await screen.show(const WalletTab());
      screen.api.problem('GET', merchantStatement, 503, 'MAINTENANCE');
      await screen.tap(find.bySemanticsLabel('Download statement (CSV)'));
      await screen.pass(1500);
      expect(screen.phone.saved, isEmpty);
      expect(find.byType(Notice), findsOneWidget);
      expect(find.text('Order charge'), findsWidgets);
    });

    testScreen('loads the next page on the way down', (screen) async {
      Map<String, Object?> line(int id) => {...merchantLines.first, 'id': id, 'memo': 'Order #$id'};
      await screen.merchant(lines: [for (var id = 60; id > 35; id--) line(id)], total: 60);
      screen.list(merchantStatement, [for (var id = 35; id > 10; id--) line(id)], total: 60);
      await screen.show(const WalletTab());
      expect(screen.api.sent('GET', merchantStatement), hasLength(1));
      await screen.reach(find.text('Order #40'));
      await screen.pass();
      await screen.reach(find.text('Order #30'));
      expect(screen.api.sent('GET', merchantStatement).last.query['_start'], ['25']);
    });

    testScreen('a next page that failed waits for its button', (screen) async {
      Map<String, Object?> line(int id) => {...merchantLines.first, 'id': id, 'memo': 'Order #$id'};
      await screen.merchant(lines: [for (var id = 60; id > 35; id--) line(id)], total: 60);
      screen.api.problem('GET', merchantStatement, 400, 'VALIDATION_FAILED');
      await screen.show(const WalletTab());
      await screen.reach(find.text('Try again'));
      await screen.tester.drag(find.byType(Scrollable).first, const Offset(0, 300));
      await screen.pass();
      expect(screen.api.sent('GET', merchantStatement), hasLength(2));

      screen.list(merchantStatement, [for (var id = 35; id > 10; id--) line(id)], total: 60);
      await screen.reach(find.text('Try again'));
      await screen.tap(find.text('Try again'));
      await screen.reach(find.text('Order #30'));
      expect(screen.api.sent('GET', merchantStatement)[2].query['_start'], ['25']);
    });

    testScreen('a pull reads again; a failure keeps what is there and tells it', (screen) async {
      await screen.merchant();
      await screen.show(const WalletTab());
      screen.api.reply('GET', merchantWallet, merchantWalletJson({'available': '3000.0000'}));
      await screen.pull();
      expect(find.text(r'$3,000.00'), findsOneWidget);
      expect(screen.api.sent('GET', merchantStatement), hasLength(2));

      screen
        ..offline(merchantWallet)
        ..offline(merchantStatement);
      await screen.pull();
      await screen.pass();
      expect(find.byType(Notice), findsOneWidget);
      expect(find.text(r'$3,000.00'), findsOneWidget);
      expect(find.text('Order charge'), findsWidgets);
    });

    testScreen('a pull shows its ring between the status bar and the title', (screen) async {
      await screen.merchant();
      await screen.show(const WalletTab());
      final finger = await screen.tester.startGesture(const Offset(200, 400));
      for (var step = 0; step < 8; step++) {
        await finger.moveBy(const Offset(0, 20));
        await screen.tester.pump();
      }
      await shoot(screen.tester, 'wallet_pulled');
      await finger.up();
    });

    testScreen('a line that came meanwhile stands above the others', (screen) async {
      await screen.merchant(lines: merchantLines.sublist(1));
      await screen.show(const WalletTab());
      screen.list(merchantStatement, merchantLines);
      await screen.pull();
      final first = screen.tester.getTopLeft(find.text('Order #2482, Griffin-Unlocker'));
      final second = screen.tester.getTopLeft(find.text('Order #2481, USA AT&T'));
      expect(second.dy - first.dy, 66);
    });

    testScreen('a statement that cannot be read leaves the balance', (screen) async {
      screen.api.problem('GET', merchantStatement, 400, 'VALIDATION_FAILED');
      await screen.merchant();
      await screen.show(const WalletTab());
      expect(find.text(r'$3,193.85'), findsOneWidget);
      expect(find.text('We could not load the statement'), findsOneWidget);
      await screen.tap(find.text('Try again'));
      await screen.settle();
      expect(find.text('Order charge'), findsWidgets);
    });

    testScreen('an empty statement says what will be there', (screen) async {
      await screen.merchant(lines: []);
      await screen.show(const WalletTab());
      expect(find.text('No transactions yet'), findsOneWidget);
      expect(find.text('Deposits, order charges and refunds appear here.'), findsOneWidget);
    });

    testScreen('"Hide my balance" covers every amount that tells it', (screen) async {
      await screen.merchant();
      screen.container.read(phoneSettingsProvider.notifier).change((settings) => settings.copyWith(hideBalance: true));
      await screen.show(const WalletTab());
      for (final amount in [r'$3,193.85', r'$2,693.85', r'$500.00', r'$53.10', r'$2,737.15']) {
        expect(find.text(amount), findsNothing, reason: amount);
      }
      expect(find.text(r'−$43.30'), findsOneWidget);
      await screen.tap(find.bySemanticsLabel('Balance hidden. Show it'));
      expect(find.text(r'$3,193.85'), findsOneWidget);
      expect(find.text(r'$2,693.85'), findsNWidgets(2));
    });

    testScreen('nothing of the account stays after a sign-out', (screen) async {
      await screen.merchant();
      await screen.show(const WalletTab());
      screen.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
      await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
      await screen.pass();
      expect(find.text('Sign in to see your wallet'), findsOneWidget);
      expect(find.text(r'$3,193.85'), findsNothing);
      await screen.tap(find.text('Sign in'));
      await screen.tap(find.text('Create account'));
      expect(screen.routes.visited, const [AppDestination.signIn(), AppDestination.signUp()]);
    });
  });

  group('customer', () {
    testScreen('a line opens its order by the token that its orders know', (screen) async {
      await screen.customer();
      Map<String, Object?> order(int id, String? token) => {
        ...(contractRoute('GET', customerOrders).example! as List).first as Map<String, dynamic>,
        'id': id,
        'trackingToken': token,
      };
      screen
        ..list(customerOrders, [order(4021, 'token-of-4021')], total: 2)
        ..list(customerOrders, [order(3980, null)], total: 2);
      await screen.show(const WalletTab());
      await screen.reach(find.text('Order SF-3980'));
      await screen.tap(find.text('Order SF-4021'));
      expect(screen.routes.visited, const [AppDestination.order('token-of-4021')]);
      expect(find.textContaining('token-of'), findsNothing);

      // The second page of the orders, where the order has no page.
      await screen.tap(find.text('Order SF-3980'));
      expect(screen.routes.visited, hasLength(1));
      expect(find.text('This order has no page of its own.'), findsOneWidget);
    });

    testScreen('an order that is found too late opens nothing over another page', (screen) async {
      await screen.customer();
      final answer = Completer<FakeReply>();
      screen.api.on('GET', customerOrders, (_) => answer.future);
      await screen.show(const WalletTab());
      await screen.reach(find.text('Order SF-4021'));
      await screen.tap(find.text('Order SF-4021'));
      await screen.reach(find.text('All'));
      await screen.tap(find.text('All'));
      answer.complete(FakeReply(200, contractRoute('GET', customerOrders).example, const {'x-total-count': '1'}));
      await screen.settle();
      expect(find.text('INV-2026-0040'), findsOneWidget);
      expect(screen.routes.visited, isEmpty);
      expect(find.byType(Notice), findsNothing);
    });

    testScreen('a line without an order leads nowhere', (screen) async {
      await screen.customer();
      await screen.show(const WalletTab());
      await screen.reach(find.text('Reversed payment'));
      await screen.tap(find.text('Reversed payment'));
      expect(screen.routes.visited, isEmpty);
      expect(screen.api.sent('GET', customerOrders), isEmpty);
    });

    testScreen('the chosen days are asked for, and cleared again', (screen) async {
      await screen.customer();
      await screen.show(const WalletTab());
      screen.list(customerStatement, []);
      await screen.reach(find.bySemanticsLabel('Choose the days'));
      await screen.tap(find.bySemanticsLabel('Choose the days'));
      await screen.tap(find.bySemanticsLabel('Previous month'));
      await screen.tap(find.bySemanticsLabel('Oct 20, 2026'));
      // An earlier day starts again.
      await screen.tap(find.bySemanticsLabel('Oct 12, 2026'));
      await screen.tap(find.bySemanticsLabel('Oct 14, 2026'));
      await screen.tap(find.text('Show'));
      await screen.settle();
      var query = screen.api.sent('GET', customerStatement).last.query;
      expect(query['createdAt_gte'], ['2026-10-12T00:00:00.000Z']);
      expect(query['createdAt_lte'], ['2026-10-14T23:59:59.999Z']);
      expect(find.text('Oct 12, 2026 to Oct 14, 2026'), findsOneWidget);
      expect(find.text('Nothing in this period'), findsOneWidget);

      screen.list(customerStatement, customerLines);
      await screen.tap(find.text('Clear dates'));
      await screen.settle();
      query = screen.api.sent('GET', customerStatement).last.query;
      expect(query.keys, isNot(contains('createdAt_gte')));
      expect(find.text('Order SF-4021'), findsOneWidget);
    });

    testScreen('the last days are one tap', (screen) async {
      await screen.customer();
      await screen.show(const WalletTab());
      await screen.reach(find.bySemanticsLabel('Choose the days'));
      await screen.tap(find.bySemanticsLabel('Choose the days'));
      await screen.tap(find.text('7 days'));
      await screen.tap(find.text('Show'));
      final query = screen.api.sent('GET', customerStatement).last.query;
      expect(query['createdAt_gte'], ['2026-11-03T00:00:00.000Z']);
      expect(query['createdAt_lte'], ['2026-11-09T23:59:59.999Z']);
    });

    testScreen('the newest top-ups open, and all of them are a page away', (screen) async {
      await screen.customer();
      await screen.show(const WalletTab());
      expect(find.text('INV-2026-0040'), findsNothing);
      await screen.tap(find.text('INV-2026-0042'));
      await screen.tap(find.text('All'));
      await screen.settle();
      await screen.tap(find.text('INV-2026-0040'));
      expect(screen.routes.visited, const [AppDestination.topUp(42), AppDestination.topUp(40)]);
    });

    testScreen('follows a returned top-up until the money is there', (screen) async {
      await screen.customer();
      screen.api
        ..reply('GET', topUp, screen.detail('awaiting_payment'))
        ..reply('GET', topUp, screen.detail('in_review'))
        ..reply('GET', topUp, screen.detail('credited'));
      await screen.show(const WalletTab(returnedTopUp: 42));
      expect(find.text('Waiting for your payment to be confirmed'), findsOneWidget);
      expect(find.bySemanticsLabel('Close'), findsNothing);
      await screen.pass(5000);
      expect(find.text('Payment received'), findsOneWidget);
      screen.api.reply('GET', customerWallet, customerWalletJson({'balance': '100.0000', 'available': '100.0000'}));
      await screen.pass(15000);
      await screen.settle();
      expect(find.text('Top-up credited'), findsOneWidget);
      expect(find.text(r'$50.00 was added to your wallet.'), findsOneWidget);
      expect(find.text(r'$100.00'), findsWidgets);
      await screen.tap(find.text('View top-up'));
      expect(screen.routes.visited, const [AppDestination.topUp(42)]);
      await screen.tap(find.bySemanticsLabel('Close'));
      expect(find.text('Top-up credited'), findsNothing);
    });

    testScreen('follows a returned top-up also when the balance cannot be read', (screen) async {
      screen.offline(customerWallet);
      await screen.customer(reads: false);
      screen.api.reply('GET', topUp, screen.detail('cancelled'));
      await screen.show(const WalletTab(returnedTopUp: 42));
      await screen.settle();
      expect(find.text('You are offline'), findsOneWidget);
      expect(find.text('Top-up cancelled'), findsOneWidget);
    });

    testScreen('says when a returned top-up is not theirs', (screen) async {
      await screen.customer();
      screen.api.problem('GET', topUp, 404, 'NOT_FOUND');
      await screen.show(const WalletTab(returnedTopUp: 42));
      await screen.settle();
      expect(find.text('We could not find this top-up'), findsOneWidget);
      expect(find.text('View top-up'), findsNothing);
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
    });

    var now = testNow;
    testScreen('stops waiting for a payment that is not confirmed', clock: () => now, (screen) async {
      await screen.customer();
      screen.api.reply('GET', topUp, screen.detail('awaiting_payment'));
      await screen.show(const WalletTab(returnedTopUp: 42));
      expect(find.text('Waiting for your payment to be confirmed'), findsOneWidget);
      now = now.add(returnCheckWindow);
      await screen.pass(5000);
      expect(find.text('Still waiting for confirmation'), findsOneWidget);
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
      final asked = screen.api.sent('GET', topUp).length;
      await screen.pass(30000);
      expect(screen.api.sent('GET', topUp), hasLength(asked));
    });

    testScreen('a store balance that is switched off and empty says only that', (screen) async {
      await screen.customer(wallet: {'enabled': false, 'balance': '0.0000', 'available': '0.0000'});
      await screen.show(const WalletTab());
      expect(find.text('The store balance is paused'), findsOneWidget);
      expect(find.text('Add funds'), findsNothing);
      expect(find.text('Account statement'), findsNothing);
      expect(find.text('Top-ups'), findsNothing);
    });

    testScreen('one that is switched off and holds money keeps showing it', (screen) async {
      await screen.customer(wallet: {'enabled': false}, topUpRows: []);
      await screen.show(const WalletTab());
      expect(find.text('The store balance is paused'), findsOneWidget);
      expect(find.text(r'$50.00'), findsWidgets);
      expect(find.text('Add funds'), findsNothing);
      expect(find.text('Top-ups'), findsNothing);
      expect(find.text('Account statement'), findsOneWidget);
    });
  });
}
