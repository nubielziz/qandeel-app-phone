import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/orders/application/merchant_order_controllers.dart';
import 'package:imei_hub/features/orders/application/order_form_controller.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'orders_fixtures.dart';

/// A page of the merchant's orders with these ids.
FakeReply _page(List<int> ids, int total) =>
    FakeReply(200, [for (final id in ids) orderRow(id: id)], {'x-total-count': '$total'});

void main() {
  late TestApp app;

  setUp(() => app = TestApp());

  List<int> ids() => [for (final order in app.container.read(merchantOrdersProvider).requireValue.items) order.id];

  test('the merchant list reads 25 rows a page, and another filter starts a new list', () async {
    app.api
      ..on('GET', '/client/orders', (_) => _page([3, 2], 3))
      ..on('GET', '/client/orders', (_) => _page([1], 3))
      ..on('GET', '/client/orders', (_) => _page([2], 1));
    await app.signIn(AccountFamily.client);
    app.watch(merchantOrdersProvider);
    await pumpEventQueue();
    await app.container.read(merchantOrdersProvider.notifier).loadMore();
    expect(ids(), [3, 2, 1]);
    expect(app.api.sent('GET', '/client/orders').first.query['_end'], ['25']);

    app.container
        .read(merchantOrderFilterProvider.notifier)
        .apply(const MerchantOrderFilter(statuses: {OrderStatus.pending}, from: '2026-11-01'));
    expect(app.container.read(merchantOrdersProvider).value, isNull);
    await pumpEventQueue();
    expect(ids(), [2]);
    final sent = app.api.sent('GET', '/client/orders').last;
    expect(sent.query['status'], ['pending']);
    expect(sent.query['createdAt_gte'], ['2026-11-01T00:00:00.000Z']);
    expect(sent.query['_start'], ['0']);
  });

  /// The orders on screen of a [family] account, as 'id status'.
  List<String> shown(AccountFamily family) => family.isMerchant
      ? [
          for (final order in app.container.read(merchantOrdersProvider).requireValue.items)
            '${order.id} ${order.status.name}',
        ]
      : [
          for (final order in app.container.read(retailOrdersProvider).requireValue.items)
            '${order.id} ${order.status.name}',
        ];

  for (final (family, route, pages) in [
    (AccountFamily.client, '/client/orders', 75),
    (AccountFamily.store, '/store/v1/me/orders', 60),
  ]) {
    test('a live event reads every loaded order of a ${family.name} account again, so nobody loses their place', () {
      fakeAsync((time) {
        final row = (contractRoute('GET', route).example! as List<dynamic>).first as Map<String, dynamic>;
        final rows = [
          for (var id = 90; id > 0; id--) {...row, 'id': id, 'status': 'processing'},
        ];
        app.api.on('GET', route, (request) => pageOf(rows, request));
        app.signIn(family).ignore();
        time.elapse(Duration.zero);
        family.isMerchant ? app.watch(merchantOrdersProvider) : app.watch(retailOrdersProvider);
        time.elapse(Duration.zero);
        for (var page = 2; page <= 3; page++) {
          (family.isMerchant
                  ? app.container.read(merchantOrdersProvider.notifier).loadMore()
                  : app.container.read(retailOrdersProvider.notifier).loadMore())
              .ignore();
          time.elapse(Duration.zero);
        }
        expect(shown(family), [for (var id = 90; id > 90 - pages; id--) '$id processing']);

        rows[55] = {...rows[55], 'status': 'completed'};
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
        time.elapse(const Duration(seconds: 1));
        expect(shown(family), [for (var id = 90; id > 90 - pages; id--) id == 35 ? '35 completed' : '$id processing']);
        final sent = app.api.sent('GET', route);
        expect(sent, hasLength(4));
        expect((sent.last.query['_start']!.single, sent.last.query['_end']!.single), ('0', '$pages'));
      });
    });
  }

  test('the retail list reads 20 rows a page, of the chosen statuses or all', () async {
    app.api.example('GET', '/store/v1/me/orders');
    await app.signIn(AccountFamily.store);
    app.watch(retailOrdersProvider);
    await pumpEventQueue();
    expect(app.api.sent('GET', '/store/v1/me/orders').single.query, {
      '_start': ['0'],
      '_end': ['20'],
    });
    expect(app.container.read(retailOrdersProvider).requireValue.items.single.number, 'SF-4021');

    final statuses = app.container.read(retailOrderStatusesProvider.notifier);
    for (final (chosen, sent) in [
      ({OrderStatus.rejected}, ['rejected']),
      (OrderStatus.inProgress, ['pending', 'processing']),
      (<OrderStatus>{}, null),
    ]) {
      statuses.choose(chosen);
      await pumpEventQueue();
      expect(app.api.sent('GET', '/store/v1/me/orders').last.query['status'], sent);
    }
    final asked = app.api.sent('GET', '/store/v1/me/orders').length;
    statuses.choose({});
    await pumpEventQueue();
    expect(app.api.sent('GET', '/store/v1/me/orders'), hasLength(asked), reason: 'nothing else was chosen');
  });

  for (final (family, route) in [
    (AccountFamily.client, '/client/orders'),
    (AccountFamily.store, '/store/v1/me/orders'),
  ]) {
    test('the orders in progress of a ${family.name} account are the total of one row, kept when a read fails', () {
      fakeAsync((time) {
        app.api.on('GET', route, (_) => FakeReply(200, <Object>[], {'x-total-count': '4'}));
        app.signIn(family).ignore();
        time.elapse(Duration.zero);
        app.watch(ordersInProgressProvider);
        time.elapse(Duration.zero);
        expect(app.container.read(ordersInProgressProvider).requireValue, 4);
        expect(app.api.sent('GET', route).single.query, {
          '_start': ['0'],
          '_end': ['1'],
          'status': ['pending', 'processing'],
        });

        app.api.problem('GET', route, 500, 'INTERNAL_ERROR');
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
        time.elapse(const Duration(seconds: 1));
        expect(app.api.sent('GET', route), hasLength(2));
        expect(app.container.read(ordersInProgressProvider).requireValue, 4);
      });
    });
  }

  for (final (what, provider, query) in [
    (
      'the five latest orders',
      latestRetailOrdersProvider,
      {
        '_start': ['0'],
        '_end': ['5'],
      },
    ),
    (
      'the orders in progress',
      retailOrdersInProgressProvider,
      {
        '_start': ['0'],
        '_end': ['20'],
        'status': ['pending', 'processing'],
      },
    ),
  ]) {
    test('$what of a customer are the same whatever the list is narrowed to, and follow order events', () {
      fakeAsync((time) {
        app.api.example('GET', '/store/v1/me/orders', total: 29);
        app.signIn(AccountFamily.store).ignore();
        time.elapse(Duration.zero);
        app.watch(retailOrderStatusesProvider);
        app.container.read(retailOrderStatusesProvider.notifier).choose({OrderStatus.rejected});
        app.watch(provider);
        time.elapse(Duration.zero);
        expect(app.api.sent('GET', '/store/v1/me/orders').single.query, query);
        expect(app.container.read(provider).requireValue.total, 29);
        expect(app.container.read(provider).requireValue.items.single.number, 'SF-4021');
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
        time.elapse(const Duration(seconds: 1));
        expect(app.api.sent('GET', '/store/v1/me/orders'), hasLength(2));
      });
    });
  }

  test('the orders a merchant has in progress are asked for as such, and follow order events', () {
    fakeAsync((time) {
      app.api.on('GET', '/client/orders', (_) => _page([3, 2], 7));
      app.signIn(AccountFamily.client).ignore();
      time.elapse(Duration.zero);
      app.watch(merchantOrdersInProgressProvider);
      time.elapse(Duration.zero);
      final sent = app.api.sent('GET', '/client/orders').single;
      expect(sent.query['status'], ['pending', 'processing']);
      expect(sent.query['_end'], ['20']);
      final orders = app.container.read(merchantOrdersInProgressProvider).requireValue;
      expect(orders.total, 7);
      expect([for (final order in orders.items) order.id], [3, 2]);

      app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
      time.elapse(const Duration(seconds: 1));
      expect(app.api.sent('GET', '/client/orders'), hasLength(2));
      app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
      time.elapse(Duration.zero);
      expect(app.container.read(merchantOrdersInProgressProvider).value, isNull);
    });
  });

  test('the number, the latest orders and those in progress are gone after a sign-out', () async {
    app.api.example('GET', '/store/v1/me/orders', total: 9);
    await app.signIn(AccountFamily.store);
    app
      ..watch(ordersInProgressProvider)
      ..watch(latestRetailOrdersProvider)
      ..watch(retailOrdersInProgressProvider);
    await pumpEventQueue();
    app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
    await pumpEventQueue();
    expect(app.container.read(ordersInProgressProvider).value, isNull);
    expect(app.container.read(latestRetailOrdersProvider).value, isNull);
    expect(app.container.read(retailOrdersInProgressProvider).value, isNull);
  });

  test('a retail account never calls the merchant routes', () async {
    await app.signIn(AccountFamily.store);
    final before = app.api.requests.length;
    app
      ..watch(merchantOrdersProvider)
      ..watch(orderDashboardProvider)
      ..watch(merchantOrderProvider(7))
      ..watch(orderActionProvider(7))
      ..watch(orderExportProvider)
      ..watch(orderFormProvider(42));
    await app.container.read(orderActionProvider(7).notifier).cancel();
    await app.container.read(orderExportProvider.notifier).export();
    await pumpEventQueue();
    expect(app.api.requests, hasLength(before));
    expect(app.container.read(merchantOrdersProvider).error, isA<ApiFailure>());
    expect(app.container.read(orderDashboardProvider).error, isA<ApiFailure>());
    expect(app.container.read(orderFormProvider(42)), isA<OrderFormUnavailable>());
  });

  test('a merchant never calls the retail list', () async {
    await app.signIn(AccountFamily.client);
    final before = app.api.requests.length;
    app.watch(retailOrdersProvider);
    await pumpEventQueue();
    expect(app.api.requests, hasLength(before));
    expect(app.container.read(retailOrdersProvider).error, isA<ApiFailure>());
  });

  group('the CSV file', () {
    Future<ActionState<Object>> export() async {
      app.watch(orderExportProvider);
      await app.container.read(orderExportProvider.notifier).export();
      return app.container.read(orderExportProvider);
    }

    test('is asked for with the filters of the list', () async {
      app.api.on(
        'GET',
        '/client/orders/export',
        (_) => FakeReply(200, Uint8List.fromList([1, 2]), {'content-type': 'text/csv'}),
      );
      await app.signIn(AccountFamily.client);
      app.watch(merchantOrderFilterProvider);
      app.container
          .read(merchantOrderFilterProvider.notifier)
          .apply(const MerchantOrderFilter(search: 'iphone', to: '2026-11-09', sort: OrderSort.totalUp));
      final state = await export();
      expect(state, isA<ActionDone<Object>>());
      expect(app.api.sent('GET', '/client/orders/export').single.query, {
        '_sort': ['totalPrice'],
        '_order': ['asc'],
        'q': ['iphone'],
        'createdAt_lte': ['2026-11-09T23:59:59.999Z'],
      });
    });

    test('with too many orders asks for narrower filters', () async {
      app.api.problem('GET', '/client/orders/export', 422, ApiCodes.validationFailed);
      await app.signIn(AccountFamily.client);
      final failure = (await export()).failure!;
      expect(failureText(failure), contains('Narrow the filters'));
      expect(failureReference(failure), 'Reference: req-1');
    });

    test('keeps another refusal as it is', () async {
      app.api.problem(
        'GET',
        '/client/orders/export',
        422,
        ApiCodes.validationFailed,
        errors: [(field: 'q', code: 'too_long')],
      );
      await app.signIn(AccountFamily.client);
      expect((await export()).failure?.code, ApiCodes.validationFailed);
    });
  });

  test('the dashboard is one read, repeated after live events of orders and money, and gone after a sign-out', () {
    fakeAsync((time) {
      app.api.example('GET', '/client/dashboard');
      app.signIn(AccountFamily.client).ignore();
      time.elapse(Duration.zero);
      app.watch(orderDashboardProvider);
      time.elapse(Duration.zero);
      final dashboard = app.container.read(orderDashboardProvider).requireValue;
      final example = contractRoute('GET', '/client/dashboard').example! as Map<String, dynamic>;
      expect(dashboard.openOrders, example['openOrders']);
      expect(dashboard.wallet.available, Money.parse((example['wallet'] as Map)['available'] as String, 'USD'));
      expect(dashboard.counts.total, (example['counts'] as Map).values.fold<int>(0, (sum, n) => sum + (n as int)));
      expect(app.api.sent('GET', '/client/dashboard'), hasLength(1));

      // Orders, and everything that moves the money of the wallet it shows.
      for (final (index, category) in ['order', 'wallet', 'payment', 'billing'].indexed) {
        app.container.read(liveBusProvider).add(LiveNotice(category: category));
        time.elapse(const Duration(seconds: 3));
        expect(app.api.sent('GET', '/client/dashboard'), hasLength(index + 2), reason: category);
      }

      app.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
      app.container.read(sessionControllerProvider.notifier).signOut().ignore();
      time.elapse(Duration.zero);
      expect(app.container.read(orderDashboardProvider).value, isNull);
    });
  });
}
