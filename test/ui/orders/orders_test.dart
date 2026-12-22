import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/presentation/merchant_order_page.dart';
import 'package:imei_hub/features/orders/presentation/orders_list.dart';
import 'package:imei_hub/features/orders/presentation/orders_rows.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart' show MaterialPageRoute;

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'order_answers.dart' show finishedOrder, orderRoute, runningOrder;
import 'orders_answers.dart';

const _merchantList = '/client/orders';
const _customerList = '/store/v1/me/orders';
const _export = '/client/orders/export';
const _tokens = ['guest-token-number-one', 'guest-token-number-two', 'guest-token-number-three'];

/// A field of the sheet by its label, as a screen reader names it.
Finder _field(String label) => find.bySemanticsLabel(RegExp('^$label, '));

Finder _button(String label) => find.bySemanticsLabel(label);

/// The order row that shows [text].
Finder _row(Type type, String text) => find.ancestor(of: find.textContaining(text), matching: find.byType(type));

void main() {
  setUpAll(loadAppFont);

  group('pictures', () {
    screenPictures('orders_list_board', prepare: (screen) => screen.enterMerchant(boardRows), page: ordersTab);

    screenPictures(
      'orders_list_customer',
      prepare: (screen) => screen.enterCustomer([
        customerRow(
          4023,
          'processing',
          service: unlock,
          price: '13.7500',
          tax: '2.7500',
          currency: 'GBP',
          token: _tokens[0],
          at: '2026-11-09T17:20:00.000Z',
        ),
        customerRow(4022, 'completed', price: '13.7500', tax: '2.7500', currency: 'GBP', token: _tokens[1]),
        customerRow(4021, 'rejected', service: frp, price: '20.5500', at: '2026-11-08T18:20:00.000Z'),
      ]),
      page: ordersTab,
    );

    screenPictures(
      'orders_list_visitor',
      prepare: (screen) => screen.keepOrders({
        _tokens[0]: () => FakeReply(200, trackedOrder('processing', service: unlock, delivery: '2 days')),
        _tokens[1]: () => FakeReply(200, trackedOrder('completed', at: '2026-11-08T16:05:00.000Z')),
        _tokens[2]: FakeReply.unreachable,
      }),
      page: ordersTab,
    );

    screenPictures('orders_list_empty', prepare: (screen) => screen.enterCustomer(const []), page: ordersTab);

    screenPictures(
      'orders_list_no_match',
      prepare: (screen) async {
        screen.api.on('GET', _merchantList, (_) => page(boardRows));
        await screen.enterMerchant(const []);
      },
      page: ordersTab,
      after: (screen) async {
        await screen.type(find.byType(EditableText), '2500');
        await screen.pass();
      },
    );

    screenPictures(
      'orders_list_filters',
      prepare: (screen) => screen.enterMerchant(boardRows),
      page: ordersTab,
      after: (screen) async {
        await screen.tap(_button('Filters'));
        await screen.tap(_field('Sort by'));
        await screen.tap(find.text('Highest total'));
      },
    );
  });

  group('a merchant', () {
    testScreen('searches once the typing stops, and by one state', (screen) async {
      await screen.enterMerchant(boardRows);
      await screen.show(ordersTab());
      expect(screen.lastQuery(_merchantList), {
        '_start': ['0'],
        '_end': ['25'],
        '_sort': ['createdAt'],
        '_order': ['desc'],
      });

      for (final text in ['3', '35', '3569 ']) {
        await screen.type(find.byType(EditableText), text);
        await screen.tester.pump(const Duration(milliseconds: 100));
      }
      await screen.pass();
      expect(screen.api.sent('GET', _merchantList), hasLength(2));
      expect(screen.lastQuery(_merchantList)['q'], ['3569']);

      await screen.tap(find.text('Rejected').first);
      expect(screen.lastQuery(_merchantList), containsPair('status', ['rejected']));
      expect(screen.lastQuery(_merchantList), containsPair('q', ['3569']));

      await screen.tap(_button('Clear'));
      expect(screen.lastQuery(_merchantList).keys, isNot(contains('q')));
      expect(screen.lastQuery(_merchantList)['status'], ['rejected']);
    });

    testScreen('narrows the list in the sheet and clears it again', (screen) async {
      screen.api
        ..on('GET', _merchantList, (_) => page(boardRows))
        ..on('GET', _merchantList, (_) => page(const []))
        ..on('GET', _merchantList, (_) => page(boardRows));
      await screen.enter(AccountFamily.client);
      await screen.show(ordersTab());
      await screen.tap(_button('Filters'));

      await screen.tap(_field('Order status'));
      await screen.tap(find.text('Pending').last);
      await screen.tap(_field('Type'));
      await screen.tap(find.text('Server'));
      await screen.tap(_field('Sort by'));
      await screen.tap(find.text('Oldest first'));
      await screen.tap(_field('Days'));
      await screen.tap(find.bySemanticsLabel('Nov 3, 2026'));
      await screen.tap(find.bySemanticsLabel('Nov 7, 2026'));
      await screen.tap(find.text('Show'));
      expect(_button('Days, Nov 3, 2026 to Nov 7, 2026'), findsOne);
      expect(screen.api.sent('GET', _merchantList), hasLength(1));

      await screen.tap(find.text('Apply filters'));
      await screen.settle();
      expect(screen.lastQuery(_merchantList), {
        '_start': ['0'],
        '_end': ['25'],
        '_sort': ['createdAt'],
        '_order': ['asc'],
        'status': ['pending'],
        'type': ['server'],
        'createdAt_gte': ['2026-11-03T00:00:00.000Z'],
        'createdAt_lte': ['2026-11-07T23:59:59.999Z'],
      });
      expect(find.text('No orders match'), findsOne);
      expect(_button('Filters, 4 set'), findsOne);

      await screen.tap(find.text('Clear filters'));
      await screen.settle();
      expect(screen.lastQuery(_merchantList).keys, isNot(contains('status')));
      expect(_button('Filters'), findsOne);
      expect(find.text('Running now'), findsOne);
    });

    testScreen('keeps the search when the sheet clears its filters', (screen) async {
      await screen.enterMerchant(boardRows);
      await screen.show(ordersTab());
      await screen.type(find.byType(EditableText), 'apple');
      await screen.pass();
      await screen.tap(find.text('Completed').first);
      await screen.tap(_button('Filters'));
      await screen.tap(find.text('Clear filters'));
      await screen.tap(find.text('Apply filters'));
      await screen.settle();
      expect(screen.lastQuery(_merchantList)['q'], ['apple']);
      expect(screen.lastQuery(_merchantList).keys, isNot(contains('status')));
    });

    testScreen('keeps a closed sheet from changing anything', (screen) async {
      await screen.enterMerchant(boardRows);
      await screen.show(ordersTab());
      await screen.tap(_button('Filters'));
      await screen.tap(_field('Order status'));
      await screen.tap(find.text('Pending').last);
      await screen.tester.tapAt(const Offset(200, 60));
      await screen.settle();
      expect(find.text('Apply filters'), findsNothing);
      expect(screen.api.sent('GET', _merchantList), hasLength(1));
    });

    testScreen('saves the orders of the list as a file, once', (screen) async {
      await screen.enterMerchant(boardRows);
      screen.api.on('GET', _export, (_) async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        return FakeReply(200, 'id,status', {'content-type': 'text/csv'});
      });
      await screen.show(ordersTab());
      await screen.tap(_button('Filters'));
      await screen.tap(_field('Order status'));
      await screen.tap(find.text('Completed').last);
      await screen.tester.tap(find.text('Export CSV'));
      await screen.tester.pump();
      await screen.tester.tap(find.bySemanticsLabel('Export CSV, in progress'), warnIfMissed: false);
      await screen.settle();
      expect(screen.api.sent('GET', _export).single.query, containsPair('status', ['completed']));
      expect(screen.lastQuery(_merchantList)['status'], ['completed']);
      expect(screen.phone.saved, hasLength(1));
      expect(find.text('File saved'), findsOne);
      expect(find.text('Apply filters'), findsNothing);
    });

    for (final (outcome, answer, told) in [
      ('gets the file', FakeReply(200, 'id,status', {'content-type': 'text/csv'}), 'File saved'),
      (
        'is told why there is none',
        problemReply(422, 'VALIDATION'),
        'There are too many orders for one file. Narrow the filters and try again.',
      ),
    ]) {
      testScreen('who closes the sheet while the file is made $outcome', (screen) async {
        await screen.enterMerchant(boardRows);
        final file = Completer<FakeReply>();
        screen.api.on('GET', _export, (_) => file.future);
        await screen.show(ordersTab());
        await screen.tap(_button('Filters'));
        await screen.tap(find.text('Export CSV'));
        await screen.tester.tapAt(const Offset(200, 60));
        await screen.settle();
        expect(find.text('Apply filters'), findsNothing);

        await screen.tap(_button('Filters'));
        expect(find.bySemanticsLabel(RegExp('^Export CSV, ')), findsOne);
        await screen.tester.tapAt(const Offset(200, 60));
        await screen.settle();

        file.complete(answer);
        await screen.pass();
        expect(find.text(told), findsOne);
        expect(screen.phone.saved, hasLength(answer.status == 200 ? 1 : 0));
        expect(screen.api.sent('GET', _export), hasLength(1));
      });
    }

    testScreen('keeps the choice open that was opened while the file is made', (screen) async {
      // Without a notice over the buttons.
      screen.phone.savesFiles = false;
      await screen.enterMerchant(boardRows);
      screen.api.on('GET', _export, (_) async {
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        return FakeReply(200, 'id,status', {'content-type': 'text/csv'});
      });
      await screen.show(ordersTab());
      await screen.tap(_button('Filters'));
      await screen.tap(find.text('Export CSV'));
      await screen.tap(_field('Sort by'));
      await screen.settle();
      expect(find.bySemanticsLabel('Export CSV, in progress'), findsNothing);
      await screen.tap(find.text('Oldest first'));
      await screen.tap(find.text('Apply filters'));
      expect(screen.lastQuery(_merchantList)['_order'], ['asc']);
    });

    testScreen('keeps the rows as they are when the sheet changes nothing', (screen) async {
      await screen.enterMerchant(boardRows);
      await screen.show(ordersTab());
      final rows = screen.tester.state(find.byType(OrderGroups));
      await screen.tap(_button('Filters'));
      await screen.tap(find.text('Apply filters'));
      await screen.settle();
      screen.container.read(liveBusProvider).add(ordersChanged);
      await screen.settle();
      expect(screen.api.sent('GET', _merchantList), hasLength(2));
      expect(screen.tester.state(find.byType(OrderGroups)), same(rows));
    });

    testScreen('is told to narrow the filters when there are too many orders for a file', (screen) async {
      await screen.enterMerchant(boardRows);
      screen.api.problem('GET', _export, 422, 'VALIDATION');
      await screen.show(ordersTab());
      await screen.tap(_button('Filters'));
      await screen.tap(find.text('Export CSV'));
      expect(find.text('There are too many orders for one file. Narrow the filters and try again.'), findsOne);
      expect(find.text('Apply filters'), findsOne);
      expect(screen.phone.saved, isEmpty);
    });

    testScreen('opens an order by its number', (screen) async {
      await screen.enterMerchant(boardRows);
      await screen.show(ordersTab());
      await screen.tap(find.textContaining('Griffin'));
      await screen.tap(find.textContaining('#2478'));
      expect(screen.routes.visited, const [AppDestination.order('2482'), AppDestination.order('2478')]);
    });

    testScreen('loads the next page while the list is scrolled, and again after a failure', (screen) async {
      final all = [for (var id = 40; id > 0; id--) merchantRow(id, 'completed')];
      var offline = false;
      screen.api.on('GET', _merchantList, (request) {
        if (offline) return FakeReply.unreachable();
        return request.query['_start']!.single == '0' ? page(all.sublist(0, 25), 40) : page(all.sublist(25), 40);
      });
      await screen.enter(AccountFamily.client);
      await screen.show(ordersTab());
      final list = find.byType(CustomScrollView);
      offline = true;
      await screen.tester.drag(list, const Offset(0, -3000));
      // The API client tries a read again by itself before it gives up.
      for (var i = 0; i < 10 && find.text('Try again').evaluate().isEmpty; i++) {
        await screen.pass();
      }
      expect(screen.lastQuery(_merchantList)['_start'], ['25']);
      offline = false;
      await screen.tap(find.text('Try again'));
      await screen.tester.drag(list, const Offset(0, -3000));
      await screen.pass();
      expect(find.textContaining('#1 '), findsOne);
    });

    testScreen('keeps the rows in their place when a later page brings running orders', (screen) async {
      final first = [merchantRow(100, 'pending'), for (var id = 99; id > 75; id--) merchantRow(id, 'completed')];
      screen.api
        ..on('GET', _merchantList, (_) => page(first, 50))
        ..on('GET', _merchantList, (_) async {
          await Future<void>.delayed(const Duration(seconds: 1));
          return page([for (var id = 75; id > 50; id--) merchantRow(id, 'processing')], 50);
        });
      await screen.enter(AccountFamily.client);
      await screen.show(ordersTab());
      await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
      await screen.pass(200);
      final row = _row(FinishedOrderRow, '#84 ');
      final place = screen.tester.getTopLeft(row);
      expect(screen.api.sent('GET', _merchantList), hasLength(2));
      await screen.pass(2000);
      expect(screen.tester.getTopLeft(row), place);
      expect(find.byType(RunningOrderRow, skipOffstage: false), findsNWidgets(26));
    });

    testScreen('sees an order with a status of a newer API as one that still runs', (screen) async {
      await screen.enterMerchant([merchantRow(2, 'on_hold'), merchantRow(1, 'completed')]);
      await screen.show(ordersTab());
      final row = _row(RunningOrderRow, 'In progress');
      expect(row, findsOne);
      expect(
        screen.tester.widget<OrderOrbit>(find.descendant(of: row, matching: find.byType(OrderOrbit))).stage,
        OrbitStage.pending,
      );
    });

    testScreen('sees the ring close before a finished order moves down', (screen) async {
      screen.api
        ..on('GET', _merchantList, (_) => page([merchantRow(2, 'processing'), merchantRow(1, 'completed')]))
        ..on('GET', _merchantList, (_) => page([merchantRow(2, 'completed'), merchantRow(1, 'completed')]));
      await screen.enter(AccountFamily.client);
      await screen.show(ordersTab());
      screen.container.read(liveBusProvider).add(ordersChanged);
      OrbitStage? stage() => screen.tester.widgetList<OrderOrbit>(find.byType(OrderOrbit)).firstOrNull?.stage;
      final semantics = screen.tester.ensureSemantics();
      bool isReadOut() =>
          screen.tester.getSemantics(find.byType(RunningOrderRow)).getSemanticsData().flagsCollection.isLiveRegion;
      expect(isReadOut(), isFalse);
      for (var i = 0; i < 100 && stage() != OrbitStage.completed; i++) {
        await screen.pass(50);
      }
      expect(stage(), OrbitStage.completed);
      expect(isReadOut(), isTrue);
      semantics.dispose();
      expect(find.byType(FinishedOrderRow), findsOne);
      await screen.pass(3000);
      expect(find.text('Running now'), findsNothing);
      expect(find.byType(FinishedOrderRow), findsNWidgets(2));
    });

    testScreen('sees a rejected order without the gold of one that runs, in its word as in its ring', (screen) async {
      screen.api
        ..on('GET', _merchantList, (_) => page([merchantRow(2, 'processing')]))
        ..on('GET', _merchantList, (_) => page([merchantRow(2, 'rejected')]));
      await screen.enter(AccountFamily.client);
      await screen.show(ordersTab());
      Finder word(String status) => find.descendant(of: find.byType(RunningOrderRow), matching: find.text(status));
      Color? colorOf(String status) => screen.tester.widget<Text>(word(status)).style?.color;
      expect(colorOf('Processing'), AppColors.gold);
      screen.container.read(liveBusProvider).add(ordersChanged);
      for (var i = 0; i < 100 && word('Rejected').evaluate().isEmpty; i++) {
        await screen.pass(50);
      }
      expect(colorOf('Rejected'), isNot(AppColors.gold));
    });

    testScreen('sees an order that ended on its own page finished at once, with no second ring or touch', (
      screen,
    ) async {
      final felt = <Object?>[];
      screen.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
        return null;
      });
      addTearDown(
        () => screen.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      var status = 'processing';
      screen.api.on('GET', _merchantList, (_) => page([merchantRow(2483, status), merchantRow(1, 'completed')]));
      screen.api
        ..example('GET', '/store/v1/config')
        ..reply('GET', orderRoute, runningOrder({'id': 2483}));
      await screen.enter(AccountFamily.client);
      await screen.show(ordersTab());
      final navigator = screen.tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(MaterialPageRoute<void>(builder: (_) => const MerchantOrderPage(2483))).ignore();
      await screen.settle();

      status = 'completed';
      screen.api.reply('GET', orderRoute, finishedOrder());
      screen.container.read(liveBusProvider).add(ordersChanged);
      await screen.pass(3000);
      expect(felt, hasLength(1));

      navigator.pop();
      await screen.pass(600);
      expect(find.text('Running now'), findsNothing);
      expect(find.byType(FinishedOrderRow), findsNWidgets(2));
      await screen.pass(3000);
      expect(felt, hasLength(1));
    });

    testScreen('sees a new order slide in over those that were there', (screen) async {
      screen.api
        ..on('GET', _merchantList, (_) => page([merchantRow(1, 'completed')]))
        ..on('GET', _merchantList, (_) => page([merchantRow(2, 'completed'), merchantRow(1, 'completed')]));
      await screen.enter(AccountFamily.client);
      await screen.show(ordersTab());
      screen.container.read(liveBusProvider).add(ordersChanged);
      double top() => screen.tester.getTopLeft(_row(FinishedOrderRow, '#1 ')).dy;
      final before = top();
      for (var i = 0; i < 100 && find.byType(FinishedOrderRow).evaluate().length < 2; i++) {
        await screen.pass(50);
      }
      final height = screen.tester.getSize(_row(FinishedOrderRow, '#1 ')).height;
      expect(top() - before, lessThan(height));
      await screen.pass();
      expect(top() - before, height);
    });

    testScreen('finds the grey shapes where the rows come', (screen) async {
      final answer = Completer<FakeReply>();
      screen.api.on('GET', _merchantList, (_) => answer.future);
      await screen.enter(AccountFamily.client);
      await screen.show(ordersTab());
      // The first shape is that of the title, the second that of the first picture.
      final place = screen.tester.getTopLeft(find.byType(Bone).at(1));
      answer.complete(page([merchantRow(1, 'completed')]));
      await screen.settle();
      expect(find.byType(Bone), findsNothing);
      expect(screen.tester.getTopLeft(find.byType(Plate)), place);
    });

    testScreen('sees nothing of the account after it signed out', (screen) async {
      await screen.enterMerchant(boardRows);
      await screen.show(ordersTab());
      await screen.type(find.byType(EditableText), 'x');
      screen.api.reply('POST', '/client/auth/logout', null);
      await screen.tester.runAsync(() => screen.container.read(sessionControllerProvider.notifier).signOut());
      await screen.settle();
      expect(find.textContaining('Griffin'), findsNothing);
      expect(find.byType(EditableText), findsNothing);
      expect(find.text('Sign in'), findsOne);
      expect(screen.api.sent('GET', _merchantList), hasLength(1));
    });
  });

  group('a customer', () {
    testScreen('opens an order with its token, and none that has no page', (screen) async {
      await screen.enterCustomer([
        customerRow(4022, 'completed', token: _tokens[0], price: '13.7500', tax: '2.7500', currency: 'GBP'),
        customerRow(4021, 'completed', service: frp),
      ]);
      await screen.show(ordersTab());
      expect(find.text(r'Plus VAT $2.75 · Paid in GBP'), findsOne);
      await screen.tap(find.textContaining('SF-4021'));
      expect(screen.routes.visited, isEmpty);
      await screen.tap(find.textContaining('SF-4022'));
      expect(screen.routes.visited, [AppDestination.order(_tokens[0])]);
    });

    testScreen('sees what a running order cost, which its page does not say', (screen) async {
      await screen.enterCustomer([
        customerRow(4023, 'processing', token: _tokens[0], price: '13.7500', tax: '2.7500', currency: 'GBP'),
        customerRow(4022, 'pending', service: frp, price: '20.5500', token: _tokens[1]),
      ]);
      await screen.show(ordersTab());
      expect(find.text(r'$13.75 · Plus VAT $2.75 · Paid in GBP'), findsOne);
      expect(find.text(r'$20.55'), findsOne);
    });

    testScreen('sees the orders of one state', (screen) async {
      screen.api
        ..on('GET', _customerList, (_) => page([customerRow(4021, 'completed')]))
        ..on('GET', _customerList, (_) => page(const []));
      await screen.enterCustomer([customerRow(4021, 'completed')]);
      await screen.show(ordersTab());
      await screen.tap(find.text('Rejected'));
      await screen.settle();
      expect(screen.lastQuery(_customerList)['status'], ['rejected']);
      expect(find.text('No rejected orders'), findsOne);
      await screen.tap(find.text('Clear filters'));
      await screen.settle();
      expect(screen.lastQuery(_customerList).keys, isNot(contains('status')));
      expect(find.text('Finished'), findsOne);
    });

    testScreen('without orders finds the way to the first one', (screen) async {
      await screen.enterCustomer(const []);
      await screen.show(ordersTab());
      expect(find.text('All'), findsNothing);
      await screen.tap(find.text('Browse services'));
      expect(screen.routes.visited, const [AppDestination.services()]);
    });

    testScreen('tries again after the list could not be read', (screen) async {
      var offline = true;
      screen.api.on(
        'GET',
        _customerList,
        (_) => offline ? FakeReply.unreachable() : page([customerRow(4021, 'completed')]),
      );
      await screen.enter(AccountFamily.store);
      await screen.show(ordersTab());
      await screen.pass(3000);
      expect(find.text('You are offline'), findsOne);
      offline = false;
      await screen.tap(find.text('Try again'));
      await screen.settle();
      expect(find.textContaining('SF-4021'), findsOne);
    });

    testScreen('keeps the list when a pull finds no connection', (screen) async {
      screen.api
        ..on('GET', _customerList, (_) => page([customerRow(4021, 'completed')]))
        ..on('GET', _customerList, (_) => FakeReply.unreachable());
      await screen.enter(AccountFamily.store);
      await screen.show(ordersTab());
      await screen.tester.fling(find.byType(PullToRefresh), const Offset(0, 400), 1000);
      await screen.pass(3000);
      expect(screen.api.sent('GET', _customerList).length, greaterThan(1));
      expect(find.textContaining('SF-4021'), findsOne);
      expect(find.textContaining('connection'), findsOne);
    });
  });

  testScreen('someone whose session cannot be reached tries again', (screen) async {
    var offline = true;
    screen.api.on('GET', '/client/orders', (_) => page([merchantRow(1, 'completed')]));
    await screen.enter(AccountFamily.client);
    final me = contractRoute('GET', '/client/auth/me').example;
    screen.api.on(
      'GET',
      '/client/auth/me',
      (_) => offline ? FakeReply.unreachable() : FakeReply(200, me, {'x-csrf-token': 'csrf-1'}),
    );
    final session = screen.container.read(sessionControllerProvider.notifier);
    await screen.tester.runAsync(session.restore);
    await screen.show(ordersTab());
    expect(find.text('You are offline'), findsOne);
    expect(screen.api.sent('GET', _merchantList), isEmpty);
    offline = false;
    await screen.tap(find.text('Try again'));
    await screen.settle();
    expect(find.byType(FinishedOrderRow), findsOne);
  });

  group('a visitor', () {
    testScreen('sees the orders of this phone, the newest first', (screen) async {
      await screen.keepOrders({
        _tokens[0]: () => FakeReply(200, trackedOrder('completed', service: frp, at: '2026-11-07T10:00:00.000Z')),
        _tokens[1]: () => FakeReply(200, trackedOrder('completed')),
        _tokens[2]: () => FakeReply(200, trackedOrder('pending', service: griffin)),
      });
      await screen.show(ordersTab());
      expect(find.text('Delivered within 5 min'), findsOne);
      expect(
        screen.tester.getTopLeft(find.textContaining('Apple')).dy,
        lessThan(screen.tester.getTopLeft(find.textContaining('Samsung')).dy),
      );
      await screen.tap(find.textContaining('Apple'));
      await screen.tap(find.text('Sign in'));
      expect(screen.routes.visited, [AppDestination.order(_tokens[1]), const AppDestination.signIn()]);
    });

    testScreen('reads one again that could not be read', (screen) async {
      var offline = true;
      await screen.keepOrders({
        _tokens[0]: () => FakeReply(200, trackedOrder('completed')),
        _tokens[1]: () => offline ? FakeReply.unreachable() : FakeReply(200, trackedOrder('completed', service: frp)),
      });
      await screen.show(ordersTab());
      expect(find.text('Not loaded'), findsOne);
      expect(find.byType(FinishedOrderRow), findsOne);
      // Still not there: that is told, and the row stays.
      await screen.tap(find.text('Kept order'));
      await screen.settle();
      expect(find.byType(OrbitSpinner), findsNothing);
      expect(find.textContaining('Could not reach the server'), findsNWidgets(2));
      offline = false;
      await screen.tester.tap(find.text('Kept order'));
      await screen.tester.pump();
      expect(find.byType(OrbitSpinner), findsOne);
      await screen.settle();
      expect(find.text('Not loaded'), findsNothing);
      expect(find.byType(FinishedOrderRow), findsNWidgets(2));
    });

    testScreen('is told when none could be read', (screen) async {
      var offline = true;
      await screen.keepOrders({
        _tokens[0]: () => offline ? FakeReply.unreachable() : FakeReply(200, trackedOrder('completed')),
      });
      await screen.show(ordersTab());
      expect(find.text('You are offline'), findsOne);
      offline = false;
      await screen.tap(find.text('Try again'));
      await screen.settle();
      expect(find.byType(FinishedOrderRow), findsOne);
    });

    testScreen('no longer sees an order the shop does not have', (screen) async {
      await screen.keepOrders({_tokens[0]: () => problemReply(404, 'NOT_FOUND')});
      await screen.show(ordersTab());
      expect(find.text('No orders yet'), findsOne);
      expect(find.text('Sign in'), findsOne);
      expect(await screen.tester.runAsync(screen.container.read(guestOrdersProvider).all), isEmpty);
    });
  });
}
