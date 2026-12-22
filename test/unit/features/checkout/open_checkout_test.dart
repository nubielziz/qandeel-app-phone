import 'dart:async';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/checkout/application/checkout_problem.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_controller.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_state.dart';
import 'package:imei_hub/features/checkout/application/payment_wait_controller.dart';
import 'package:imei_hub/features/checkout/domain/balance_option.dart';
import 'package:imei_hub/features/checkout/domain/checkout.dart';
import 'package:imei_hub/features/checkout/domain/unfinished_checkout.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/orders/application/tracked_order_controllers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import '../catalog/catalog_fixtures.dart';
import 'checkout_fixtures.dart';

const _answeredPay = {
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
};

const _answeredBalance = {
  'payment': {
    'id': 2,
    'reference': 'PAY-2',
    'status': 'captured',
    'method': 'balance',
    'currency': 'GBP',
    'amount': '3.8400',
    'amountUsd': '4.7900',
  },
  'order': {'id': 7, 'trackingToken': orderToken},
  'wallet': {'balance': '45.2100', 'available': '45.2100'},
};

Map<String, Object?> _consent(List<String> granted) => {
  'records': <Object>[],
  'consent': {
    'required': ['terms', 'privacy', 'withdrawal_waiver'],
    'granted': granted,
    'complete': true,
  },
};

const _granted = ['terms', 'privacy', 'withdrawal_waiver', 'marketing'];
const _terms = [ConsentPurpose.terms, ConsentPurpose.privacy, ConsentPurpose.withdrawalWaiver];
const _record = UnfinishedCheckout(token: token, slug: slug, quantity: 1, ownerId: null);

extension on TestApp {
  OpenCheckoutState get state => container.read(openCheckoutProvider(token));
  CheckoutOpen get view => state as CheckoutOpen;
  OpenCheckoutController get controller => container.read(openCheckoutProvider(token).notifier);

  Future<OpenCheckoutState> open() async {
    watch(openCheckoutProvider(token));
    await settle();
    return state;
  }

  void accept() {
    for (final purpose in _terms) {
      controller.accept(purpose, true);
    }
  }

  Future<void> pay() async {
    await controller.pay();
    await settle();
  }

  List<SentRequest> get reads => api.sent('GET', session);
  List<SentRequest> get granted => api.sent('POST', consents);
  List<SentRequest> get gatewayPayments => api.sent('POST', payRoute);
  List<SentRequest> get balancePayments => api.sent('POST', balanceRoute);
  List<SentRequest> get walletReads => api.sent('GET', '/store/v1/me/wallet');
}

/// A shop with one open checkout and an answer for the consents.
TestApp _shop({Map<String, Object?> checkout = const {}, DateTime Function()? clock}) {
  final app = checkoutApp(clock: clock);
  app.api
    ..reply('GET', session, checkoutJson(checkout))
    ..reply('POST', consents, _consent(_granted), status: 201);
  return app;
}

/// Signed in, on a checkout that the balance can pay.
Future<TestApp> _balanceShop({Map<String, Object?>? wallet, ReplyWith? consentAnswer}) async {
  final app = TestApp(clock: () => beforeExpiry);
  app.api
    ..reply('GET', '/store/v1/me/wallet', wallet ?? walletJson())
    ..reply('GET', session, checkoutJson({'balancePayable': true}))
    ..on('POST', consents, consentAnswer ?? (_) => FakeReply(201, _consent(_granted)));
  await signInRetail(app);
  await app.open();
  app.accept();
  return app;
}

/// Keeps [record] and answers a read of it only after [answered].
final class _SlowStore implements UnfinishedCheckoutStore {
  _SlowStore(this.record, this.answered);

  final UnfinishedCheckout record;
  final Future<void> answered;

  @override
  Future<UnfinishedCheckout?> read() => answered.then((_) => record);

  @override
  Future<void> keep(UnfinishedCheckout checkout) async {}

  @override
  Future<void> markPaymentStarted(String token) async {}

  @override
  Future<UnfinishedCheckout?> forget(String token) async => null;
}

