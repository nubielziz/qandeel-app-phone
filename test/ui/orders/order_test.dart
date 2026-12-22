import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/imei_boxes.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/orders/presentation/merchant_order_page.dart';
import 'package:imei_hub/features/orders/presentation/order_parts.dart';
import 'package:imei_hub/features/orders/presentation/order_result_lines.dart';
import 'package:imei_hub/features/orders/presentation/tracked_order_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import '../support/spoken.dart';
import 'order_answers.dart';

const _cancelRoute = '$orderRoute/cancel';
const _verifyRoute = '$orderRoute/verify';

/// The period of the reads that an open order does by itself.
const _period = Duration(seconds: 31);

/// How long after [testNow] it is, where a test lets time go by.
var _later = Duration.zero;

final _codes = [for (var i = 0; i < 12; i++) 'WX7Q-${1000 + i}-KD2M'];

/// An order that waits and can still be cancelled.
JsonMap _pendingOrder([JsonMap changes = const {}]) => runningOrder({
  'status': 'pending',
  'canCancel': true,
  'cancelUntil': '2026-11-09T18:15:00.000Z',
  'cancelBlocked': null,
  'events': (runningOrder()['events']! as List<Object?>).take(2).toList(),
  ...changes,
});

void main() {
  setUpAll(loadAppFont);

  group('pictures', () {
    for (final (name, order, page) in [
      ('order_running', runningOrder(), const MerchantOrderPage(2481)),
      ('order_result', finishedOrder(), const MerchantOrderPage(2483)),
      ('order_rejected', rejectedOrder(), const MerchantOrderPage(2478)),
      (
        'order_codes',
        finishedOrder({
          'result': {'code': _codes.join('\n'), 'comment': 'Each code works once.', 'fileId': 71},
          'canVerify': false,
          'verificationStatus': 'requested',
        }),
        const MerchantOrderPage(2483),
      ),
    ]) {
      screenPictures(name, prepare: (screen) => givesOrder(screen, order), page: () => page);
    }
    screenPictures(
      'order_cancel',
      prepare: (screen) => givesOrder(screen, _pendingOrder()),
      page: () => const MerchantOrderPage(2481),
      after: (screen) => screen.tap(find.text('Cancel order')),
    );
    for (final (name, order) in [
      ('order_tracked_running', trackedOrder()),
      ('order_tracked_result', finishedTracked()),
      ('order_tracked_rejected', rejectedTracked()),
    ]) {
      screenPictures(name, prepare: (screen) => givesTracked(screen, order), page: () => const TrackedOrderPage(token));
    }
    screenPictures(
      'order_missing',
      prepare: (screen) async => screen.api.problem('GET', trackedRoute, 404, 'NOT_FOUND'),
      page: () => const TrackedOrderPage(token),
    );
  });

  group('an order of a merchant', () {
    /// Shows [order], and [next] once it is read again.
    Future<void> open(LiveScreen screen, JsonMap order, {JsonMap? next}) async {
      await givesOrder(screen, order);
      if (next != null) screen.api.reply('GET', orderRoute, next);
      await screen.show(MerchantOrderPage(order['id']! as int));
    }

    int reads(LiveScreen screen) => screen.api.sent('GET', orderRoute).length;

    testScreen('that is completed while it is looked at closes its ring first and shows the result then', (
      screen,
    ) async {
      final felt = _haptics(screen.tester);
      await open(screen, runningOrder({'id': 2483}), next: finishedOrder());
      expect(find.byType(ImeiBoxes), findsOneWidget);
      final ring = screen.tester.state(find.byType(OrderOrbit));

      await screen.tester.pump(_period);
      await screen.pass(300);
      expect(find.text('Nov 9, 2026, in 4 min'), findsOneWidget);
      expect(find.text('Result'), findsNothing);
      expect(felt, isEmpty);
      expect(screen.tester.state(find.byType(OrderOrbit)), ring);

      await screen.pass(3000);
      expect(felt, ['HapticFeedbackType.successNotification']);
      expect(find.text('Result'), findsOneWidget);
      expect(find.text('iPhone 13 128GB'), findsOneWidget);
      expect(find.byType(OrderSteps), findsNothing);
      expect(screen.tester.state(find.byType(OrderOrbit)), ring);
    });

    testScreen('that is rejected while it is looked at tells the amount after the ring, without a haptic', (
      screen,
    ) async {
      final felt = _haptics(screen.tester);
      await open(screen, runningOrder({'id': 2478}), next: rejectedOrder());
      await screen.tester.pump(_period);
      await screen.pass(300);
      expect(find.text(r'+$20.55'), findsNothing);
      expect(find.text('Choose another service'), findsNothing);
      // The list keeps its rows while the ring travels: nothing under it jumps.
      Finder step(String title) => find.descendant(of: find.byType(OrderSteps), matching: find.text(title));
      expect(step('Processing'), findsOneWidget);
      expect(step('Completed'), findsOneWidget);
      expect(step('Rejected'), findsNothing);
      await screen.pass(3000);
      expect(find.text(r'+$20.55'), findsOneWidget);
      expect(find.text('This device is not supported by the service.'), findsOneWidget);
      expect(felt, isEmpty);
      await screen.tap(find.text('Choose another service'));
      await screen.tap(find.text('Contact support'));
      expect(screen.routes.visited, [const AppDestination.services(), const AppDestination.newTicket(order: 2478)]);
    });

    testScreen('that ended just now is not asked about any more, while its cards still stand', (screen) async {
      await open(screen, runningOrder({'id': 2478, 'canCancel': true}), next: rejectedOrder());
      await screen.tester.pump(_period);
      await screen.pass(300);
      await screen.tap(find.text('Cancel order'));
      expect(find.text('Cancel this order?'), findsNothing);
      await screen.pass(3000);
      expect(find.text('Cancel order'), findsNothing);
      expect(find.text('Choose another service'), findsOneWidget);
    });

    testScreen('shows its result without waiting for a ring that stands still', (screen) async {
      final felt = _haptics(screen.tester);
      await open(screen, runningOrder({'id': 2483}), next: finishedOrder());
      await screen.tester.pump(_period);
      await screen.pass(600);
      expect(find.text('iPhone 13 128GB'), findsOneWidget);
      expect(felt, ['HapticFeedbackType.successNotification']);
    }, stillMotion: true);

    testScreen('that the team opened again shows its way again', (screen) async {
      await open(screen, finishedOrder(), next: runningOrder({'id': 2483}));
      await screen.tester.drag(find.byType(SingleChildScrollView), const Offset(0, 300));
      await screen.pass(1500);
      expect(find.text('Result'), findsNothing);
      expect(find.byType(OrderSteps), findsOneWidget);
    });

    testScreen('says no amount came back when none did', (screen) async {
      await open(
        screen,
        rejectedOrder({
          'result': {'code': null, 'comment': null, 'fileId': null},
          'events': [
            {'id': 1, 'type': 'rejected', 'message': 'Cancelled by the merchant', 'createdAt': ago(5)},
          ],
        }),
      );
      expect(find.byType(ReturnedCard), findsNothing);
      expect(find.text('Cancelled by the merchant'), findsOneWidget);
      expect(find.text(r'$20.55'), findsOneWidget);
    });

    testScreen('shows what came back after a verification, with the result', (screen) async {
      await open(
        screen,
        finishedOrder({
          'canVerify': false,
          'verificationStatus': 'refunded',
          'events': [
            ...finishedOrder()['events']! as List<Object?>,
            {'id': 4, 'type': 'refund', 'message': '', 'createdAt': ago(2)},
          ],
        }),
      );
      expect(find.text(r'+$9.80'), findsOneWidget);
      expect(find.text('iPhone 13 128GB'), findsOneWidget);
      expect(find.text('Refunded after verification'), findsOneWidget);
      expect(find.widgetWithText(ValueRow, 'Refunded'), findsOneWidget);
    });

    for (final (state, order) in [('runs', runningOrder), ('is over', finishedOrder)]) {
      testScreen('tells events of one name apart by what the shop wrote, while it $state', (screen) async {
        await open(
          screen,
          order({
            'events': [
              {'id': 1, 'type': 'created', 'message': 'Order received via Portal', 'createdAt': ago(9)},
              {'id': 2, 'type': 'verification', 'message': 'Verification requested', 'createdAt': ago(4)},
              {'id': 3, 'type': 'reopened', 'message': ' ', 'createdAt': ago(3)},
              {'id': 4, 'type': 'verification', 'message': ' The result is right. ', 'createdAt': ago(2)},
            ],
          }),
        );
        expect(find.text('Verification'), findsNWidgets(2));
        expect(find.text('Verification requested'), findsOneWidget);
        expect(find.text('The result is right.'), findsOneWidget);
        expect(find.text('Reopened'), findsOneWidget);
        expect(find.text(' '), findsNothing);
        // Its name says enough.
        expect(find.text('Order received via Portal'), findsNothing);
      });
    }

    testScreen('shows what the supplier wrote while it still runs', (screen) async {
      await open(
        screen,
        runningOrder({
          'result': {'code': null, 'comment': 'The carrier needs two more days.', 'fileId': null},
        }),
      );
      expect(find.byType(OrderSteps), findsOneWidget);
      expect(find.text('The carrier needs two more days.'), findsOneWidget);
    });

    testScreen('calls an input an IMEI only when it is one', (screen) async {
      await open(screen, finishedOrder({'imei': 'amir92', 'answers': <Object?>[]}));
      expect(find.descendant(of: find.widgetWithText(ValueRow, 'Input'), matching: find.text('amir92')), findsOne);
      await screen.tap(find.bySemanticsLabel('Share'));
      expect(screen.phone.shared.single, contains('\nInput: amir92\n'));
      await screen.tap(find.text('Order again'));
      expect(screen.routes.ordersAgain.single.imei, isNull);
    });

    testScreen('is cancelled after a question, once, and stands still while the question is open', (screen) async {
      await open(screen, _pendingOrder());
      final answer = Completer<FakeReply>();
      screen.api.on('POST', _cancelRoute, (_) => answer.future);

      await screen.tap(find.text('Cancel order'));
      expect(find.text('Cancel this order?'), findsOneWidget);
      await screen.tester.pump(_period);
      await screen.pass();
      expect(reads(screen), 1);

      await screen.tap(find.text('Yes, cancel the order'));
      await screen.tester.tap(find.bySemanticsLabel('Yes, cancel the order, in progress'), warnIfMissed: false);
      await screen.pass();
      expect(screen.api.sent('POST', _cancelRoute), hasLength(1));

      screen.api.reply('GET', orderRoute, rejectedOrder({'id': 2481}));
      answer.complete(FakeReply(204, null));
      await screen.pass(1000);
      expect(find.text('Cancel this order?'), findsNothing);
      expect(find.text('Order cancelled. The amount was returned to your wallet.'), findsOneWidget);
      await screen.pass(3000);
      expect(find.text(r'+$20.55'), findsOneWidget);
    });

    testScreen('is not asked about again by a second tap that hits the button behind the question', (screen) async {
      await open(screen, _pendingOrder());
      screen.api.on('POST', _cancelRoute, (_) => FakeReply(204, null));
      await screen.tap(find.text('Cancel order'));
      screen.api.reply('GET', orderRoute, rejectedOrder({'id': 2481}));
      await screen.tester.tap(find.text('Yes, cancel the order'));
      await screen.pass(200);
      // The order behind it was not read again yet, so its button is still there.
      await screen.tester.tap(find.text('Cancel order'));
      await screen.tester.tap(find.text('Cancel order'));
      await screen.pass(1000);
      expect(find.text('Cancel this order?'), findsNothing);
      expect(find.text('Order cancelled. The amount was returned to your wallet.'), findsOneWidget);
      await screen.pass(3000);
      expect(find.text(r'+$20.55'), findsOneWidget);
      expect(screen.api.sent('POST', _cancelRoute), hasLength(1));
    });

    testScreen('that the team opened again after it was cancelled here can be cancelled once more', (screen) async {
      await open(screen, _pendingOrder());
      screen.api.on('POST', _cancelRoute, (_) => FakeReply(204, null));
      await screen.tap(find.text('Cancel order'));
      // The answer of the API still has the order open: it was opened again at once.
      await screen.tap(find.text('Yes, cancel the order'));
      await screen.pass(1000);
      await screen.tap(find.text('Cancel order'));
      await screen.pass();
      expect(find.text('Cancel this order?'), findsOneWidget);
    });

    testScreen('keeps the question open with the reason when the shop refuses', (screen) async {
      await open(screen, _pendingOrder());
      screen.api.problem('POST', _cancelRoute, 409, 'ALREADY_SENT');
      await screen.tap(find.text('Cancel order'));
      await screen.tap(find.text('Yes, cancel the order'));
      expect(find.text('Cancel this order?'), findsOneWidget);
      expect(find.textContaining('already sent'), findsOneWidget);
      await screen.tap(find.text('Keep the order'));
      final before = reads(screen);
      await screen.tester.pump(_period);
      await screen.pass();
      expect(reads(screen), before + 1);

      // The reason belongs to the last try.
      await screen.tap(find.text('Cancel order'));
      expect(find.textContaining('already sent'), findsNothing);
    });

    testScreen('tells a refusal on the page when the question was closed before the answer', (screen) async {
      await open(screen, _pendingOrder());
      final answer = Completer<FakeReply>();
      screen.api.on('POST', _cancelRoute, (_) => answer.future);
      await screen.tap(find.text('Cancel order'));
      await screen.tap(find.text('Yes, cancel the order'));
      await screen.tester.tapAt(const Offset(200, 60));
      await screen.pass(1000);
      expect(find.text('Cancel this order?'), findsNothing);
      // The button still waits for its answer, so it asks nothing again.
      await screen.tester.tap(find.bySemanticsLabel('Cancel order, in progress'), warnIfMissed: false);
      await screen.pass();
      expect(find.text('Cancel this order?'), findsNothing);
      answer.complete(problemReply(409, 'ORDER_NOT_OPEN'));
      await screen.pass();
      expect(find.bySemanticsLabel('Cancel order, in progress'), findsNothing);
      expect(find.text('Order cancelled. The amount was returned to your wallet.'), findsNothing);
      expect(find.textContaining('no longer open'), findsOneWidget);
    });

    testScreen('asks the team to verify the result, once', (screen) async {
      await open(screen, finishedOrder(), next: finishedOrder({'canVerify': false, 'verificationStatus': 'requested'}));
      screen.api.on('POST', _verifyRoute, (_) => FakeReply(204, null));
      await screen.tap(find.text('Request verification'));
      expect(find.textContaining('You can do this once.'), findsOneWidget);
      await screen.tap(find.text('Request verification').last);
      await screen.pass(1000);
      expect(screen.api.sent('POST', _verifyRoute), hasLength(1));
      expect(find.text('Request verification'), findsNothing);
      expect(
        find.descendant(of: find.byType(OrderTile), matching: find.text('Verification requested')),
        findsOneWidget,
      );
    });

    testScreen('copies the whole result as a secret and says so for a while', (screen) async {
      await open(screen, finishedOrder());
      await screen.tap(find.text('Copy'));
      expect(screen.phone.secrets, [report]);
      expect(find.text('Copied'), findsOneWidget);
      expect(spoken('Copied'), findsOne);
      await screen.pass(4000);
      expect(find.text('Copy'), findsOneWidget);
      expect(spoken('Copy'), findsNothing);
    });

    testScreen('copies its codes one by one or all of them', (screen) async {
      await open(
        screen,
        finishedOrder({
          'result': {'code': _codes.join('\r\n'), 'comment': null, 'fileId': null},
        }),
      );
      expect(find.text(_codes.last), findsNothing);
      await screen.tap(find.bySemanticsLabel('Copy code 2'));
      expect(find.text('Code 2 copied'), findsOneWidget);
      await screen.tap(find.text('Copy all'));
      expect(screen.phone.secrets, [_codes[1], _codes.join('\n')]);
      await screen.tap(find.text('Show all 12 codes'));
      expect(find.text(_codes.last), findsOneWidget);
    });

    testScreen('counts the minutes since its steps while it is looked at', (screen) async {
      await open(screen, runningOrder());
      expect(find.text('9 minutes ago'), findsOneWidget);
      _later = const Duration(minutes: 2);
      await screen.tester.pump(const Duration(minutes: 1));
      expect(find.text('11 minutes ago'), findsOneWidget);
    }, clock: () => testNow.add(_later));

    testScreen('is shared with what it brought', (screen) async {
      await open(screen, finishedOrder());
      await screen.tap(find.bySemanticsLabel('Share'));
      expect(
        screen.phone.shared.single,
        'Order #2483\n'
        'Apple All iPhone / iPad / MacBook Full GSX Check - All GSX info & [MDM] Full Report By IMEI/SN\n'
        'IMEI: 356938035643809\n'
        'Completed\n\n$report',
      );
    });

    testScreen('gives its files, and says when one is gone', (screen) async {
      await open(
        screen,
        finishedOrder({
          'inputFileId': 70,
          'result': {'code': null, 'comment': null, 'fileId': 71},
        }),
      );
      expect(find.text('This order has no result to show.'), findsNothing);
      screen.api
        ..on(
          'GET',
          '/client/files/{id}',
          (_) => FakeReply(200, Uint8List.fromList(utf8.encode('%PDF')), {'content-type': 'application/pdf'}),
        )
        ..problem('GET', '/client/files/{id}', 404, 'NOT_FOUND');
      await screen.tap(find.text('Download the result file'));
      expect(screen.phone.saved.single.mimeType, 'application/pdf');
      expect(screen.api.sent('GET', '/client/files/{id}').single.path, '/client/files/71');
      await screen.tap(find.text('Download the input file'));
      expect(find.text('This file is no longer available.'), findsOneWidget);
    });

    testScreen('is ordered again with its quantity and every value', (screen) async {
      final answers = {'imei': '356938035643809', 'network': 'Vodafone UK'};
      await open(
        screen,
        finishedOrder({
          'quantity': 3,
          'answers': [
            for (final MapEntry(:key, :value) in answers.entries) {'key': key, 'label': key, 'value': value},
          ],
        }),
      );
      await screen.tap(find.text('Order again'));
      expect(screen.routes.ordersAgain.single, (serviceId: 5, imei: '356938035643809', quantity: 3));
      expect(screen.routes.inputsAgain.single, answers);
    });

    testScreen('stays on screen when it cannot be read again, and says so', (screen) async {
      await open(screen, runningOrder());
      screen.api.on('GET', orderRoute, (_) => FakeReply.unreachable());
      await screen.tester.drag(find.byType(SingleChildScrollView), const Offset(0, 300));
      await screen.pass(1500);
      expect(find.text('Order #2481'), findsOneWidget);
      expect(find.byType(OrderSteps), findsOneWidget);
      expect(find.textContaining('connection'), findsOneWidget);
    });

    testScreen('can be read again after a failure', (screen) async {
      screen.api.on('GET', orderRoute, (_) => FakeReply.unreachable());
      await screen.signIn(AccountFamily.client);
      await screen.show(const MerchantOrderPage(2481));
      expect(find.text('You are offline'), findsOneWidget);
      screen.api
        ..example('GET', '/store/v1/config')
        ..reply('GET', orderRoute, runningOrder());
      await screen.tap(find.text('Try again'));
      expect(find.byType(OrderSteps), findsOneWidget);
    });

    testScreen('leads to the orders when it is not one of this account', (screen) async {
      screen.api.problem('GET', orderRoute, 404, 'NOT_FOUND');
      await screen.signIn(AccountFamily.client);
      await screen.show(const MerchantOrderPage(9));
      expect(find.text('We could not find this order'), findsOneWidget);
      expect(find.textContaining('Your orders are listed in your account.'), findsOneWidget);
      await screen.tap(find.text('Back to my orders'));
      expect(screen.routes.visited, [const AppDestination.orders()]);
    });

    testScreen('leaves the screen with the account', (screen) async {
      await open(screen, finishedOrder());
      await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
      await screen.pass(1000);
      expect(find.textContaining('356938035643809'), findsNothing);
    });
  });

  group('an order of a tracking token', () {
    Future<void> open(LiveScreen screen, JsonMap order) async {
      await givesTracked(screen, order);
      await screen.show(const TrackedOrderPage(token));
    }

    testScreen('leaves the token on the page only in the link that is copied', (screen) async {
      await open(screen, trackedOrder());
      expect(find.text('Delivered within 10 minutes'), findsOneWidget);
      expect(find.textContaining(token), findsNothing);
      await screen.tap(find.bySemanticsLabel('Copy the link'));
      final link = screen.phone.secrets.single;
      expect(link, endsWith('/en/account/orders/$token'));
      expect(screen.container.read(appLinksProvider).fromStaffLink(link), const AppDestination.order(token));
      expect(find.text('Link copied'), findsOneWidget);
      expect(screen.phone.shared, isEmpty);
    });

    for (final (time, title) in [
      ('1-3 business days', 'Delivered within 1-3 business days'),
      ('1 hr 30 min', 'Delivered within 1 hr 30 min'),
      ('24/7', 'The result will appear here'),
      ('Instant, around the clock', 'The result will appear here'),
    ]) {
      testScreen('makes a sentence of its delivery time only where it is a span: $time', (screen) async {
        await open(
          screen,
          trackedOrder({
            'service': {'name': 'iCloud', 'type': 'imei', 'deliveryTime': time},
          }),
        );
        expect(find.text(title), findsOneWidget);
        expect(find.text(time), findsOneWidget);
      });
    }

    testScreen('that is not there tells a visitor nothing of an account', (screen) async {
      screen.api.problem('GET', trackedRoute, 404, 'NOT_FOUND');
      await screen.show(const TrackedOrderPage(token));
      expect(find.text('We could not find this order'), findsOneWidget);
      expect(find.textContaining('account'), findsNothing);
    });

    testScreen('that was completed keeps a later refund on its page', (screen) async {
      await open(
        screen,
        finishedTracked({
          'timeline': [
            ...finishedTracked()['timeline']! as List<Object?>,
            {'type': 'refund', 'message': 'Refunded', 'createdAt': ago(0)},
          ],
        }),
      );
      expect(find.text('Refunded'), findsOneWidget);
    });

    testScreen('is completed while it is looked at', (screen) async {
      await open(screen, trackedOrder());
      screen.api.reply('GET', trackedRoute, finishedTracked());
      await screen.tester.pump(_period);
      await screen.pass(300);
      expect(find.text('Result'), findsNothing);
      await screen.pass(3000);
      expect(find.text('Status: Clean. Carrier: unlocked. Not on the GSMA blacklist.'), findsOneWidget);
    });

    testScreen('leads to its service, the support and the receipt', (screen) async {
      await open(screen, finishedTracked());
      await screen.tap(find.text('Order again'));
      await screen.tap(find.byType(OrderNote));
      expect(screen.routes.visited, [
        const AppDestination.services(search: 'iCloud Clean / Lost Check'),
        const AppDestination.support(order: token),
      ]);
      screen.api
        ..on(
          'GET',
          '$trackedRoute/receipt',
          (_) => FakeReply(200, Uint8List.fromList(utf8.encode('%PDF')), {'content-type': 'application/pdf'}),
        )
        ..problem('GET', '$trackedRoute/receipt', 404, 'NOT_FOUND')
        ..problem('GET', '$trackedRoute/receipt', 503, 'UNAVAILABLE');
      await screen.tap(find.text('Download receipt'));
      expect(screen.phone.saved.single.name, 'receipt.pdf');
      await screen.tap(find.text('Download receipt'));
      expect(find.text('This order has no receipt.'), findsOneWidget);
      await screen.tap(find.text('Download receipt'));
      expect(find.text('This is temporarily unavailable. Try again in a moment.'), findsOneWidget);
    });

    testScreen('says where a refund shows when there is none yet', (screen) async {
      await open(
        screen,
        rejectedTracked({'timeline': (rejectedTracked()['timeline']! as List<Object?>).take(3).toList()}),
      );
      expect(find.byType(ReturnedCard), findsNothing);
      expect(find.textContaining('Check the progress below for a refund'), findsOneWidget);
    });
  });

  group('the lines of a result', () {
    test('are names with values when most of them are written so', () {
      final lines = resultLines('Model: iPhone 13\r\n\r\nSIM lock : Unlocked\nNo repairs found\nWarranty:');
      expect(lines, [
        (name: 'Model', value: 'iPhone 13'),
        (name: 'SIM lock', value: 'Unlocked'),
        (name: null, value: 'No repairs found'),
        (name: null, value: 'Warranty:'),
      ]);
      expect(lines!.map(saysUnlocked), [false, true, false, false]);
    });

    test('stay one text when they are not', () {
      for (final text in [
        'Unlocked: code 8842 1113',
        'Your device is clean.\nSee https://example.com/a\nDone at 10:46',
        'Note: read this first\nEnter the code\nWait a minute\nRestart the phone',
        'AA:BB:CC:DD:EE:FF\n00:11:22:33:44:55',
      ]) {
        expect(resultLines(text), isNull, reason: text);
      }
    });

    test('say a lock is off only for a lock', () {
      expect(saysUnlocked((name: 'Find My iPhone', value: 'OFF')), isTrue);
      expect(saysUnlocked((name: 'iCloud status', value: 'Lost')), isFalse);
      expect(saysUnlocked((name: 'Warranty', value: 'Off')), isFalse);
    });
  });
}

/// What the phone is asked to let the hand feel.
List<Object?> _haptics(WidgetTester tester) {
  final felt = <Object?>[];
  final messenger = tester.binding.defaultBinaryMessenger
    ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
      return null;
    });
  addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return felt;
}
