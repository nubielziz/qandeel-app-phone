import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/checkout/application/countdown_controller.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_controller.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_state.dart';
import 'package:imei_hub/features/checkout/application/payment_wait_controller.dart';
import 'package:imei_hub/features/checkout/domain/checkout.dart';
import 'package:imei_hub/features/checkout/domain/unfinished_checkout.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/orders/application/tracked_order_controllers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'checkout_fixtures.dart';

const _short = Duration(milliseconds: 10);

Map<String, Object?> get _paid => checkoutJson({'status': 'paid', 'trackingToken': orderToken});

/// A checkout that waits for its payment, in fake time.
void _waiting(void Function(FakeAsync time, TestApp app) body, {Map<String, Object?>? answer}) {
  fakeAsync((time) {
    final app = checkoutApp(clock: time.getClock(beforeExpiry).now);
    app.api.reply('GET', session, answer ?? checkoutJson());
    app.watch(paymentWaitProvider(token));
    time.elapse(_short);
    body(time, app);
  });
}

extension on TestApp {
  PaymentWaitState get waiting => container.read(paymentWaitProvider(token));
  List<SentRequest> get asked => api.sent('GET', session);
  void appIs({required bool active}) => container.read(appActiveProvider.notifier).report(active: active);
}

void main() {
  test('asks at once and then every 3 seconds, until the payment has its order', () {
    _waiting((time, app) {
      app.container
          .read(unfinishedCheckoutStoreProvider)
          .keep(const UnfinishedCheckout(token: token, slug: slug, quantity: 1, ownerId: null))
          .ignore();
      expect(app.asked, hasLength(1));
      time.elapse(const Duration(seconds: 3));
      expect(app.asked, hasLength(2));
      app.api.reply('GET', session, checkoutJson({'status': 'paid'}));
      time.elapse(const Duration(seconds: 3));
      expect(app.waiting, isA<WaitingForPayment>());
      // The record stays until the order is there.
      UnfinishedCheckout? record;
      app.container.read(unfinishedCheckoutStoreProvider).read().then((value) => record = value);
      time.elapse(_short);
      expect(record, isNotNull);
      app.api.reply('GET', session, _paid);
      time.elapse(const Duration(seconds: 3));
      expect((app.waiting as PaymentReceived).checkout.trackingToken, orderToken);
      time.elapse(const Duration(seconds: 30));
      expect(app.asked, hasLength(4));
    });
  });

  test('a guest keeps the order, the record goes and the open checkout is read again', () {
    _waiting((time, app) {
      app.container
          .read(unfinishedCheckoutStoreProvider)
          .keep(const UnfinishedCheckout(token: token, slug: slug, quantity: 1, ownerId: null))
          .ignore();
      app
        ..watch(openCheckoutProvider(token))
        ..watch(guestOrderListProvider);
      time.elapse(_short);
      expect(app.container.read(guestOrderListProvider).value, isEmpty);
      app.api.reply('GET', session, _paid);
      time.elapse(const Duration(seconds: 3));
      time.elapse(_short);
      expect(app.container.read(guestOrderListProvider).value!.single.token, orderToken);
      List<String>? orders;
      app.container.read(guestOrdersProvider).all().then((all) => orders = [for (final order in all) order.token]);
      UnfinishedCheckout? record;
      app.container.read(unfinishedCheckoutStoreProvider).read().then((value) => record = value);
      time.elapse(_short);
      expect(orders, [orderToken]);
      expect(record, isNull);
      expect(app.container.read(openCheckoutProvider(token)), isA<CheckoutPaid>());
    });
  });

  test('a checkout that already says paid is not loaded again when the wait receives the payment', () {
    _waiting((time, app) {
      app.watch(openCheckoutProvider(token));
      time.elapse(_short);
      app.api.reply('GET', session, _paid);
      app.container.read(liveBusProvider).add(const LiveNotice(category: 'payment'));
      time.elapse(const Duration(milliseconds: 500));
      expect(app.container.read(openCheckoutProvider(token)), isA<CheckoutPaid>());
      expect(app.waiting, isA<WaitingForPayment>());
      final states = <OpenCheckoutState>[];
      app.container.listen(openCheckoutProvider(token), (_, next) => states.add(next));
      time.elapse(const Duration(seconds: 10));
      expect(app.waiting, isA<PaymentReceived>());
      expect(states, everyElement(isA<CheckoutPaid>()));
    });
  });

  test('waits longer after a 429 and after a failure, and goes on', () {
    _waiting((time, app) {
      app.api.problem('GET', session, 429, 'RATE_LIMITED', headers: {'retry-after': '20'});
      time.elapse(const Duration(seconds: 3));
      expect((app.waiting as WaitingForPayment).note, startsWith('Many checks in a short time.'));
      final limited = app.asked.length;
      time.elapse(const Duration(seconds: 19));
      expect(app.asked, hasLength(limited));
      app.api.problem('GET', session, 500, 'INTERNAL_ERROR');
      time.elapse(const Duration(seconds: 1));
      expect(app.asked, hasLength(limited + 1));
      time.elapse(const Duration(seconds: 4));
      expect(app.asked, hasLength(limited + 1));
      app.api.reply('GET', session, checkoutJson());
      time.elapse(const Duration(seconds: 1));
      expect(app.asked, hasLength(limited + 2));
      expect((app.waiting as WaitingForPayment).note, isNull);
    });
  });

  test('a checkout that does not exist ends the wait', () {
    fakeAsync((time) {
      final app = checkoutApp(clock: time.getClock(beforeExpiry).now);
      app.api.problem('GET', session, 404, 'NOT_FOUND');
      app.watch(paymentWaitProvider(token));
      time.elapse(const Duration(seconds: 30));
      expect(app.waiting, isA<WaitNotFound>());
      expect(app.asked, hasLength(1));
    });
  });

  test('says after 2 minutes that nothing came, and asks every 15 seconds from then on', () {
    _waiting((time, app) {
      time.elapse(const Duration(minutes: 2));
      expect((app.waiting as WaitTimedOut).reference, token.substring(0, 8));
      expect(app.asked, hasLength(41));
      time.elapse(const Duration(seconds: 14));
      expect(app.asked, hasLength(41));
      time.elapse(const Duration(seconds: 46));
      expect(app.asked, hasLength(45));
      expect(app.waiting, isA<WaitTimedOut>());
    });
  });

  test('"check again" starts the 2 minutes again', () {
    _waiting((time, app) {
      time.elapse(const Duration(minutes: 2));
      final asked = app.asked.length;
      app.container.read(paymentWaitProvider(token).notifier).checkAgain();
      expect(app.waiting, isA<WaitingForPayment>());
      time.elapse(const Duration(seconds: 3));
      expect(app.asked, hasLength(asked + 2));
      time.elapse(const Duration(seconds: 114));
      expect(app.waiting, isA<WaitingForPayment>());
      time.elapse(const Duration(seconds: 4));
      expect(app.waiting, isA<WaitTimedOut>());
    });
  });

  test('a payment that comes after the 2 minutes is shown, also to who never left the app', () {
    _waiting((time, app) {
      time.elapse(const Duration(minutes: 4));
      expect(app.waiting, isA<WaitTimedOut>());
      app.api.reply('GET', session, _paid);
      time.elapse(const Duration(seconds: 15));
      expect(app.waiting, isA<PaymentReceived>());
      final asked = app.asked.length;
      time.elapse(const Duration(minutes: 5));
      expect(app.asked, hasLength(asked));
    });
  });

  test('after the 2 minutes a failed read changes nothing, and a 429 is given its time', () {
    _waiting((time, app) {
      time.elapse(const Duration(minutes: 2));
      final asked = app.asked.length;
      app.api.problem('GET', session, 429, 'RATE_LIMITED', headers: {'retry-after': '40'});
      time.elapse(const Duration(seconds: 15));
      expect(app.waiting, isA<WaitTimedOut>());
      expect(app.asked, hasLength(asked + 1));
      app.api.problem('GET', session, 500, 'INTERNAL_ERROR');
      time.elapse(const Duration(seconds: 39));
      expect(app.asked, hasLength(asked + 1));
      time.elapse(const Duration(seconds: 1));
      expect(app.asked, hasLength(asked + 2));
      expect(app.waiting, isA<WaitTimedOut>());
      time.elapse(const Duration(seconds: 15));
      expect(app.asked, hasLength(asked + 3));
    });
  });

  test('a wait that ran out starts again when the app comes back', () {
    _waiting((time, app) {
      time.elapse(const Duration(minutes: 2));
      final asked = app.asked.length;
      app.appIs(active: false);
      time.elapse(const Duration(minutes: 4));
      app.api.reply('GET', session, _paid);
      app.appIs(active: true);
      expect(app.waiting, isA<WaitingForPayment>());
      time.elapse(_short);
      expect(app.asked, hasLength(asked + 1));
      expect(app.waiting, isA<PaymentReceived>());
      app
        ..appIs(active: false)
        ..appIs(active: true);
      app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
      time.elapse(const Duration(seconds: 30));
      expect(app.asked, hasLength(asked + 1));
      expect(app.waiting, isA<PaymentReceived>());
    });
  });

  test('after the 2 minutes a live event asks at once, for a signed-in customer', () {
    fakeAsync((time) {
      final app = checkoutApp(clock: time.getClock(beforeExpiry).now);
      app.api.reply('GET', session, checkoutJson());
      signInRetail(app).ignore();
      time.elapse(_short);
      app.watch(paymentWaitProvider(token));
      time.elapse(const Duration(minutes: 3));
      expect(app.waiting, isA<WaitTimedOut>());
      final asked = app.asked.length;
      app.container.read(liveBusProvider).add(const LiveNotice(category: 'ticket'));
      time.elapse(const Duration(seconds: 1));
      expect(app.asked, hasLength(asked));
      app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
      time.elapse(const Duration(seconds: 3));
      expect(app.asked, hasLength(asked + 1));
      expect(app.waiting, isA<WaitTimedOut>());
      app.api.reply('GET', session, _paid);
      app.container.read(liveBusProvider).add(const LiveNotice(category: 'payment'));
      time.elapse(const Duration(seconds: 1));
      expect(app.asked, hasLength(asked + 2));
      expect(app.waiting, isA<PaymentReceived>());
      time.elapse(const Duration(seconds: 30));
      expect(app.asked, hasLength(asked + 2));
    });
  });

  test('a live event changes nothing while the wait asks by itself, nor while the app is away', () {
    fakeAsync((time) {
      final app = checkoutApp(clock: time.getClock(beforeExpiry).now);
      app.api.reply('GET', session, checkoutJson());
      signInRetail(app).ignore();
      time.elapse(_short);
      app.watch(paymentWaitProvider(token));
      time.elapse(_short);
      app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
      time.elapse(const Duration(seconds: 2));
      expect(app.asked, hasLength(1));

      time.elapse(const Duration(minutes: 3));
      expect(app.waiting, isA<WaitTimedOut>());
      app.appIs(active: false);
      final asked = app.asked.length;
      app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
      time.elapse(const Duration(minutes: 1));
      expect(app.asked, hasLength(asked));
    });
  });

  test('the app coming back after the session ended, before a frame, asks nothing with what is over', () {
    fakeAsync((time) {
      final app = checkoutApp(clock: time.getClock(beforeExpiry).now);
      app.api.reply('GET', session, checkoutJson());
      signInRetail(app).ignore();
      time.elapse(_short);
      app.watch(paymentWaitProvider(token));
      time.elapse(const Duration(minutes: 3));
      expect(app.waiting, isA<WaitTimedOut>());
      final asked = app.asked.length;
      app.appIs(active: false);
      // Both in one turn: the wait has not followed the session yet.
      app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
      app.appIs(active: true);
      time.elapse(_short);
      expect(app.waiting, isA<WaitingForPayment>());
      expect(app.asked, hasLength(asked + 1));
    });
  });

  test('a payment page that is opened again starts a wait that ran out again', () {
    fakeAsync((time) {
      final app = checkoutApp(clock: time.getClock(beforeExpiry).now);
      app.api
        ..reply('GET', session, checkoutJson())
        ..reply('POST', consents, {
          'records': <Object>[],
          'consent': {
            'required': ['terms', 'privacy', 'withdrawal_waiver'],
            'granted': ['terms', 'privacy', 'withdrawal_waiver'],
            'complete': true,
          },
        }, status: 201)
        ..reply('POST', payRoute, {
          'payment': {
            'id': 1,
            'reference': 'PAY-1',
            'status': 'pending',
            'method': 'card',
            'currency': 'GBP',
            'amount': '3.8400',
          },
          'gateway': {'code': 'card', 'name': 'Card gateway', 'supports3ds': true},
          'paymentUrl': 'https://pay.example/c/1',
        }, status: 201);
      app.watch(openCheckoutProvider(token));
      time.elapse(_short);
      final checkout = app.container.read(openCheckoutProvider(token).notifier);
      for (final purpose in [ConsentPurpose.terms, ConsentPurpose.privacy, ConsentPurpose.withdrawalWaiver]) {
        checkout.accept(purpose, true);
      }
      checkout.pay().ignore();
      time.elapse(_short);
      app.watch(paymentWaitProvider(token));
      time.elapse(const Duration(minutes: 3));
      expect(app.waiting, isA<WaitTimedOut>());
      final asked = app.asked.length;
      checkout.openPaymentPage().ignore();
      time.elapse(_short);
      expect(app.launcher.tabs, hasLength(2));
      expect(app.waiting, isA<WaitingForPayment>());
      expect(app.asked, hasLength(asked + 1));
    });
  });

  test('does not ask while the app is away and asks at once when it is back, with 2 minutes again', () {
    _waiting((time, app) {
      app.appIs(active: false);
      time.elapse(const Duration(minutes: 5));
      expect(app.asked, hasLength(1));
      expect(app.waiting, isA<WaitingForPayment>());
      app.appIs(active: true);
      time.elapse(_short);
      expect(app.asked, hasLength(2));
      time.elapse(const Duration(minutes: 1));
      expect(app.waiting, isA<WaitingForPayment>());
    });
  });

  test('reads once at a time, also when the app comes back during a slow read', () {
    fakeAsync((time) {
      final app = checkoutApp(clock: time.getClock(beforeExpiry).now);
      final slow = Completer<FakeReply>();
      app.api
        ..on('GET', session, (_) => slow.future)
        ..reply('GET', session, checkoutJson());
      app.watch(paymentWaitProvider(token));
      time.elapse(const Duration(seconds: 10));
      app.appIs(active: false);
      app.appIs(active: true);
      time.elapse(const Duration(seconds: 10));
      expect(app.asked, hasLength(1));
      slow.complete(FakeReply(200, checkoutJson()));
      time.elapse(const Duration(seconds: 4));
      expect(app.asked, hasLength(2));
    });
  });

  test('another account starts the wait over, without what the last one saw', () {
    fakeAsync((time) {
      final app = checkoutApp(clock: time.getClock(beforeExpiry).now);
      app.api.reply('GET', session, _paid);
      signInRetail(app).ignore();
      time.elapse(_short);
      app.watch(paymentWaitProvider(token));
      time.elapse(_short);
      expect(app.waiting, isA<PaymentReceived>());
      app.api
        ..reply('POST', '/client/auth/logout', null, status: 204)
        ..on('GET', session, (_) => Completer<FakeReply>().future);
      app.container.read(sessionControllerProvider.notifier).signOut().ignore();
      time.elapse(_short);
      expect(app.waiting, isA<WaitingForPayment>());
    });
  });

  test('the countdown ticks down to zero with the clock', () {
    fakeAsync((time) {
      final app = TestApp(clock: time.getClock(beforeExpiry).now);
      final end = beforeExpiry.add(const Duration(seconds: 2));
      app.watch(countdownProvider(end));
      expect(app.container.read(countdownProvider(end)), 2);
      time.elapse(const Duration(seconds: 1));
      expect(app.container.read(countdownProvider(end)), 1);
      time.elapse(const Duration(seconds: 5));
      expect(app.container.read(countdownProvider(end)), 0);
      expect(time.periodicTimerCount, 0);
    });
  });
}
