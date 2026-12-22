import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_form_page.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_page.dart';
import 'package:imei_hub/features/checkout/presentation/payment_wait_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../support/golden.dart';
import '../support/live.dart';
import '../support/pump.dart';
import '../support/spoken.dart';
import 'checkout_helpers.dart';

Future<void> _back(LiveScreen screen, Map<String, Object?> checkout) async {
  screen
    ..shop()
    ..api.reply('GET', session, checkout);
  await screen.customer();
}

void main() {
  setUpAll(loadAppFont);

  group('pictures', () {
    screenPictures(
      'buy_customer_wait',
      prepare: (screen) => _back(screen, griffinCheckout),
      page: () => const PaymentWaitPage(token),
    );
    screenPictures(
      'buy_customer_wait_page_open',
      prepare: (screen) async {
        await _back(screen, agreed(griffinCheckout));
        screen.api.reply('POST', payRoute, payAnswer);
      },
      page: () => const CheckoutPage(token),
      after: (screen) async {
        await screen.tap(find.text('Binance Pay'));
        await screen.tap(find.text(r'Pay $43.30'));
      },
    );
    screenPictures(
      'buy_customer_wait_paid',
      prepare: (screen) => _back(screen, {...griffinCheckout, 'status': 'paid'}),
      page: () => const PaymentWaitPage(token),
    );
    screenPictures(
      'buy_customer_wait_lost',
      prepare: (screen) async {
        screen
          ..shop()
          ..api.problem('GET', session, 404, 'NOT_FOUND');
        await screen.customer();
      },
      page: () => const PaymentWaitPage(token),
    );

    var now = testNow;
    setUp(() => now = testNow);
    for (final (end, brightness, size, text) in [
      ('light', Brightness.light, designPhone, 1.0),
      ('dark', Brightness.dark, designPhone, 1.0),
      ('small', Brightness.light, smallPhone, 1.0),
      ('text_1.3', Brightness.light, designPhone, 1.3),
      ('small_text_2.0', Brightness.light, smallPhone, 2.0),
    ]) {
      testScreen('buy_customer_wait_late $end', clock: () => now, size: size, text: text, stillMotion: true, (
        screen,
      ) async {
        final semantics = screen.tester.ensureSemantics();
        await _back(screen, griffinCheckout);
        await screen.show(const PaymentWaitPage(token), brightness: brightness);
        now = now.add(const Duration(minutes: 3));
        await screen.pass(3500);
        await screen.settle();
        await shoot(screen.tester, 'buy_customer_wait_late_$end');
        await expectLater(screen.tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(screen.tester, meetsGuideline(labeledTapTargetGuideline));
        semantics.dispose();
      });
    }
  });

  group('the wait', () {
    var now = testNow;
    setUp(() => now = testNow);

    /// The two minutes of the wait go by without an answer.
    Future<void> late(LiveScreen screen) async {
      now = now.add(const Duration(minutes: 3));
      await screen.pass(3500);
    }

    testScreen('goes on by itself and leads to the order once', (screen) async {
      await _back(screen, griffinCheckout);
      await screen.show(const PaymentWaitPage(token));
      expect(find.text('Confirming your payment'), findsOneWidget);
      expect(find.textContaining(r'$43.30'), findsOneWidget);
      screen.api.reply('GET', session, {...griffinCheckout, 'status': 'paid', 'trackingToken': orderToken});
      await screen.pass(8000);
      final (:order, :from) = screen.routes.placedOrders.single;
      expect(order.token, orderToken);
      expect(order.service, 'Griffin-Unlocker Create New Account 12 Months');
      expect(from, isNull);
      expect(find.text('Payment received'), findsOneWidget);
    });

    testScreen('says after two minutes what to do, and checks again', clock: () => now, (screen) async {
      await _back(screen, griffinCheckout);
      await screen.show(const PaymentWaitPage(token));
      expect(find.text('Check again'), findsNothing);
      await late(screen);
      expect(find.text('We have not received the payment confirmation yet'), findsOneWidget);
      // The start of the token is what the support asks for; the token itself stays a secret.
      expect(find.text('Checkout reference: ${token.substring(0, 8)}'), findsOneWidget);
      expect(find.textContaining(token), findsNothing);
      final read = screen.api.sent('GET', session).length;
      await screen.tap(find.text('Check again'));
      expect(screen.api.sent('GET', session).length, greaterThan(read));
      expect(find.text('Confirming your payment'), findsOneWidget);
    });

    testScreen('fades its words into the next ones, and reads only those out', clock: () => now, (screen) async {
      final semantics = screen.tester.ensureSemantics();
      await _back(screen, griffinCheckout);
      await screen.show(const PaymentWaitPage(token));
      now = now.add(const Duration(minutes: 3));
      final next = find.text('We have not received the payment confirmation yet');
      for (var i = 0; i < 100 && next.evaluate().isEmpty; i++) {
        await screen.tester.runAsync(pumpEventQueue);
        await screen.tester.pump(const Duration(milliseconds: 50));
      }
      await screen.tester.pump(const Duration(milliseconds: 50));
      expect(next, findsOneWidget);
      expect(find.text('Confirming your payment'), findsOneWidget);
      expect(spoken('Confirming your payment'), findsNothing);
      await screen.pass(1000);
      expect(find.text('Confirming your payment'), findsNothing);
      semantics.dispose();
    });

    testScreen('offers a new start only when the lock and the wait are over', clock: () => now, (screen) async {
      await _back(screen, {...griffinCheckout, 'status': 'expired'});
      await screen.show(const PaymentWaitPage(token));
      expect(find.text('Start again'), findsNothing);
      expect(find.text('Back to payment'), findsNothing);
      await late(screen);
      await screen.tap(find.text('Start again'));
      await screen.pass(1000);
      expect(screen.tester.widget<CheckoutFormPage>(find.byType(CheckoutFormPage)).slug, slug);
    });

    testScreen('leads to other services when the one that was bought is gone', clock: () => now, (screen) async {
      // The first answer is the one that counts: the list is read once.
      screen.api.reply('GET', serviceList, const <Object?>[], headers: {'x-total-count': '0'});
      await _back(screen, {...griffinCheckout, 'status': 'expired'});
      await screen.show(const PaymentWaitPage(token));
      expect(find.text('Browse services'), findsNothing);
      await late(screen);
      expect(find.text('Start again'), findsNothing);
      await screen.tap(find.text('Browse services'));
      expect(screen.routes.replaced, const [AppDestination.services()]);
    });

    testScreen('says why a check failed and goes on', (screen) async {
      await _back(screen, griffinCheckout);
      screen.api.on('GET', session, (_) => FakeReply.unreachable());
      await screen.show(const PaymentWaitPage(token));
      await screen.pass(4000);
      expect(find.text(failureText(const NetworkFailure())), findsOneWidget);
      expect(find.text('Confirming your payment'), findsOneWidget);
      expect(find.text('Back to payment'), findsNothing);
      // Once the phone is online again the checkout is there too, not only its payment.
      screen.api.reply('GET', session, griffinCheckout);
      await screen.pass(20000);
      expect(find.textContaining(r'$43.30'), findsOneWidget);
      expect(find.text('Back to payment'), findsOneWidget);
    });

    testScreen('gets the amount too when the checkout could not be read and every check of the payment could', (
      screen,
    ) async {
      await _back(screen, griffinCheckout);
      // The check of the payment reads first and gets its answer; the read after it is that of the checkout.
      screen.api
        ..problem('GET', session, 500, 'INTERNAL_ERROR')
        ..reply('GET', session, griffinCheckout);
      await screen.show(const PaymentWaitPage(token));
      expect(find.textContaining(r'$43.30'), findsNothing);
      expect(find.text('Confirming your payment'), findsOneWidget);
      await screen.pass(6000);
      expect(find.textContaining(r'$43.30'), findsOneWidget);
      expect(find.text('Back to payment'), findsOneWidget);
    });

    testScreen('leads back to the ways to pay, and a payment that arrives late still counts', (screen) async {
      await _back(screen, griffinCheckout);
      await screen.show(const PaymentWaitPage(token));
      await screen.tap(find.text('Back to payment'));
      await screen.pass(1000);
      expect(find.byType(PaymentWaitPage), findsNothing);
      expect(find.text('Review and pay'), findsOneWidget);
      expect(find.text(r'Pay $43.30'), findsOneWidget);
      expect(find.textContaining('You already opened a payment page'), findsOneWidget);
      screen.api.reply('GET', session, {...griffinCheckout, 'status': 'paid', 'trackingToken': orderToken});
      await screen.pass(4000);
      expect(screen.routes.placedOrders.single.order.token, orderToken);
    });

    testScreen('leads to the support', (screen) async {
      await _back(screen, griffinCheckout);
      await screen.show(const PaymentWaitPage(token));
      await screen.tap(find.text('Contact support'));
      expect(screen.routes.visited, const [AppDestination.support()]);
    });

    testScreen('names no amount of an account that signed out', (screen) async {
      await _back(screen, griffinCheckout);
      await screen.show(const PaymentWaitPage(token));
      screen.api
        ..reply('POST', '/client/auth/logout', null, status: 204)
        ..on('GET', session, (_) => Completer<FakeReply>().future);
      await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
      await screen.pass();
      expect(find.textContaining(r'$43.30'), findsNothing);
      expect(find.text('Confirming your payment'), findsOneWidget);
    });

    testScreen('ends when the checkout does not exist', (screen) async {
      screen
        ..shop()
        ..api.problem('GET', session, 404, 'NOT_FOUND');
      await screen.customer();
      await screen.show(const PaymentWaitPage(token));
      expect(find.text('We could not find this checkout'), findsOneWidget);
      await screen.tap(find.text('Browse services'));
      expect(screen.routes.replaced, const [AppDestination.services()]);
    });

    testScreen('leaves for the order when the page above it closes', (screen) async {
      await _back(screen, griffinCheckout);
      await screen.show(const PaymentWaitPage(token));
      final navigator = Navigator.of(screen.tester.element(find.byType(PaymentWaitPage)));
      navigator.push(MaterialPageRoute<void>(builder: (_) => const SizedBox())).ignore();
      await screen.pass(1000);
      screen.api.reply('GET', session, {...griffinCheckout, 'status': 'paid', 'trackingToken': orderToken});
      await screen.pass(4000);
      expect(screen.routes.placedOrders, isEmpty);
      navigator.pop();
      await screen.pass(1000);
      expect(screen.routes.placedOrders, hasLength(1));
    });
  });
}