void main() {
  group('reading', () {
    test('a checkout that does not exist, or a token that is not one, is not found', () async {
      for (final (status, code) in [(404, 'NOT_FOUND'), (422, 'VALIDATION_FAILED')]) {
        final app = checkoutApp()..api.problem('GET', session, status, code);
        await app.container.read(unfinishedCheckoutStoreProvider).keep(_record);
        expect(await app.open(), isA<CheckoutNotFound>(), reason: code);
        expect(await app.container.read(unfinishedCheckoutStoreProvider).read(), isNull);
      }
    });

    test('a failed read can be tried again', () async {
      final app = checkoutApp()
        ..api.problem('GET', session, 500, 'INTERNAL_ERROR')
        ..api.reply('GET', session, checkoutJson());
      expect(await app.open(), isA<CheckoutLoadFailed>());
      app.controller.retry();
      await settle();
      expect(app.state, isA<CheckoutOpen>());
    });

    test('a live event during the first read asks for nothing more', () {
      fakeAsync((time) {
        final app = checkoutApp(clock: time.getClock(beforeExpiry).now);
        final first = Completer<FakeReply>();
        app.api.on('GET', session, (_) => first.future);
        app.open().ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
        time.elapse(const Duration(seconds: 5));
        expect(app.reads, hasLength(1));
        first.complete(FakeReply(200, checkoutJson()));
        time.elapse(const Duration(seconds: 1));
        expect(app.state, isA<CheckoutOpen>());
      });
    });

    test('a merchant account is shown no way to pay', () async {
      final app = _shop();
      await app.signIn(
        AccountFamily.client,
        account: {
          'rank': {'id': 2, 'name': 'Reseller', 'kind': 'merchant', 'discountPercent': '0.0000'},
        },
      );
      expect(await app.open(), isA<CheckoutForMerchant>());
    });

    test('a paid checkout keeps a guest the order and forgets the record', () async {
      final app = _shop(checkout: {'status': 'paid', 'trackingToken': orderToken});
      await app.container.read(unfinishedCheckoutStoreProvider).keep(_record);
      expect(await app.open(), isA<CheckoutPaid>());
      expect((await app.container.read(guestOrdersProvider).all()).single.token, orderToken);
      expect(await app.container.read(unfinishedCheckoutStoreProvider).read(), isNull);
    });

    test('an account keeps no order token on the device', () async {
      final app = _shop(checkout: {'status': 'paid', 'trackingToken': orderToken});
      await signInRetail(app);
      await app.open();
      expect(await app.container.read(guestOrdersProvider).all(), isEmpty);
    });

    test('an expired checkout offers the same purchase again', () async {
      final app = _shop(checkout: {'status': 'expired', 'quantity': 3});
      await app.container.read(unfinishedCheckoutStoreProvider).keep(_record);
      final state = await app.open() as CheckoutExpired;
      expect(state.restart, (slug: slug, quantity: 3));
      expect(await app.container.read(unfinishedCheckoutStoreProvider).read(), isNull);
    });

    test('a checkout of another device finds its service in the catalog, once', () async {
      final app = _shop(checkout: {'status': 'expired', 'quantity': 3})
        ..api.on('GET', serviceList, (_) => pageOfCards(1, 3, total: 3));
      await app.open();
      expect((app.state as CheckoutExpired).restart, (slug: 'service-1', quantity: 3));
      expect(app.api.sent('GET', serviceList), hasLength(1));
    });

    test('a service that is not on sale any more has nothing to start again from', () async {
      final app = _shop(checkout: {'status': 'expired'})
        ..api.on('GET', serviceList, (_) => pageOfCards(2, 3, total: 2));
      expect((await app.open() as CheckoutExpired).restart, isNull);
      final unread = _shop(checkout: {'status': 'expired'})..api.problem('GET', serviceList, 500, 'INTERNAL_ERROR');
      expect((await unread.open() as CheckoutExpired).restart, isNull);
    });

    test('at the end of the price lock it is read once more and the API decides', () {
      fakeAsync((time) {
        final clock = time.getClock(beforeExpiry);
        final app = _shop(clock: clock.now);
        app.open().ignore();
        time.elapse(const Duration(milliseconds: 10));
        expect(app.reads, hasLength(1));
        app.api.reply('GET', session, checkoutJson({'status': 'expired'}));
        time.elapse(const Duration(minutes: 29, seconds: 59));
        expect(app.reads, hasLength(1));
        time.elapse(const Duration(seconds: 2));
        expect(app.reads, hasLength(2));
        expect(app.state, isA<CheckoutExpired>());
        time.elapse(const Duration(minutes: 5));
        expect(app.reads, hasLength(2));
      });
    });

    test('a read that fails at the end of the price lock is made up for', () {
      fakeAsync((time) {
        final app = _shop(clock: time.getClock(beforeExpiry).now);
        app.open().ignore();
        time.elapse(const Duration(minutes: 29, seconds: 59));
        app.api
          ..problem('GET', session, 500, 'INTERNAL_ERROR')
          ..reply('GET', session, checkoutJson({'status': 'expired'}));
        time.elapse(const Duration(seconds: 2));
        expect(app.reads, hasLength(2));
        expect(app.state, isA<CheckoutOpen>());
        time.elapse(const Duration(seconds: 5));
        expect(app.reads, hasLength(3));
        expect(app.state, isA<CheckoutExpired>());
      });
    });
  });

  group('a price lock that already ran out', () {
    test('is asked about at once, and then less and less often while the API still says open', () {
      fakeAsync((time) {
        final app = _shop(clock: time.getClock(beforeExpiry.add(const Duration(hours: 1))).now);
        app.open().ignore();
        final reads = <int>[];
        for (final seconds in [1, 5, 10, 20, 40, 60, 60]) {
          time.elapse(Duration(seconds: seconds));
          reads.add(app.reads.length);
        }
        expect(reads, [2, 3, 4, 5, 6, 7, 8]);
        expect(app.state, isA<CheckoutOpen>());
        app.api.reply('GET', session, checkoutJson({'status': 'expired'}));
        time.elapse(const Duration(minutes: 5));
        expect(app.reads, hasLength(9));
        expect(app.state, isA<CheckoutExpired>());
      });
    });

    test('is not asked about while the app is away', () {
      fakeAsync((time) {
        final app = _shop(clock: time.getClock(beforeExpiry.add(const Duration(minutes: 29))).now);
        app.open().ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.container.read(appActiveProvider.notifier).report(active: false);
        time.elapse(const Duration(minutes: 10));
        expect(app.reads, hasLength(1));
      });
    });
  });

  group('consents', () {
    test('a missing one stops the payment before anything is sent', () async {
      final app = _shop();
      await app.open();
      app.controller.accept(ConsentPurpose.terms, true);
      await app.pay();
      expect(app.view.unticked, {ConsentPurpose.privacy, ConsentPurpose.withdrawalWaiver});
      expect(app.granted, isEmpty);
      expect(app.gatewayPayments, isEmpty);
    });

    test('are sent once before a payment, with marketing only when ticked', () async {
      final app = _shop();
      app.api.problem('POST', payRoute, 502, 'GATEWAY_ERROR');
      await app.open();
      app.accept();
      app.controller.setMarketing(true);
      await app.pay();
      await app.pay();
      expect(app.granted, hasLength(1));
      expect(app.granted.single.body, {
        'consents': [
          for (final purpose in ['terms', 'privacy', 'withdrawal_waiver', 'marketing'])
            {'purpose': purpose, 'granted': true},
        ],
      });
      expect(app.gatewayPayments, hasLength(2));
    });

    test('a refused consent sends no payment', () async {
      final app = checkoutApp()
        ..api.reply('GET', session, checkoutJson())
        ..api.problem('POST', consents, 409, 'INVALID_TRANSITION');
      await app.open();
      app.accept();
      app.api.reply('GET', session, checkoutJson({'status': 'expired'}));
      await app.pay();
      expect(app.gatewayPayments, isEmpty);
      expect(app.state, isA<CheckoutExpired>());
    });
  });

  test('consents the shop no longer accepts are asked for again', () async {
    final app = _shop();
    app.api.problem('POST', payRoute, 422, 'VALIDATION_FAILED', errors: [(field: 'consent', code: 'required')]);
    await app.open();
    app.accept();
    app.api.reply('GET', session, checkoutJson());
    await app.pay();
    expect(app.view.problem!.message, 'Accept the required terms before paying.');
    expect(app.view.accepted, isEmpty);
    await app.pay();
    expect(app.view.unticked, _terms.toSet());
    expect(app.gatewayPayments, hasLength(1));
  });

  test('a text the shop has not published is for support, and the ticks stay', () async {
    final app = checkoutApp()
      ..api.reply('GET', session, checkoutJson())
      ..api.problem(
        'POST',
        consents,
        422,
        'VALIDATION_FAILED',
        errors: [(field: 'consents.0.purpose', code: 'no_document')],
      );
    await app.open();
    app.accept();
    await app.pay();
    expect(app.view.problem!.message, 'This document is not published yet. Contact support.');
    expect(app.view.problem!.wayOut, CheckoutWayOut.support);
    expect(app.view.accepted, _terms.toSet());
    expect(app.gatewayPayments, isEmpty);
  });

  group('paying at a gateway', () {
    test('opens the payment page and waits there', () async {
      final app = _shop()..api.reply('POST', payRoute, _answeredPay, status: 201);
      await app.open();
      app.accept();
      expect(app.view.choice, const GatewayChoice('card'));
      await app.pay();
      final request = app.gatewayPayments.single;
      expect(request.body, {'gateway': 'card', 'returnUrl': 'https://shop.example/en/checkout/return?token=$token'});
      expect(request.headers['idempotency-key'], isNotEmpty);
      expect(app.launcher.tabs, [Uri.parse('https://pay.example/c/1')]);
      expect((app.view.payment as PaymentPage).opened, isTrue);
    });

    test('a page that does not open is opened again without a second payment', () async {
      final app = _shop()..api.reply('POST', payRoute, _answeredPay, status: 201);
      await app.open();
      app.accept();
      app.launcher.succeeds = false;
      await app.pay();
      expect((app.view.payment as PaymentPage).opened, isFalse);
      app.launcher.succeeds = true;
      await app.controller.openPaymentPage();
      expect((app.view.payment as PaymentPage).opened, isTrue);
      expect(app.gatewayPayments, hasLength(1));
    });

    test('an address that is not https is never opened', () async {
      final app = _shop()
        ..api.reply('POST', payRoute, {..._answeredPay, 'paymentUrl': 'http://pay.example/c/1'}, status: 201);
      await app.open();
      app.accept();
      await app.pay();
      expect(app.launcher.tabs, isEmpty);
      expect(app.view.payment, isA<PaymentIdle>());
      expect(app.view.problem, isNotNull);
    });

    test('has no page opened over a checkout that turned out paid while it was asked for', () {
      fakeAsync((time) {
        final app = _shop(clock: time.getClock(beforeExpiry).now);
        final page = Completer<FakeReply>();
        app.api.on('POST', payRoute, (_) => page.future);
        app.open().ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.accept();
        app.controller.pay().ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.api.reply('GET', session, checkoutJson({'status': 'paid', 'trackingToken': orderToken}));
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
        time.elapse(const Duration(seconds: 1));
        expect(app.state, isA<CheckoutPaid>());
        page.complete(FakeReply(201, _answeredPay));
        time.elapse(const Duration(milliseconds: 10));
        expect(app.launcher.tabs, isEmpty);
        expect(app.state, isA<CheckoutPaid>());
      });
    });

    test('that is refused as if the checkout were over says so only while the checkout is still open', () async {
      final app = _shop()..api.problem('POST', payRoute, 409, 'INVALID_TRANSITION');
      await app.open();
      app.accept();
      await app.pay();
      expect(app.reads, hasLength(2));
      expect(app.view.problem!.message, startsWith('We could not start this payment, so you were not charged.'));
      expect(app.view.problem!.wayOut, CheckoutWayOut.services);
      app.api.reply('GET', session, checkoutJson({'status': 'expired'}));
      await app.pay();
      expect(app.state, isA<CheckoutExpired>());
    });

    test('a lost connection keeps the key for the next tap, and another payment gets a new one', () async {
      final app = _shop()
        ..api.on('POST', payRoute, (_) => FakeReply.unreachable(DioExceptionType.receiveTimeout))
        ..api.reply('POST', payRoute, _answeredPay, status: 201);
      await app.open();
      app.accept();
      await app.pay();
      await app.pay();
      await app.pay();
      final keys = [for (final request in app.gatewayPayments) request.headers['idempotency-key']];
      expect(keys[0], keys[1]);
      expect(keys[2], isNot(keys[1]));
    });

    test('two taps pay once', () async {
      final app = _shop()..api.reply('POST', payRoute, _answeredPay, status: 201);
      await app.open();
      app.accept();
      await Future.wait([app.controller.pay(), app.controller.pay()]);
      expect(app.gatewayPayments, hasLength(1));
    });

    Future<CheckoutProblem> refusal(
      int status,
      String code, {
      List<({String field, String code})> errors = const [],
      Map<String, String> headers = const {},
      Map<String, Object?> extensions = const {},
    }) async {
      final app = _shop()
        ..api.problem('POST', payRoute, status, code, errors: errors, headers: headers, extensions: extensions);
      await app.open();
      app.accept();
      await app.pay();
      expect(app.view.payment, isA<PaymentIdle>(), reason: code);
      return app.view.problem!;
    }

    test('each refusal has its sentence and way out', () async {
      final range = await refusal(422, 'VALIDATION_FAILED', errors: [(field: 'gateway', code: 'out_of_range')]);
      expect(range.message, startsWith('This payment method does not accept this amount.'));
      final offered = await refusal(422, 'VALIDATION_FAILED', errors: [(field: 'gateway', code: 'not_offered')]);
      expect(offered.message, startsWith('This payment method is not available'));
      final consent = await refusal(422, 'VALIDATION_FAILED', errors: [(field: 'consent', code: 'required')]);
      expect(consent.message, 'Accept the required terms before paying.');
      expect((await refusal(502, 'GATEWAY_ERROR')).message, contains('you were not charged'));
      expect((await refusal(403, 'ACCOUNT_SUSPENDED')).wayOut, CheckoutWayOut.support);
      final maintenance = await refusal(503, 'MAINTENANCE', extensions: {'expectedEndAt': '2026-11-09T17:45:00.000Z'});
      expect(maintenance.message, endsWith('Expected back around Nov 9, 2026, 5:45 PM UTC.'));
      final open = await refusal(429, 'RATE_LIMITED', headers: {'retry-after': '40'});
      expect(open.message, endsWith('Try again in 40 s.'));
    });
  });

  group('the price lock ends after a payment page', () {
    /// Two seconds before the lock ends, on a checkout this device opened.
    void atTheEnd(void Function(FakeAsync time, TestApp app) body) {
      fakeAsync((time) {
        final app = _shop(clock: time.getClock(beforeExpiry.add(const Duration(minutes: 29, seconds: 58))).now);
        app.container.read(unfinishedCheckoutStoreProvider).keep(_record).ignore();
        app.open().ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.accept();
        body(time, app);
      });
    }

    UnfinishedCheckout? stored(FakeAsync time, TestApp app) {
      UnfinishedCheckout? record;
      app.container.read(unfinishedCheckoutStoreProvider).read().then((value) => record = value);
      time.elapse(const Duration(milliseconds: 10));
      return record;
    }

    test('the payment is still awaited, nothing new is paid and the record stays', () {
      atTheEnd((time, app) {
        app.api.reply('POST', payRoute, _answeredPay, status: 201);
        app.controller.pay().ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.api.reply('GET', session, checkoutJson({'status': 'expired'}));
        time.elapse(const Duration(seconds: 5));
        final state = app.state as CheckoutAwaitingPayment;
        expect(state.payment!.address, Uri.parse('https://pay.example/c/1'));
        expect(state.restart, (slug: slug, quantity: 1));
        app.controller.pay().ignore();
        app.controller.openPaymentPage().ignore();
        time.elapse(const Duration(milliseconds: 10));
        expect(app.gatewayPayments, hasLength(1));
        expect(app.launcher.tabs, hasLength(2));
        expect(app.state, isA<CheckoutAwaitingPayment>());
        expect(stored(time, app)!.paymentStarted, isTrue);
        expect(app.container.read(unfinishedCheckoutProvider)!.paymentStarted, isTrue);
      });
    });

    test('it is still awaited when the session ends and the account signs in again', () {
      fakeAsync((time) {
        final clock = time.getClock(beforeExpiry.add(const Duration(minutes: 29, seconds: 50)));
        final app = TestApp(clock: clock.now);
        app.api
          ..reply('GET', '/store/v1/me/wallet', walletJson())
          ..reply('GET', session, checkoutJson())
          ..reply('POST', consents, _consent(_granted), status: 201)
          ..reply('POST', payRoute, _answeredPay, status: 201);
        app.watch(unfinishedCheckoutProvider);
        signInRetail(app).ignore();
        time.elapse(const Duration(milliseconds: 10));
        final id = app.container.read(accountProvider)!.id;
        app.container
            .read(unfinishedCheckoutProvider.notifier)
            .keep(UnfinishedCheckout(token: token, slug: slug, quantity: 1, ownerId: id))
            .ignore();
        app.open().ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.accept();
        app.controller.pay().ignore();
        time.elapse(const Duration(milliseconds: 10));
        expect(app.view.payment, isA<PaymentPage>());

        app.api.problem('GET', '/store/v1/me/wallet', 401, 'UNAUTHORIZED');
        app.container.read(walletProvider.notifier).refresh().ignore();
        time.elapse(const Duration(milliseconds: 10));
        expect(app.container.read(sessionControllerProvider), isA<SignedOut>());
        expect(stored(time, app), isNull);
        app.api.reply('GET', '/store/v1/me/wallet', walletJson());
        signInRetail(app).ignore();
        time.elapse(const Duration(milliseconds: 10));
        expect(app.state, isA<CheckoutOpen>());

        app.api.reply('GET', session, checkoutJson({'status': 'expired'}));
        time.elapse(const Duration(seconds: 15));
        expect(app.state, isA<CheckoutAwaitingPayment>());
      });
    });

    test('it is still awaited after a restart of the app, from the record', () async {
      final app = _shop(checkout: {'status': 'expired'});
      await app.container.read(unfinishedCheckoutStoreProvider).keep(_record.withPaymentStarted());
      expect(await app.open(), isA<CheckoutAwaitingPayment>());
    });

    test('it is still awaited when the checkout is opened again', () {
      atTheEnd((time, app) {
        app.api.reply('POST', payRoute, _answeredPay, status: 201);
        app.controller.pay().ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.api.reply('GET', session, checkoutJson({'status': 'expired'}));
        app.container.invalidate(openCheckoutProvider(token));
        time.elapse(const Duration(seconds: 5));
        expect((app.state as CheckoutAwaitingPayment).payment, isNull);
        expect(stored(time, app), isNotNull);
      });
    });

    test('a payment that is on its way is waited for before the end counts', () {
      atTheEnd((time, app) {
        final held = Completer<FakeReply>();
        app.api.on('POST', payRoute, (_) => held.future);
        app.controller.pay().ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.api.reply('GET', session, checkoutJson({'status': 'expired'}));
        time.elapse(const Duration(seconds: 5));
        expect(app.view.payment, isA<PaymentSending>());
        held.complete(FakeReply(201, _answeredPay));
        time.elapse(const Duration(milliseconds: 10));
        expect(app.state, isA<CheckoutAwaitingPayment>());
      });
    });

    test('a payment that is refused then leaves the checkout expired', () {
      atTheEnd((time, app) {
        final held = Completer<FakeReply>();
        app.api.on('POST', payRoute, (_) => held.future);
        app.controller.pay().ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.api.reply('GET', session, checkoutJson({'status': 'expired'}));
        time.elapse(const Duration(seconds: 5));
        held.complete(problemReply(409, 'INVALID_TRANSITION'));
        time.elapse(const Duration(milliseconds: 10));
        expect(app.state, isA<CheckoutExpired>());
        expect(stored(time, app), isNull);
      });
    });
  });

  group('who keeps the order', () {
    final paid = {'status': 'paid', 'trackingToken': orderToken};

    Future<List<String>> orders(TestApp app) async => [
      for (final order in await app.container.read(guestOrdersProvider).all()) order.token,
    ];

    test('an account that signs out leaves no order of its own on the device', () async {
      for (final watched in [openCheckoutProvider(token), paymentWaitProvider(token)]) {
        final app = _shop();
        await signInRetail(app);
        final id = app.container.read(accountProvider)!.id;
        await app.container
            .read(unfinishedCheckoutStoreProvider)
            .keep(UnfinishedCheckout(token: token, slug: slug, quantity: 1, ownerId: id));
        app.watch<Object>(watched);
        await settle();
        app.api
          ..reply('POST', '/client/auth/logout', null, status: 204)
          ..reply('GET', session, checkoutJson(paid));
        await app.container.read(sessionControllerProvider.notifier).signOut();
        await settle();
        expect(app.reads, hasLength(2), reason: '$watched');
        expect(await orders(app), isEmpty, reason: '$watched');
      }
    });

    test('nor when its order is then opened by the token', () async {
      for (final watched in [openCheckoutProvider(token), paymentWaitProvider(token)]) {
        final app = _shop();
        await signInRetail(app);
        final id = app.container.read(accountProvider)!.id;
        await app.container
            .read(unfinishedCheckoutStoreProvider)
            .keep(UnfinishedCheckout(token: token, slug: slug, quantity: 1, ownerId: id));
        app.watch<Object>(watched);
        await settle();
        app.api
          ..reply('POST', '/client/auth/logout', null, status: 204)
          ..reply('GET', session, checkoutJson(paid))
          ..example('GET', '/store/v1/orders/{token}');
        await app.container.read(sessionControllerProvider.notifier).signOut();
        await settle();
        app.watch(trackedOrderProvider(orderToken));
        await settle();
        expect(app.container.read(trackedOrderProvider(orderToken)).value, isNotNull, reason: '$watched');
        expect(await orders(app), isEmpty, reason: '$watched');
      }
    });

    test('nor the order an account paid for without a record of it', () async {
      final app = _shop(checkout: paid);
      await signInRetail(app);
      await app.open();
      app.api
        ..reply('POST', '/client/auth/logout', null, status: 204)
        ..example('GET', '/store/v1/orders/{token}');
      await app.container.read(sessionControllerProvider.notifier).signOut();
      app.watch(trackedOrderProvider(orderToken));
      await settle();
      expect(await orders(app), isEmpty);
    });

    test('nor one that was on screen without a record when the account left', () async {
      for (final watched in [openCheckoutProvider(token), paymentWaitProvider(token)]) {
        for (final ended in [false, true]) {
          // The balance pays it only while the shop has the wallet on.
          for (final balancePayable in [false, true]) {
            final reason = '$watched, ended: $ended, balancePayable: $balancePayable';
            final app = _shop(checkout: {'balancePayable': balancePayable});
            await signInRetail(app);
            app.watch<Object>(watched);
            await settle();
            app.api
              ..reply('POST', '/client/auth/logout', null, status: 204)
              ..reply('GET', session, checkoutJson({...paid, 'balancePayable': balancePayable}))
              ..example('GET', '/store/v1/orders/{token}');
            if (ended) {
              app.container
                  .read(sessionSignalsProvider)
                  .end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
            } else {
              await app.container.read(sessionControllerProvider.notifier).signOut();
            }
            await settle();
            app.watch(trackedOrderProvider(orderToken));
            await settle();
            expect(app.container.read(trackedOrderProvider(orderToken)).value, isNotNull, reason: reason);
            expect(await orders(app), isEmpty, reason: reason);
          }
        }
      }
    });

    test('nor when the record is read after the payment has answered', () async {
      final gate = Completer<void>();
      final record = UnfinishedCheckout(token: token, slug: slug, quantity: 1, ownerId: 1);
      final app = TestApp(
        clock: () => beforeExpiry,
        overrides: [unfinishedCheckoutStoreProvider.overrideWithValue(_SlowStore(record, gate.future))],
      );
      app.api
        ..reply('GET', session, checkoutJson(paid))
        ..example('GET', '/store/v1/orders/{token}');
      app.watch(paymentWaitProvider(token));
      await settle();
      gate.complete();
      await settle();
      expect(app.container.read(paymentWaitProvider(token)), isA<PaymentReceived>());
      app.watch(trackedOrderProvider(orderToken));
      await settle();
      expect(await orders(app), isEmpty);
    });

    test('only a checkout this device opened as a guest', () async {
      final unknown = _shop(checkout: paid);
      await unknown.open();
      expect(await orders(unknown), isEmpty);
      // The balance pays only what was opened signed in.
      final signedIn = _shop(checkout: {...paid, 'balancePayable': true});
      await signedIn.container.read(unfinishedCheckoutStoreProvider).keep(_record);
      signedIn.api.example('GET', '/store/v1/orders/{token}');
      await signedIn.open();
      signedIn.watch(trackedOrderProvider(orderToken));
      await settle();
      expect(await orders(signedIn), isEmpty);
    });

    test('also when a later checkout has replaced the record', () async {
      for (final watched in [openCheckoutProvider(token), paymentWaitProvider(token)]) {
        final app = _shop();
        final store = app.container.read(unfinishedCheckoutStoreProvider);
        await store.keep(_record);
        app.watch<Object>(watched);
        await settle();
        await store.keep(const UnfinishedCheckout(token: 'later', slug: slug, quantity: 1, ownerId: null));
        app.api.reply('GET', session, checkoutJson(paid));
        app.container.invalidate(watched);
        await settle();
        expect(await orders(app), [orderToken], reason: '$watched');
        expect((await store.read())!.token, 'later', reason: '$watched');
      }
    });

    test('not once an account has signed in since', () async {
      final app = _shop(checkout: paid);
      app.watch(unfinishedCheckoutProvider);
      await app.container.read(unfinishedCheckoutProvider.notifier).keep(_record);
      await settle();
      await signInRetail(app);
      await settle();
      app.api.reply('POST', '/client/auth/logout', null, status: 204);
      await app.container.read(sessionControllerProvider.notifier).signOut();
      await settle();
      expect(await app.open(), isA<CheckoutPaid>());
      await settle();
      expect(await orders(app), isEmpty);
    });

    test('also when the payment is through before the order is there', () async {
      final app = _shop(checkout: {'status': 'paid'});
      await app.container.read(unfinishedCheckoutStoreProvider).keep(_record);
      await app.open();
      app.api.reply('GET', session, checkoutJson(paid));
      app.container.invalidate(openCheckoutProvider(token));
      await settle();
      expect(await orders(app), [orderToken]);
      expect(await app.container.read(unfinishedCheckoutStoreProvider).read(), isNull);
    });
  });

  group('a payment page that was handed out', () {
    test('is told on an open checkout, after a restart of the app too', () async {
      final app = _shop();
      await app.container.read(unfinishedCheckoutStoreProvider).keep(_record.withPaymentStarted());
      await app.open();
      expect(app.view.paymentStarted, isTrue);
    });

    test('is told from the moment of this payment', () async {
      final app = _shop()..api.reply('POST', payRoute, _answeredPay, status: 201);
      await app.container.read(unfinishedCheckoutStoreProvider).keep(_record);
      await app.open();
      expect(app.view.paymentStarted, isFalse);
      app.accept();
      await app.pay();
      expect(app.view.paymentStarted, isTrue);
    });
  });

  test('when the app comes back after the phone slept past the price lock, it is read once and has ended', () {
    fakeAsync((time) {
      var slept = Duration.zero;
      final clock = time.getClock(beforeExpiry);
      final app = _shop(clock: () => clock.now().add(slept));
      app.open().ignore();
      time.elapse(const Duration(milliseconds: 10));
      app.container.read(appActiveProvider.notifier).report(active: false);
      app.api.reply('GET', session, checkoutJson({'status': 'expired'}));
      // Timers stand still while the phone sleeps: only the clock moves.
      slept = const Duration(minutes: 31);
      app.container.read(appActiveProvider.notifier).report(active: true);
      time.elapse(const Duration(seconds: 1));
      expect(app.reads, hasLength(2));
      expect(app.state, isA<CheckoutExpired>());
    });
  });

  group('a balance payment whose answer is lost', () {
    FakeReply lost(SentRequest _) => FakeReply.unreachable(DioExceptionType.receiveTimeout);

    test('that the API carried out ends paid, with no second payment', () async {
      final app = await _balanceShop();
      app.api
        ..on('POST', balanceRoute, lost)
        ..reply('GET', session, checkoutJson({'status': 'paid', 'trackingToken': orderToken}))
        ..reply('GET', '/store/v1/me/wallet', walletJson({'available': '0.2100'}));
      await app.pay();
      expect((app.state as CheckoutPaid).checkout.trackingToken, orderToken);
      expect(app.balancePayments, hasLength(1));
    });

    test('ends paid once the app is back, when the network stayed away until then', () {
      fakeAsync((time) {
        final app = TestApp(clock: time.getClock(beforeExpiry).now);
        app.api
          ..reply('GET', '/store/v1/me/wallet', walletJson())
          ..reply('GET', session, checkoutJson({'balancePayable': true}))
          ..reply('POST', consents, _consent(_granted), status: 201)
          ..on('POST', balanceRoute, lost);
        signInRetail(app).ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.open().ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.accept();
        app.api
          ..on('GET', session, lost)
          ..on('GET', '/store/v1/me/wallet', lost);
        app.controller.pay().ignore();
        time.elapse(const Duration(seconds: 5));
        expect(app.view.problem, isNotNull);

        app.api
          ..reply('GET', session, checkoutJson({'status': 'paid', 'trackingToken': orderToken}))
          ..reply('GET', '/store/v1/me/wallet', walletJson({'available': '0.2100'}));
        app.container.read(appActiveProvider.notifier)
          ..report(active: false)
          ..report(active: true);
        time.elapse(const Duration(seconds: 1));
        expect((app.state as CheckoutPaid).checkout.trackingToken, orderToken);
        expect(app.balancePayments, hasLength(1));
        final asked = app.reads.length;
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
        time.elapse(const Duration(seconds: 5));
        expect(app.reads, hasLength(asked));
      });
    });

    test('that did not arrive leaves the checkout open, and the next tap sends the same key', () async {
      final app = await _balanceShop();
      app.api
        ..on('POST', balanceRoute, lost)
        ..reply('POST', balanceRoute, _answeredBalance, status: 201);
      await app.pay();
      expect(app.reads, hasLength(2));
      expect(app.view.problem, isNotNull);
      await app.pay();
      final keys = [for (final request in app.balancePayments) request.headers['idempotency-key']];
      expect(keys, hasLength(2));
      expect(keys.first, keys.last);
    });
  });

  group('paying from the balance', () {
    test('nothing is offered before the wallet is read', () async {
      final wallet = Completer<FakeReply>();
      final app = TestApp(clock: () => beforeExpiry);
      app.api
        ..on('GET', '/store/v1/me/wallet', (_) => wallet.future)
        ..reply('GET', session, checkoutJson({'balancePayable': true, 'paymentMethods': <Object>[]}));
      await signInRetail(app);
      expect(await app.open(), isA<CheckoutLoading>());
      wallet.complete(FakeReply(200, walletJson()));
      await settle();
      expect(app.view.choice, isA<BalanceChoice>());
    });

    Future<void> walletBecomes(TestApp app, Map<String, Object?> wallet) async {
      app.api.reply('GET', '/store/v1/me/wallet', wallet);
      await app.container.read(walletProvider.notifier).refresh();
      await settle();
    }

    test('a balance that fills up later does not take the place of the gateway', () async {
      final app = await _balanceShop(wallet: walletJson({'available': '1.0000'}));
      await walletBecomes(app, walletJson());
      expect(app.view.balance, isA<BalanceReady>());
      expect(app.view.choice, const GatewayChoice('card'));
    });

    test('a gateway that was paid with stays chosen when the balance comes back', () async {
      final app = await _balanceShop();
      app.api.reply('POST', payRoute, _answeredPay, status: 201);
      await walletBecomes(app, walletJson({'available': '1.0000'}));
      expect(app.view.choice, const GatewayChoice('card'));
      await app.pay();
      await walletBecomes(app, walletJson());
      expect(app.view.choice, const GatewayChoice('card'));
    });

    test('a rank that changed to merchant ends the payment choices', () async {
      final app = await _balanceShop(consentAnswer: (_) => problemReply(403, 'RANK_NOT_ALLOWED'));
      app.api.reply('GET', '/store/v1/me', {
        ...contractRoute('GET', '/store/v1/me').example! as Map<String, dynamic>,
        'rank': {'id': 2, 'name': 'Reseller', 'kind': 'merchant', 'discountPercent': '0.0000'},
      });
      await app.pay();
      expect(app.state, isA<CheckoutForMerchant>());
      expect(app.balancePayments, isEmpty);
    });

    test('is chosen when it can pay, and takes the first gateway when it cannot', () async {
      final rich = await _balanceShop();
      expect(rich.view.balance, isA<BalanceReady>());
      expect(rich.view.choice, isA<BalanceChoice>());
      final poor = await _balanceShop(wallet: walletJson({'available': '1.0000'}));
      expect(poor.view.balance, isA<BalanceInsufficient>());
      expect(poor.view.choice, const GatewayChoice('card'));
    });

    test('an unreadable wallet leaves the gateways working', () async {
      final app = TestApp(clock: () => beforeExpiry);
      app.api
        ..problem('GET', '/store/v1/me/wallet', 500, 'INTERNAL_ERROR')
        ..reply('GET', session, checkoutJson({'balancePayable': true}));
      await signInRetail(app);
      await app.open();
      expect(app.view.balance, isA<BalanceHidden>());
      expect(app.view.choice, const GatewayChoice('card'));
    });

    test('a wallet that could not be read before the checkout was opened is read again for it', () async {
      final app = TestApp(clock: () => beforeExpiry);
      app.api
        ..problem('GET', '/store/v1/me/wallet', 500, 'INTERNAL_ERROR')
        ..reply('GET', '/store/v1/me/wallet', walletJson())
        ..reply('GET', session, checkoutJson({'balancePayable': true, 'paymentMethods': <Object>[]}));
      await signInRetail(app);
      app.watch(walletProvider);
      await settle();
      expect(app.container.read(walletProvider).error, isNotNull);
      await app.open();
      expect(app.view.balance, isA<BalanceReady>());
      expect(app.view.choice, const BalanceChoice());
      expect(app.walletReads, hasLength(2));
    });

    test('a wallet that still cannot be read then leaves the gateways working', () async {
      final app = TestApp(clock: () => beforeExpiry);
      app.api
        ..problem('GET', '/store/v1/me/wallet', 500, 'INTERNAL_ERROR')
        ..reply('GET', session, checkoutJson({'balancePayable': true}));
      await signInRetail(app);
      app.watch(walletProvider);
      await settle();
      await app.open();
      expect(app.view.balance, isA<BalanceHidden>());
      expect(app.view.choice, const GatewayChoice('card'));
      expect(app.walletReads, hasLength(2));
    });

    test('no payment method at all is a state of its own', () async {
      final state = await _shop(checkout: {'paymentMethods': <Object>[]}).open() as CheckoutOpen;
      expect(state.choice, isNull);
    });

    test('pays without a body, shows the order and reads the wallet again', () async {
      final app = await _balanceShop();
      app.api.reply('POST', balanceRoute, _answeredBalance, status: 201);
      await app.container.read(unfinishedCheckoutStoreProvider).keep(_record);
      await app.pay();
      expect(app.balancePayments.single.body, isNull);
      expect(app.balancePayments.single.headers['idempotency-key'], isNotEmpty);
      expect((app.state as CheckoutPaid).checkout.trackingToken, orderToken);
      expect(await app.container.read(unfinishedCheckoutStoreProvider).read(), isNull);
    });

    test('has the wallet read again, also when the screen was closed before the answer', () {
      for (final closed in [false, true]) {
        fakeAsync((time) {
          final app = TestApp(clock: time.getClock(beforeExpiry).now);
          final held = Completer<FakeReply>();
          app.api
            ..reply('GET', '/store/v1/me/wallet', walletJson())
            ..reply('GET', session, checkoutJson({'balancePayable': true}))
            ..reply('POST', consents, _consent(_granted), status: 201)
            ..on('POST', balanceRoute, (_) => held.future);
          signInRetail(app).ignore();
          time.elapse(const Duration(milliseconds: 10));
          app.container
              .read(unfinishedCheckoutProvider.notifier)
              .keep(
                UnfinishedCheckout(
                  token: token,
                  slug: slug,
                  quantity: 1,
                  ownerId: app.container.read(accountProvider)!.id,
                ),
              )
              .ignore();
          app.watch(walletProvider);
          final screen = app.container.listen(openCheckoutProvider(token), (_, _) {});
          time.elapse(const Duration(milliseconds: 10));
          app.accept();
          app.controller.pay().ignore();
          time.elapse(const Duration(milliseconds: 10));
          if (closed) screen.close();
          time.elapse(const Duration(milliseconds: 10));
          expect(app.balancePayments, hasLength(1));
          expect(app.walletReads, hasLength(1));
          held.complete(FakeReply(201, _answeredBalance));
          time.elapse(const Duration(seconds: 1));
          expect(app.walletReads, hasLength(2), reason: 'closed: $closed');
          expect(app.container.read(unfinishedCheckoutProvider), isNull, reason: 'closed: $closed');
        });
      }
    });

    test('has the wallet read again when the answer is lost after the screen was closed', () {
      fakeAsync((time) {
        final app = TestApp(clock: time.getClock(beforeExpiry).now);
        final held = Completer<FakeReply>();
        app.api
          ..reply('GET', '/store/v1/me/wallet', walletJson())
          ..reply('GET', session, checkoutJson({'balancePayable': true}))
          ..reply('POST', consents, _consent(_granted), status: 201)
          ..on('POST', balanceRoute, (_) => held.future);
        signInRetail(app).ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.watch(walletProvider);
        final screen = app.container.listen(openCheckoutProvider(token), (_, _) {});
        time.elapse(const Duration(milliseconds: 10));
        app.accept();
        app.controller.pay().ignore();
        time.elapse(const Duration(milliseconds: 10));
        screen.close();
        time.elapse(const Duration(milliseconds: 10));
        held.complete(FakeReply.unreachable(DioExceptionType.receiveTimeout));
        time.elapse(const Duration(seconds: 1));
        expect(app.walletReads, hasLength(2));
      });
    });

    test('a lost connection keeps the key, so the next tap replays the payment', () async {
      final app = await _balanceShop();
      app.api
        ..on('POST', balanceRoute, (_) => FakeReply.unreachable(DioExceptionType.receiveTimeout))
        ..reply('POST', balanceRoute, _answeredBalance, status: 201);
      await app.pay();
      expect(app.view.problem, isNotNull);
      await app.pay();
      final keys = [for (final request in app.balancePayments) request.headers['idempotency-key']];
      expect(keys, hasLength(2));
      expect(keys.first, keys.last);
      expect(app.state, isA<CheckoutPaid>());
    });

    test('a reused key gets one new try', () async {
      final app = await _balanceShop();
      app.api
        ..problem('POST', balanceRoute, 409, 'IDEMPOTENCY_KEY_REUSED')
        ..reply('POST', balanceRoute, _answeredBalance, status: 201);
      await app.pay();
      final keys = [for (final request in app.balancePayments) request.headers['idempotency-key']];
      expect(keys.first, isNot(keys.last));
      expect(app.state, isA<CheckoutPaid>());

      final twice = await _balanceShop();
      twice.api.problem('POST', balanceRoute, 409, 'IDEMPOTENCY_KEY_REUSED');
      await twice.pay();
      expect(twice.balancePayments, hasLength(2));
    });

    /// A balance payment the API is still working on, in fake time.
    void stillWorking(void Function(FakeAsync time, TestApp app) body, {void Function(TestApp app)? beforePaying}) {
      fakeAsync((time) {
        final clock = time.getClock(beforeExpiry);
        final app = TestApp(clock: clock.now);
        app.api
          ..reply('GET', '/store/v1/me/wallet', walletJson())
          ..reply('GET', session, checkoutJson({'balancePayable': true}))
          ..reply('POST', consents, _consent(['terms', 'privacy', 'withdrawal_waiver']), status: 201)
          ..problem('POST', balanceRoute, 409, 'IDEMPOTENCY_IN_PROGRESS', headers: {'retry-after': '2'});
        signInRetail(app).ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.open().ignore();
        time.elapse(const Duration(milliseconds: 10));
        app.accept();
        beforePaying?.call(app);
        app.controller.pay().ignore();
        time.elapse(const Duration(milliseconds: 10));
        body(time, app);
      });
    }

    test('sends the same key three times in all, waiting what the API asks', () {
      stillWorking((time, app) {
        expect(app.balancePayments, hasLength(1));
        time.elapse(const Duration(seconds: 1));
        expect(app.balancePayments, hasLength(1));
        time.elapse(const Duration(seconds: 1));
        expect(app.balancePayments, hasLength(2));
        time.elapse(const Duration(seconds: 10));
        expect(app.balancePayments, hasLength(3));
        expect({for (final request in app.balancePayments) request.headers['idempotency-key']}, hasLength(1));
        expect(app.view.payment, isA<PaymentIdle>());
        expect(app.view.problem, isNotNull);
      });
    });

    test('stops when the screen is left while it waits', () {
      stillWorking((time, app) {
        app.container.invalidate(openCheckoutProvider(token));
        time.elapse(const Duration(seconds: 10));
        expect(app.balancePayments, hasLength(1));
      });
    });

    test('stops when the account signs out while it waits', () {
      stillWorking((time, app) {
        app.api.reply('POST', '/client/auth/logout', null, status: 204);
        app.container.read(sessionControllerProvider.notifier).signOut().ignore();
        time.elapse(const Duration(seconds: 10));
        expect(app.balancePayments, hasLength(1));
        expect((app.state as CheckoutOpen).payment, isA<PaymentIdle>());
        expect((app.state as CheckoutOpen).accepted, isEmpty);
      });
    });

    test('stops when the session ends in the moment it goes on', () {
      stillWorking(
        (time, app) {
          time.elapse(const Duration(seconds: 10));
          expect(app.container.read(sessionControllerProvider), isA<SignedOut>());
          expect(app.balancePayments, hasLength(1));
        },
        // The timer of the second try starts later, so this one runs right before it.
        beforePaying: (app) => Timer(const Duration(seconds: 2), () {
          app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
        }),
      );
    });

    test('an account that leaves while the consents are sent pays nothing', () async {
      final held = Completer<FakeReply>();
      final app = await _balanceShop(consentAnswer: (_) => held.future);
      final paying = app.controller.pay();
      await settle();
      app.api.reply('POST', '/client/auth/logout', null, status: 204);
      await app.container.read(sessionControllerProvider.notifier).signOut();
      held.complete(FakeReply(201, _consent(_granted)));
      await paying;
      await settle();
      expect(app.balancePayments, isEmpty);
    });

    Future<TestApp> refused(int status, String code) async {
      final app = await _balanceShop();
      app.api.problem('POST', balanceRoute, status, code);
      await app.pay();
      return app;
    }

    test('a 401 asks to sign in and does not end the session by itself', () async {
      final app = await refused(401, 'UNAUTHORIZED');
      expect(app.view.problem!.wayOut, CheckoutWayOut.signIn);
      expect(app.container.read(sessionControllerProvider), isA<SignedIn>());
    });

    test('a 401 of a session that has ended signs out and says so', () async {
      final app = await _balanceShop();
      app.api
        ..problem('POST', balanceRoute, 401, 'UNAUTHORIZED')
        ..problem('GET', '/store/v1/me', 401, 'UNAUTHORIZED');
      await app.pay();
      final ended = app.container.read(sessionControllerProvider) as SignedOut;
      expect(ended.endedBy?.code, 'UNAUTHORIZED');
      expect(app.view.balance, isA<BalanceSignIn>());
      expect(app.view.payment, isA<PaymentIdle>());
    });

    test('a checkout of another account can only be opened again, also from a link', () async {
      final app = await _balanceShop();
      app.api
        ..problem('POST', balanceRoute, 403, 'FORBIDDEN')
        ..on('GET', serviceList, (_) => pageOfCards(1, 3, total: 3));
      expect(app.view.restart, isNull);
      expect(app.api.sent('GET', serviceList), isEmpty);
      await app.pay();
      expect(app.view.problem!.wayOut, CheckoutWayOut.reopen);
      expect(app.view.restart, (slug: 'service-1', quantity: 1));
    });

    test('a checkout opened without the account finds what to open again', () async {
      final app = TestApp(clock: () => beforeExpiry);
      app.api
        ..reply('GET', '/store/v1/me/wallet', walletJson())
        ..reply('GET', session, checkoutJson())
        ..on('GET', serviceList, (_) => pageOfCards(1, 3, total: 3));
      await signInRetail(app);
      await app.open();
      expect(app.view.balance, isA<BalanceReopen>());
      expect(app.view.restart, (slug: 'service-1', quantity: 1));
    });

    test('a short or held balance offers its way out and reads the checkout and the wallet again', () async {
      final short = await refused(402, 'INSUFFICIENT_FUNDS');
      expect(short.view.problem!.wayOut, CheckoutWayOut.addFunds);
      expect(short.reads, hasLength(2));
      expect(short.walletReads, hasLength(2));
      for (final code in ['WALLET_FROZEN', 'WALLET_DISABLED']) {
        final held = await refused(409, code);
        expect(held.view.problem, isNotNull, reason: code);
        expect(held.reads, hasLength(2), reason: code);
      }
      final rank = await refused(403, 'RANK_NOT_ALLOWED');
      expect(rank.view.problem!.message, startsWith('Your account orders at its own prices'));
      expect(rank.walletReads, hasLength(2));
    });

    test('a checkout that was paid elsewhere is read again', () async {
      final app = await _balanceShop();
      app.api.problem('POST', balanceRoute, 409, 'INVALID_TRANSITION');
      app.api.reply('GET', session, checkoutJson({'status': 'paid', 'trackingToken': orderToken}));
      await app.pay();
      expect(app.state, isA<CheckoutPaid>());
    });

    test('a service that is off sale is named once the checkout turns out to be open, and not before', () {
      fakeAsync((time) {
        const moment = Duration(milliseconds: 10);
        final app = TestApp(clock: time.getClock(beforeExpiry).now);
        app.api
          ..reply('GET', '/store/v1/me/wallet', walletJson())
          ..reply('GET', session, checkoutJson({'balancePayable': true}))
          ..reply('POST', consents, _consent(_granted), status: 201)
          ..problem('POST', balanceRoute, 409, 'INVALID_TRANSITION');
        signInRetail(app).ignore();
        time.elapse(moment);
        app.open().ignore();
        time.elapse(moment);
        app.accept();
        app.api.problem('GET', session, 500, 'INTERNAL_ERROR');
        app.controller.pay().ignore();
        time.elapse(moment);
        expect(app.view.problem!.message, startsWith('This checkout was already paid or has expired.'));
        app.api.reply('GET', session, checkoutJson({'balancePayable': true}));
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
        time.elapse(const Duration(seconds: 1));
        expect(
          app.view.problem!.message,
          'This service is no longer available, so nothing was charged. Choose another one.',
        );
        expect(app.view.problem!.wayOut, CheckoutWayOut.services);
        // Another way to pay starts without that word, and a read of the checkout does not bring it back.
        app.controller.choose(const GatewayChoice('card'));
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
        time.elapse(const Duration(seconds: 1));
        expect(app.view.problem, isNull);
      });
    });

    test('nothing of the account stays for the next one', () async {
      final app = await _balanceShop();
      app.controller.setMarketing(true);
      await app.signIn(AccountFamily.store, account: {'id': 999});
      await settle();
      expect(app.view.accepted, isEmpty);
      expect(app.view.marketing, isFalse);
    });

    test('a gateway the person chose stays chosen', () async {
      final app = await _balanceShop();
      app.controller.choose(const GatewayChoice('card'));
      expect(app.view.choice, const GatewayChoice('card'));
    });
  });
}
