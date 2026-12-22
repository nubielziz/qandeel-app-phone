import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/orders/application/merchant_order_controllers.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'orders_fixtures.dart';

const _route = '/client/orders/{id}';

void main() {
  /// Runs [body] with a signed-in merchant at 12:00:00 UTC, under a clock the test moves.
  void run(void Function(FakeAsync time, TestApp app) body) => fakeAsync((time) {
    final app = TestApp(clock: time.getClock(DateTime.utc(2026, 11, 7, 12)).now);
    app.signIn(AccountFamily.client).ignore();
    time.elapse(Duration.zero);
    body(time, app);
  });

  MerchantOrder shown(TestApp app) => app.container.read(merchantOrderProvider(7)).requireValue.order;
  int reads(TestApp app) => app.api.sent('GET', _route).length;
  MerchantOrderController controller(TestApp app) => app.container.read(merchantOrderProvider(7).notifier);
  OrderActionController action(TestApp app) => app.container.read(orderActionProvider(7).notifier);

  /// Opens the page of order 7 with this answer.
  void open(FakeAsync time, TestApp app, Map<String, Object?> answer) {
    app.api.reply('GET', _route, answer);
    app.watch(merchantOrderProvider(7));
    time.elapse(Duration.zero);
  }

  const half = Duration(seconds: 30);
  const second = Duration(seconds: 1);

  test('reads one order with its answers and its timeline', () {
    run((time, app) {
      open(time, app, orderAnswer());
      final detail = app.container.read(merchantOrderProvider(7)).requireValue;
      expect(detail.answers.single.value, imei);
      expect(detail.events.single.type, OrderEventType.created);
      expect(app.api.sent('GET', _route).single.path, '/client/orders/7');
    });
  });

  group('an order on screen', () {
    test('is read every 30 seconds while it is open, and no more once it is closed', () {
      run((time, app) {
        open(time, app, orderAnswer());
        time.elapse(half);
        expect(reads(app), 2);
        app.api.reply('GET', _route, orderAnswer(status: 'completed'));
        time.elapse(half);
        expect(shown(app).status, OrderStatus.completed);
        time.elapse(second);
        // The notice for the lists reaches this order too.
        expect(reads(app), 4);
        time.elapse(half * 4);
        expect(reads(app), 4);
      });
    });

    test('is read once, two seconds after its window to cancel ends', () {
      run((time, app) {
        open(time, app, orderAnswer(changes: {'canCancel': true, 'cancelUntil': '2026-11-07T12:00:10.000Z'}));
        time.elapse(const Duration(seconds: 11));
        expect(reads(app), 1);
        time.elapse(second);
        expect(reads(app), 2);
        time.elapse(const Duration(seconds: 17));
        expect(reads(app), 2);
      });
    });

    test('is read at once when that window has passed, and not for an order that cannot be cancelled', () {
      run((time, app) {
        open(time, app, orderAnswer(changes: {'canCancel': true, 'cancelUntil': '2026-11-07T11:00:00.000Z'}));
        time.elapse(Duration.zero);
        expect(reads(app), 2);
      });
      run((time, app) {
        open(time, app, orderAnswer(changes: {'canCancel': false, 'cancelUntil': '2026-11-07T11:00:00.000Z'}));
        time.elapse(second);
        expect(reads(app), 1);
      });
    });

    test('is not read while it is held, and each hold is released once', () {
      run((time, app) {
        open(time, app, orderAnswer(changes: {'canCancel': true, 'cancelUntil': '2026-11-07T12:00:05.000Z'}));
        final dialog = controller(app).hold();
        final other = controller(app).hold();
        time.elapse(half);
        dialog();
        dialog();
        time.elapse(half);
        expect(reads(app), 1);
        other();
        time.elapse(half);
        expect(reads(app), 2);
      });
    });

    test('is not read while an action on it runs', () {
      run((time, app) {
        final answer = Completer<FakeReply>();
        open(time, app, orderAnswer());
        app.api.on('POST', '$_route/cancel', (_) => answer.future);
        action(app).cancel().ignore();
        time.elapse(half * 2);
        expect(reads(app), 1);
        answer.complete(FakeReply(204, null));
        time.elapse(second);
        expect(reads(app), 2);
      });
    });

    test('waits while the app is away and is read once when it returns', () {
      run((time, app) {
        open(time, app, orderAnswer(changes: {'canCancel': true, 'cancelUntil': '2026-11-07T12:00:05.000Z'}));
        app.container.read(appActiveProvider.notifier).report(active: false);
        time.elapse(half * 3);
        expect(reads(app), 1);
        app.container.read(appActiveProvider.notifier).report(active: true);
        time.elapse(second);
        expect(reads(app), 2);
      });
    });

    test('keeps what it shows when a timed read fails', () {
      run((time, app) {
        open(time, app, orderAnswer());
        app.api.problem('GET', _route, 500, 'INTERNAL_ERROR');
        time.elapse(half);
        expect(reads(app), 2);
        expect(shown(app).status, OrderStatus.processing);
      });
    });

    test('follows a live order event, also while it is held', () {
      run((time, app) {
        open(time, app, orderAnswer());
        controller(app).hold();
        app.api.reply('GET', _route, orderAnswer(status: 'completed'));
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
        time.elapse(second);
        expect(shown(app).status, OrderStatus.completed);
      });
    });
  });

  group('a status that the lists do not show yet', () {
    FakeReply listed(String status) => FakeReply(200, [orderRow(status: status)], {'x-total-count': '1'});

    /// The list and the wallet on screen, read, before the order is opened.
    void behind(FakeAsync time, TestApp app) {
      app.api
        ..on('GET', '/client/orders', (_) => listed('processing'))
        ..reply('GET', '/client/wallet', merchantWallet('10.0000'));
      app
        ..watch(merchantOrdersProvider)
        ..watch(walletProvider);
      time.elapse(Duration.zero);
    }

    List<int> readsBehind(TestApp app) => [
      app.api.sent('GET', '/client/orders').length,
      app.api.sent('GET', '/client/wallet').length,
    ];

    test('is told when the first read finds it, once', () {
      run((time, app) {
        behind(time, app);
        open(time, app, orderAnswer(status: 'rejected'));
        time.elapse(half);
        expect(readsBehind(app), [2, 2]);
      });
    });

    test('is told when the dashboard shows the order', () {
      run((time, app) {
        app.api.reply('GET', '/client/dashboard', {
          ...contractRoute('GET', '/client/dashboard').example! as Map<String, dynamic>,
          'latestOrders': [orderRow()],
        });
        app.watch(orderDashboardProvider);
        time.elapse(Duration.zero);
        open(time, app, orderAnswer(status: 'completed'));
        time.elapse(half);
        expect(app.api.sent('GET', '/client/dashboard'), hasLength(2));
      });
    });

    test('is told when a pull to refresh finds it, once', () {
      run((time, app) {
        behind(time, app);
        open(time, app, orderAnswer());
        time.elapse(second);
        expect(readsBehind(app), [1, 1]);
        app.api.reply('GET', _route, orderAnswer(status: 'rejected'));
        controller(app).refresh().ignore();
        time.elapse(half);
        expect(readsBehind(app), [2, 2]);
      });
    });

    test('makes no loop while the list cannot be read', () {
      run((time, app) {
        behind(time, app);
        app.api.problem('GET', '/client/orders', 500, 'INTERNAL_ERROR');
        open(time, app, orderAnswer(status: 'rejected'));
        time.elapse(half * 2);
        expect([reads(app), ...readsBehind(app)], [2, 2, 2]);
      });
    });
  });

  group('cancel and verify', () {
    /// The page of the order with the lists, the dashboard and the wallet behind it.
    void openAll(FakeAsync time, TestApp app) {
      app.api
        ..example('GET', '/client/orders')
        ..example('GET', '/client/dashboard')
        ..reply('GET', '/client/wallet', merchantWallet('10.0000'));
      app
        ..watch(merchantOrdersProvider)
        ..watch(orderDashboardProvider)
        ..watch(walletProvider);
      open(time, app, orderAnswer());
    }

    List<int> readsOfAll(TestApp app) => [
      reads(app),
      for (final route in ['/client/orders', '/client/dashboard', '/client/wallet']) app.api.sent('GET', route).length,
    ];

    test('what a timed read finds is told to the lists, the dashboard and the wallet, once', () {
      run((time, app) {
        openAll(time, app);
        time.elapse(half + second);
        expect(readsOfAll(app), [2, 1, 1, 1]);
        app.api.reply('GET', _route, orderAnswer(status: 'completed'));
        time.elapse(half);
        expect(readsOfAll(app), [4, 2, 2, 2]);
        time.elapse(half * 2);
        expect(readsOfAll(app), [4, 2, 2, 2]);
      });
    });

    test('an order that comes back to the front with another status is told too', () {
      run((time, app) {
        openAll(time, app);
        app.container.read(appActiveProvider.notifier).report(active: false);
        app.api.reply('GET', _route, orderAnswer(status: 'rejected'));
        time.elapse(half * 3);
        expect(readsOfAll(app), [1, 1, 1, 1]);
        app.container.read(appActiveProvider.notifier).report(active: true);
        time.elapse(second);
        expect(shown(app).status, OrderStatus.rejected);
        expect(readsOfAll(app), [2, 2, 2, 2]);
      });
    });

    test('a read that fails after an event does not lose what the lists show', () {
      run((time, app) {
        openAll(time, app);
        app.api
          ..problem('GET', _route, 500, 'INTERNAL_ERROR')
          ..reply('GET', _route, orderAnswer(status: 'rejected'));
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
        time.elapse(second);
        expect(readsOfAll(app), [2, 2, 2, 2]);
        time.elapse(half);
        expect(shown(app).status, OrderStatus.rejected);
        expect(readsOfAll(app), [4, 3, 3, 3]);
      });
    });

    test('what another read finds while the read of an event fails is told then', () {
      run((time, app) {
        openAll(time, app);
        time.elapse(half - const Duration(seconds: 10));
        final answer = Completer<FakeReply>();
        app.api
          ..on('GET', _route, (_) => answer.future)
          ..reply('GET', _route, orderAnswer(status: 'rejected'));
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
        time.elapse(const Duration(seconds: 11));
        expect(shown(app).status, OrderStatus.rejected);
        expect(readsOfAll(app), [3, 2, 2, 2]);
        answer.complete(problemReply(500, 'INTERNAL_ERROR'));
        time.elapse(second);
        expect(readsOfAll(app), [4, 3, 3, 3]);
      });
    });

    test('a cancelled order is read once more, not told twice', () {
      run((time, app) {
        openAll(time, app);
        app.api
          ..reply('POST', '$_route/cancel', null)
          ..reply('GET', _route, orderAnswer(status: 'rejected'));
        action(app).cancel().ignore();
        time.elapse(half);
        expect(shown(app).status, OrderStatus.rejected);
        expect(readsOfAll(app), [2, 2, 2, 2]);
      });
    });

    for (final name in ['cancel', 'verify']) {
      test('$name posts an empty body and reads the order, the lists, the dashboard and the wallet again', () {
        run((time, app) {
          openAll(time, app);
          app.api.reply('POST', '$_route/$name', null);
          (name == 'cancel' ? action(app).cancel() : action(app).verify()).ignore();
          time.elapse(second);
          final sent = app.api.sent('POST', '$_route/$name').single;
          expect(sent.path, '/client/orders/7/$name');
          expect(sent.body, isEmpty);
          expect(app.container.read(orderActionProvider(7)), isA<ActionDone<void>>());
          expect(readsOfAll(app), [2, 2, 2, 2]);
        });
      });
    }

    for (final code in [
      ApiCodes.orderNotOpen,
      ApiCodes.alreadySent,
      ApiCodes.invalidTransition,
      ApiCodes.orderNotCompleted,
    ]) {
      test('$code says the order moved on: the failure is kept and the order is read again', () {
        run((time, app) {
          openAll(time, app);
          app.api.problem('POST', '$_route/cancel', 409, code);
          action(app).cancel().ignore();
          time.elapse(second);
          expect(app.container.read(orderActionProvider(7)).failure?.code, code);
          expect(reads(app), 2);
          expect(app.api.sent('POST', '$_route/cancel'), hasLength(1));
        });
      });
    }

    test('another failure reads nothing again and sends nothing twice', () {
      run((time, app) {
        openAll(time, app);
        app.api.problem('POST', '$_route/verify', 429, ApiCodes.rateLimited);
        action(app).verify().ignore();
        time.elapse(second);
        expect(app.container.read(orderActionProvider(7)), isA<ActionFailed<void>>());
        expect(readsOfAll(app), [1, 1, 1, 1]);
        expect(app.api.sent('POST', '$_route/verify'), hasLength(1));
      });
    });

    test('whose answer is lost reads the order, the lists, the dashboard and the wallet again', () {
      run((time, app) {
        openAll(time, app);
        app.api.on('POST', '$_route/verify', (_) => FakeReply.unreachable());
        action(app).verify().ignore();
        time.elapse(second);
        expect(app.container.read(orderActionProvider(7)), isA<ActionFailed<void>>());
        expect(readsOfAll(app), [2, 2, 2, 2]);
      });
    });

    test('whose answer is lost after the order was closed still reads the list again', () {
      run((time, app) {
        final answer = Completer<FakeReply>();
        app.api
          ..example('GET', '/client/orders')
          ..reply('GET', _route, orderAnswer())
          ..on('POST', '$_route/cancel', (_) => answer.future);
        app.watch(merchantOrdersProvider);
        final page = app.container.listen(merchantOrderProvider(7), (_, _) {});
        time.elapse(Duration.zero);
        action(app).cancel().ignore();
        time.elapse(Duration.zero);
        page.close();
        time.elapse(Duration.zero);
        answer.complete(FakeReply.unreachable());
        time.elapse(half * 2);
        expect(app.api.sent('GET', '/client/orders'), hasLength(2));
      });
    });

    test('run one at a time for an order', () {
      run((time, app) {
        open(time, app, orderAnswer());
        app.api.on('POST', '$_route/cancel', (_) => Completer<FakeReply>().future);
        action(app).cancel().ignore();
        action(app).cancel().ignore();
        action(app).verify().ignore();
        time.elapse(Duration.zero);
        expect(app.api.requests.where((request) => request.method == 'POST'), hasLength(1));
      });
    });

    test('an answer that lands after the order was closed still reads the list again', () {
      run((time, app) {
        final answer = Completer<FakeReply>();
        app.api
          ..example('GET', '/client/orders')
          ..reply('GET', _route, orderAnswer())
          ..on('POST', '$_route/cancel', (_) => answer.future);
        app.watch(merchantOrdersProvider);
        final page = app.container.listen(merchantOrderProvider(7), (_, _) {});
        time.elapse(Duration.zero);
        action(app).cancel().ignore();
        time.elapse(Duration.zero);
        page.close();
        time.elapse(Duration.zero);
        answer.complete(FakeReply(204, null));
        time.elapse(half * 2);
        expect(app.api.sent('GET', '/client/orders'), hasLength(2));
        expect(reads(app), 1);
      });
    });

    test('leave nothing behind after a sign-out', () {
      run((time, app) {
        final answer = Completer<FakeReply>();
        open(time, app, orderAnswer());
        app.api
          ..on('POST', '$_route/cancel', (_) => answer.future)
          ..on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
        app.watch(orderActionProvider(7));
        action(app).cancel().ignore();
        time.elapse(Duration.zero);
        app.container.read(sessionControllerProvider.notifier).signOut().ignore();
        time.elapse(Duration.zero);
        answer.complete(problemReply(409, ApiCodes.alreadySent));
        time.elapse(half * 2);
        expect(app.container.read(orderActionProvider(7)), isA<ActionIdle<void>>());
        expect(app.container.read(merchantOrderProvider(7)).value, isNull);
        expect(reads(app), 1);
      });
    });
  });
}
