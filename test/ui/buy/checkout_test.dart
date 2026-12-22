import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/checkout/domain/unfinished_checkout.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_form_page.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_page.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_status.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'checkout_helpers.dart';

/// A signed-in customer in front of [checkout].
Future<void> _customer(LiveScreen screen, Map<String, Object?> checkout, {Map<String, Object?>? wallet}) async {
  screen
    ..shop(wallet: wallet)
    ..api.reply('GET', session, checkout);
  await screen.customer();
}

Map<String, Object?> get _small => walletJson({'balance': '12.4000', 'available': '12.4000'});

void main() {
  setUpAll(loadAppFont);

  group('pictures', () {
    screenPictures(
      'buy_customer_checkout',
      prepare: (screen) => _customer(screen, griffinCheckout, wallet: _small),
      page: () => const CheckoutPage(token),
    );
    screenPictures(
      'buy_customer_checkout_unticked',
      height: 1180,
      prepare: (screen) => _customer(screen, {...griffinCheckout, 'paymentMethods': openJson()['paymentMethods']}),
      page: () => const CheckoutPage(token),
      after: (screen) => screen.tap(find.byType(AppButton).last),
    );
    screenPictures(
      'buy_customer_checkout_taxed',
      environment: guestBuild,
      prepare: (screen) async => screen
        ..shop()
        ..api.reply('GET', session, openJson({'quantity': 3})),
      page: () => const CheckoutPage(token),
    );
    screenPictures(
      'buy_customer_checkout_returned',
      prepare: (screen) => _customer(screen, griffinCheckout, wallet: _small),
      page: () => const CheckoutPage(token, returned: true),
    );
    screenPictures(
      'buy_customer_checkout_refused',
      prepare: (screen) async {
        await _customer(screen, agreed(griffinCheckout), wallet: _small);
        screen.api.problem('POST', payRoute, 502, 'GATEWAY_ERROR');
      },
      page: () => const CheckoutPage(token),
      after: (screen) => screen.tap(find.text(r'Pay $43.30')),
    );
    screenPictures(
      'buy_customer_checkout_loading',
      prepare: (screen) async {
        screen
          ..shop()
          ..api.on('GET', session, (_) => Completer<FakeReply>().future);
        await screen.customer();
      },
      page: () => const CheckoutPage(token),
    );
    screenPictures(
      'buy_customer_checkout_expired',
      prepare: (screen) => _customer(screen, {...griffinCheckout, 'status': 'expired'}),
      page: () => const CheckoutPage(token),
    );
  });

  group('agreements', () {
    testScreen('missing ones say so, the first gets the focus and nothing is sent', (screen) async {
      await _customer(screen, griffinCheckout);
      await screen.show(const CheckoutPage(token));
      await screen.tap(_pay);
      expect(find.text('Tick this box to continue.'), findsNWidgets(3));
      expect(find.text('Tick the boxes in red to continue.'), findsOneWidget);
      expect(_focused(screen, 'I have read and accept'), isTrue);
      expect(screen.api.sent('POST', consents), isEmpty);
      expect(screen.api.sent('POST', balanceRoute), isEmpty);
      await _tick(screen, 'I have read and accept');
      expect(find.text('Tick this box to continue.'), findsNWidgets(2));
      await screen.tap(_pay);
      expect(_focused(screen, 'I have read the'), isTrue);
      await _tick(screen, 'I have read the');
      await _tick(screen, 'I accept the');
      expect(find.text('Tick the boxes in red to continue.'), findsNothing);
    });

    testScreen('are recorded with the wish for news before the payment', (screen) async {
      await _customer(screen, griffinCheckout, wallet: _small);
      screen.api
        ..reply('POST', consents, {
          'records': <Object>[],
          'consent': {
            'required': ['terms', 'privacy', 'refund_policy'],
            'granted': ['terms', 'privacy', 'refund_policy', 'marketing'],
            'complete': true,
          },
        }, status: 201)
        ..reply('POST', payRoute, payAnswer);
      await screen.show(const CheckoutPage(token));
      for (final words in ['I have read and accept', 'I have read the', 'I accept the', 'Send me offers']) {
        await _tick(screen, words);
      }
      await screen.tap(_pay);
      expect(screen.api.sent('POST', consents).single.body.toString(), contains('marketing'));
      expect((screen.api.sent('POST', payRoute).single.body! as Map)['gateway'], 'binance');
    });

    testScreen('are read once each, with their link after them', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      await _customer(screen, griffinCheckout);
      await screen.show(const CheckoutPage(token));
      final read = [
        for (final node in screen.tester.semantics.simulatedAccessibilityTraversal()) node.getSemanticsData().label,
      ];
      expect(read.where((words) => words == 'Payment method'), hasLength(1));
      expect(read.skipWhile((words) => !words.startsWith('I have read and accept')).take(6), [
        'I have read and accept the Terms of service.',
        'Terms of service',
        'I have read the Privacy policy.',
        'Privacy policy',
        'I accept the Refund policy.',
        'Refund policy',
      ]);
      semantics.dispose();
    });

    testScreen('lead to their pages', (screen) async {
      await _customer(screen, griffinCheckout);
      await screen.show(const CheckoutPage(token));
      for (final name in ['Terms of service', 'Privacy policy', 'Refund policy']) {
        await screen.tester.ensureVisible(find.textContaining(name));
        await screen.pass();
        await screen.tester.tapOnText(find.textRange.ofSubstring(name));
      }
      expect(screen.routes.visited, const [
        AppDestination.sitePage('terms'),
        AppDestination.sitePage('privacy'),
        AppDestination.sitePage('refund'),
      ]);
    });
  });

  group('a payment page', () {
    Future<void> opened(LiveScreen screen) async {
      await _customer(screen, agreed(griffinCheckout), wallet: _small);
      screen.api.reply('POST', payRoute, payAnswer);
      await screen.show(const CheckoutPage(token));
      await screen.tap(_pay);
    }

    testScreen('opens in the browser and can be opened again without a second payment', (screen) async {
      await opened(screen);
      expect(screen.owner.asked, isEmpty);
      expect(screen.app.launcher.tabs, [Uri.parse('https://pay.example/c/cs_9001')]);
      expect(find.text('Confirming your payment'), findsOneWidget);
      expect(find.text(r'Binance Pay, $43.30'), findsOneWidget);
      await screen.tap(find.text('Open the payment page again'));
      expect(screen.app.launcher.tabs, hasLength(2));
      expect(screen.api.sent('POST', payRoute), hasLength(1));
    });

    testScreen('that did not open says so', (screen) async {
      screen.app.launcher.succeeds = false;
      await opened(screen);
      expect(find.text('The payment page did not open'), findsOneWidget);
      screen.app.launcher.succeeds = true;
      await screen.tap(find.text('Open the payment page'));
      expect(find.text('Confirming your payment'), findsOneWidget);
    });

    testScreen('leaves the other ways to pay open, with a warning', (screen) async {
      await opened(screen);
      await screen.tap(find.text('Back to payment'));
      expect(find.textContaining('You already opened a payment page'), findsOneWidget);
      await screen.tap(find.text('NOWPayments'));
      await screen.tap(_pay);
      expect((screen.api.sent('POST', payRoute).last.body! as Map)['gateway'], 'nowpayments');
      expect(find.text(r'NOWPayments, $43.30'), findsOneWidget);
      await screen.tap(find.text('Back to payment'));
      await screen.tap(find.text('See the payment'));
      expect(find.text('Confirming your payment'), findsOneWidget);
    });

    testScreen('of a checkout that is gone ends the wait', (screen) async {
      await opened(screen);
      screen.api.problem('GET', session, 404, 'NOT_FOUND');
      await screen.pass(4000);
      expect(find.text('We could not find this checkout'), findsOneWidget);
      expect(find.text('Confirming your payment'), findsNothing);
    });

    testScreen('leads to the order once it is paid, also from the ways to pay', (screen) async {
      await opened(screen);
      await screen.tap(find.text('Back to payment'));
      screen.api.reply('GET', session, {...griffinCheckout, 'status': 'paid', 'trackingToken': orderToken});
      await screen.pass(4000);
      final (:order, :from) = screen.routes.placedOrders.single;
      expect(order.token, orderToken);
      expect(order.service, 'Griffin-Unlocker Create New Account 12 Months');
      expect(from, isNotNull);
    });
  });

  testScreen('a payment page of an earlier run is still waited for', (screen) async {
    await _customer(screen, griffinCheckout);
    final account = screen.container.read(checkoutBuyerProvider)!.accountId;
    await screen.tester.runAsync(
      () => screen.container
          .read(unfinishedCheckoutProvider.notifier)
          .keep(UnfinishedCheckout(token: token, slug: slug, quantity: 1, ownerId: account, paymentStarted: true)),
    );
    await screen.show(const CheckoutPage(token));
    // The wait comes first, so that nobody pays twice by mistake.
    expect(find.text('Confirming your payment'), findsOneWidget);
    await screen.tap(find.text('Back to payment'));
    expect(find.text('Review and pay'), findsOneWidget);
    expect(find.textContaining('You already opened a payment page'), findsOneWidget);
    screen.api.reply('GET', session, {...griffinCheckout, 'status': 'paid', 'trackingToken': orderToken});
    await screen.pass(4000);
    expect(screen.routes.placedOrders.single.order.token, orderToken);
  });

  group('the store balance', () {
    Future<void> show(LiveScreen screen, {bool confirms = false}) async {
      await _customer(screen, agreed(griffinCheckout));
      screen.api.reply('POST', balanceRoute, balanceAnswer);
      screen.container.read(phoneSettingsProvider.notifier).change((all) => all.copyWith(confirmPayments: confirms));
      await screen.show(const CheckoutPage(token));
    }

    testScreen('pays once and hands the button over to the order', (screen) async {
      await show(screen);
      final button = screen.tester.getRect(find.byType(AppButton).last);
      await screen.tester.tap(_pay);
      await screen.tester.tap(_pay, warnIfMissed: false);
      await screen.pass();
      expect(screen.owner.asked, isEmpty);
      expect(screen.api.sent('POST', balanceRoute), hasLength(1));
      final (:order, :from) = screen.routes.placedOrders.single;
      expect(order.token, orderToken);
      expect(from, button);
      // The page keeps what it shows until the next one covers it.
      expect(find.text('Review and pay'), findsOneWidget);
      expect(find.byType(PaymentStatusPage), findsNothing);
    });

    testScreen('is asked for with the fingerprint', (screen) async {
      await show(screen, confirms: true);
      screen.owner.answer = OwnerAnswer.dismissed;
      await screen.tap(_pay);
      expect(screen.owner.asked, [r'Pay $43.30']);
      expect(screen.api.sent('POST', balanceRoute), isEmpty);
      screen.owner.answer = OwnerAnswer.confirmed;
      await screen.tap(_pay);
      expect(screen.api.sent('POST', balanceRoute), hasLength(1));
    });

    testScreen('can be too low by the time it pays', (screen) async {
      await _customer(screen, agreed(griffinCheckout));
      screen.api
        ..problem('POST', balanceRoute, 409, 'INSUFFICIENT_FUNDS')
        ..reply('GET', '/store/v1/me/wallet', _small);
      await screen.show(const CheckoutPage(token));
      await screen.tap(_pay);
      expect(screen.routes.placedOrders, isEmpty);
      expect(find.textContaining('Your store balance is lower than the total'), findsOneWidget);
      await screen.tap(find.descendant(of: find.byType(Refusal), matching: find.text('Add funds')));
      expect(screen.routes.visited, const [AppDestination.addFunds()]);
    });

    testScreen('that is too low leads to Add funds', (screen) async {
      await _customer(screen, griffinCheckout, wallet: _small);
      await screen.show(const CheckoutPage(token));
      expect(find.text(r'Available: $12.40'), findsOneWidget);
      expect(screen.tester.widget<RadioRow>(_row('Store balance')).onTap, isNull);
      expect(screen.tester.widget<RadioRow>(_row('Binance Pay')).on, isTrue);
      await screen.tap(find.text('Add funds'));
      expect(screen.routes.visited, const [AppDestination.addFunds()]);
    });

    testScreen('stays hidden for who hides it', (screen) async {
      await _customer(screen, griffinCheckout);
      screen.container.read(phoneSettingsProvider.notifier).change((all) => all.copyWith(hideBalance: true));
      await screen.show(const CheckoutPage(token));
      expect(find.text('Available: ••••••'), findsOneWidget);
      expect(find.textContaining('50.00'), findsNothing);
    });

    testScreen('on hold leads to the support', (screen) async {
      await _customer(
        screen,
        griffinCheckout,
        wallet: walletJson({
          'frozen': {'at': '2026-11-01T09:00:00.000Z', 'reason': null},
        }),
      );
      await screen.show(const CheckoutPage(token));
      expect(find.textContaining('on hold'), findsOneWidget);
      await screen.tap(find.text('Contact support'));
      expect(screen.routes.visited, const [AppDestination.support()]);
    });

    testScreen('asks a visitor to sign in', (screen) async {
      screen
        ..shop()
        ..api.reply('GET', session, griffinCheckout);
      await screen.show(const CheckoutPage(token));
      await screen.tap(find.text('Sign in'));
      expect(screen.routes.visited, const [AppDestination.signIn()]);
    });

    testScreen('goes with the account that signs out', (screen) async {
      await _customer(screen, griffinCheckout);
      await screen.show(const CheckoutPage(token));
      expect(find.text(r'Available: $50.00'), findsOneWidget);
      screen.api.reply('POST', '/client/auth/logout', null, status: 204);
      await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
      await screen.settle();
      expect(find.textContaining('50.00'), findsNothing);
      expect(find.text('Sign in'), findsOneWidget);
      expect(screen.tester.widget<RadioRow>(_row('Binance Pay')).on, isTrue);
    });

    testScreen('needs a new checkout when the account did not open this one', (screen) async {
      await _customer(screen, {...griffinCheckout, 'balancePayable': false, 'quantity': 2});
      await screen.show(const CheckoutPage(token));
      await screen.tap(find.text('Start a new checkout'));
      await screen.pass(1000);
      final form = screen.tester.widget<CheckoutFormPage>(find.byType(CheckoutFormPage));
      expect((form.slug, form.quantity), (slug, 2));
    });
  });

  group('the price lock', () {
    var now = testNow;
    setUp(() => now = testNow);

    testScreen('counts for the eye and is read out only near its end', clock: () => now, (screen) async {
      final semantics = screen.tester.ensureSemantics();
      await _customer(screen, griffinCheckout);
      await screen.show(const CheckoutPage(token));
      final about = find.bySemanticsLabel('Price locked for about 30 minutes');
      expect(about, findsOneWidget);
      expect(screen.tester.getSemantics(about).flagsCollection.isLiveRegion, isFalse);
      now = now.add(const Duration(seconds: 11));
      await screen.pass(1000);
      expect(find.text('Price locked for 29:30'), findsOneWidget);
      expect(about, findsOneWidget);
      now = testNow.add(const Duration(minutes: 26));
      await screen.pass(1000);
      final soon = find.bySemanticsLabel('Price locked for about 4 minutes');
      expect(screen.tester.getSemantics(soon).flagsCollection.isLiveRegion, isTrue);
      semantics.dispose();
    });
  });

  group('no payment', () {
    testScreen('without a way to pay', (screen) async {
      await _customer(screen, {...griffinCheckout, 'paymentMethods': <Object>[], 'balancePayable': false});
      screen.api.reply('GET', '/store/v1/me/wallet', walletJson({'enabled': false}));
      await screen.show(const CheckoutPage(token));
      expect(find.textContaining('No payment method is available right now.'), findsOneWidget);
      expect(screen.tester.widget<AppButton>(find.byType(AppButton).last).onTap, isNull);
      await screen.tap(find.text('Contact support'));
      expect(screen.routes.visited, const [AppDestination.support()]);
    });

    testScreen('after the price lock: the same service is started again', (screen) async {
      await _customer(screen, {...griffinCheckout, 'status': 'expired', 'quantity': 2});
      await screen.show(const CheckoutPage(token));
      expect(find.text('This checkout has expired'), findsOneWidget);
      await screen.tap(find.text('Start again'));
      await screen.pass(1000);
      final form = screen.tester.widget<CheckoutFormPage>(find.byType(CheckoutFormPage));
      expect((form.slug, form.quantity), (slug, 2));
      expect(find.byType(CheckoutPage), findsNothing);
    });

    testScreen('for a merchant, who gets the order form', (screen) async {
      screen
        ..shop()
        ..api.reply('GET', session, griffinCheckout);
      await screen.signIn(AccountFamily.client);
      await screen.show(const CheckoutPage(token));
      await screen.tap(find.text('Order at your price'));
      expect(screen.routes.ordersAgain, [(serviceId: 12, imei: null, quantity: 1)]);
    });

    testScreen('for a checkout that does not exist', (screen) async {
      screen
        ..shop()
        ..api.problem('GET', session, 404, 'NOT_FOUND');
      await screen.customer();
      await screen.show(const CheckoutPage(token));
      await screen.tap(find.text('Browse services'));
      expect(screen.routes.replaced, const [AppDestination.services()]);
    });

    testScreen('until it could be read', (screen) async {
      screen
        ..shop()
        ..api.problem('GET', session, 500, 'INTERNAL');
      await screen.customer();
      await screen.show(const CheckoutPage(token));
      expect(find.text('This did not work'), findsOneWidget);
      screen.api.reply('GET', session, griffinCheckout);
      await screen.tap(find.text('Try again'));
      await screen.settle();
      expect(_pay, findsOneWidget);
    });
  });

  testScreen('a paid checkout leads straight to its order, and the token is never shown', (screen) async {
    await _customer(screen, {...griffinCheckout, 'status': 'paid', 'trackingToken': orderToken});
    await screen.show(const CheckoutPage(token));
    expect(screen.routes.placedOrders.single.order.token, orderToken);
    expect(screen.routes.placedOrders.single.from, isNull);
    expect(find.textContaining(token), findsNothing);
    expect(find.textContaining(orderToken), findsNothing);
  });
}

final _pay = find.text(r'Pay $43.30');

Finder _row(String title) => find.byWidgetPredicate((widget) => widget is RadioRow && widget.title == title);

Finder _agree(String words) =>
    find.byWidgetPredicate((widget) => widget is CheckRow && widget.sentence.toPlainText().startsWith(words));

/// Taps the box itself: the middle of a sentence is the link in it.
Future<void> _tick(LiveScreen screen, String words) async {
  await screen.tester.ensureVisible(_agree(words));
  await screen.pass();
  await screen.tester.tapAt(screen.tester.getTopLeft(_agree(words)) + const Offset(28, 24));
  await screen.pass();
}

/// Whether the checkbox of this sentence has the focus.
bool _focused(LiveScreen screen, String words) => find
    .ancestor(of: find.byWidget(FocusManager.instance.primaryFocus!.context!.widget), matching: _agree(words))
    .evaluate()
    .isNotEmpty;
