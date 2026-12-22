import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/device/app_lock.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_page.dart';
import 'package:imei_hub/features/checkout/presentation/order_form_page.dart';
import 'package:imei_hub/features/checkout/presentation/payment_wait_page.dart';
import 'package:imei_hub/features/checkout/presentation/placed_page.dart';
import 'package:imei_hub/features/invoices/presentation/invoices_page.dart';
import 'package:imei_hub/features/orders/presentation/merchant_order_page.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/session/presentation/welcome_page.dart';

import 'buy/merchant_answers.dart';
import 'support/pump.dart';
import 'support/whole_app.dart';

/// Ways through several screens, with the real root and router of the app.
void main() {
  setUpAll(loadAppFont);

  final purchase = {walletRoute: walletAnswer(), serviceRoute: serviceAnswer(), orderRoute: orderAnswer()};
  wholeAppTest('a merchant orders again, pays, and back leads to the tabs and not into the form', (app) async {
    app.api.on('POST', ordersRoute, placedAnswer);
    await app.open(family: AccountFamily.client);
    app.router.orderAgain(serviceId, imei: imei);
    await app.pass();
    await app.tap(find.text('Continue to payment'));
    // A tap in the first moment of the review would count as the second one of a double tap.
    await app.pass();
    await app.tap(find.text(r'Pay $0.47'));
    await app.pass(1500);
    expect(app.api.sent('POST', ordersRoute), hasLength(1));
    expect(find.byType(PlacedPage), findsOneWidget);
    expect(find.byType(OrderFormPage, skipOffstage: false), findsNothing);
    await app.tap(find.text('Follow the order'));
    expect(find.byType(MerchantOrderPage), findsOneWidget);
    while (find.byType(AppNavigationBar).evaluate().isEmpty) {
      await app.back();
    }
    expect(find.byType(PlacedPage, skipOffstage: false), findsNothing);
  }, answers: purchase);

  wholeAppTest('coming back from the payment page takes the place of the open checkout', (app) async {
    await app.browse();
    await app.go(const AppDestination.checkoutSession('checkout-token'));
    expect(find.byType(CheckoutPage), findsOneWidget);
    await app.go(const AppDestination.checkoutReturn('checkout-token'));
    expect(find.byType(PaymentWaitPage), findsOneWidget);
    expect(find.byType(CheckoutPage, skipOffstage: false), findsNothing);
    await app.back();
    expect(find.byType(AppNavigationBar), findsOneWidget);
  });

  wholeAppTest('a sign-in that took too long says so, whatever page led to it', (app) async {
    await app.open();
    app.session.pending(SignInStep.code);
    await app.pass();
    app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
    await app.pass(300);
    expect(find.text('Your sign-in expired. Start again.'), findsOneWidget);
    expect(find.byType(WelcomePage), findsOneWidget);
  });

  wholeAppTest('a session that ended says so and leaves its pages', (app) async {
    await app.open(family: AccountFamily.client);
    await app.go(const AppDestination.invoices());
    app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
    await app.pass();
    expect(find.text('You were signed out. Sign in again to continue.'), findsOneWidget);
    expect(find.byType(InvoicesPage), findsNothing);
  });

  wholeAppTest('locked, back leaves the app, and unlocked the page is where it was', (app) async {
    final calls = <String>[];
    app.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(
      () => app.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await app.app.jsonStore.write('phone_settings', const {
      'unlock': true,
      'confirmPayments': false,
      'hideBalance': false,
    });
    await app.open(family: AccountFamily.client);
    await app.go(const AppDestination.invoices());
    expect(app.container.read(appLockProvider), LockState.open);

    app.owner.answer = OwnerAnswer.dismissed;
    final activity = app.container.read(appActiveProvider.notifier)..report(active: false);
    app.now = app.now.add(const Duration(minutes: 5));
    activity.report(active: true);
    await app.pass();
    expect(find.byType(LockPage), findsOneWidget);
    await app.back();
    expect(calls, contains('SystemNavigator.pop'));

    app.owner.answer = OwnerAnswer.confirmed;
    await app.tap(find.text('Unlock'));
    expect(find.byType(LockPage), findsNothing);
    expect(find.byType(InvoicesPage), findsOneWidget);
  });
}
