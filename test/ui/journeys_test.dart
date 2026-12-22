import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide LockState;
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/device/app_lock.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/launch/launch_page.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/account/presentation/account_page.dart';
import 'package:imei_hub/features/account/presentation/profile_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_page.dart';
import 'package:imei_hub/features/catalog/presentation/service_page.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_form_page.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_page.dart';
import 'package:imei_hub/features/checkout/presentation/order_form_page.dart';
import 'package:imei_hub/features/checkout/presentation/payment_wait_page.dart';
import 'package:imei_hub/features/checkout/presentation/placed_page.dart';
import 'package:imei_hub/features/invoices/presentation/invoices_page.dart';
import 'package:imei_hub/features/notifications/application/unread_count_controller.dart';
import 'package:imei_hub/features/orders/presentation/merchant_order_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/session/presentation/welcome_page.dart';

import '../support/fake_api.dart';
import 'buy/checkout_helpers.dart' as shop;
import 'buy/merchant_answers.dart';
import 'support/pump.dart';
import 'support/whole_app.dart';

/// The app is on for the fingerprint, as the settings of the phone keep it.
Future<void> _asksToUnlock(WholeApp app) =>
    app.app.jsonStore.write('phone_settings', const {'unlock': true, 'confirmPayments': false, 'hideBalance': false});

/// Leaves the app for five minutes and comes back to the lock page, where the fingerprint is dismissed.
Future<void> _comeBackLocked(WholeApp app) async {
  app.owner.answer = OwnerAnswer.dismissed;
  final activity = app.container.read(appActiveProvider.notifier)..report(active: false);
  app.now = app.now.add(const Duration(minutes: 5));
  activity.report(active: true);
  await app.pass();
  expect(find.byType(LockPage), findsOneWidget);
}

Future<void> _unlock(WholeApp app) {
  app.owner.answer = OwnerAnswer.confirmed;
  return app.tap(find.text('Unlock'));
}

/// The session of the last time is stored, but the account cannot be read.
Future<void> _openUnreachable(WholeApp app, AccountFamily family) async {
  await app.open();
  app.api.on('GET', _me(family), (_) => FakeReply.unreachable());
  await app.tester.runAsync(() async {
    await app.app.storeSession(family);
    await app.session.restore();
  });
  await app.pass();
}

String _me(AccountFamily family) => family.isMerchant ? '/client/auth/me' : '/store/v1/me';

/// The farthest a bell on screen swings while [app] goes on for a second.
Future<double> _swingOf(WholeApp app) async {
  final bells = find.descendant(of: find.byType(Swing), matching: find.byType(Transform));
  var farthest = 0.0;
  for (var i = 0; i < 20; i++) {
    await app.pass(50);
    for (final bell in app.tester.widgetList<Transform>(bells)) {
      farthest = max(farthest, bell.transform.entry(1, 0).abs());
    }
  }
  return farthest;
}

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

  group('a customer who has filled in the form', () {
    final checkout = shop.agreed(shop.openJson());
    final answers = {
      shop.serviceRoute: shop.gsxService,
      shop.session: {...checkout, 'balancePayable': true},
      '/store/v1/config': shop.configJson(),
    };
    final next = find.text('Continue to payment');

    /// Goes from the service over its form to the checkout.
    Future<void> toCheckout(WholeApp app) async {
      app.api.reply('POST', shop.sessions, shop.openJson(), status: 201);
      await app.open(family: AccountFamily.store);
      await app.go(const AppDestination.service(shop.slug));
      await app.tap(find.text('Order now'));
      await app.tester.enterText(find.byType(EditableText).first, imei);
      await app.tap(next);
      await app.pass();
      expect(find.byType(CheckoutPage), findsOneWidget);
    }

    void onlyTheForm() {
      expect(find.byType(CheckoutPage, skipOffstage: false), findsNothing);
      expect(find.byType(CheckoutFormPage), findsOneWidget);
      expect(find.text('This IMEI is valid.'), findsOneWidget);
    }

    void neitherPage() {
      expect(find.byType(CheckoutPage, skipOffstage: false), findsNothing);
      expect(find.byType(CheckoutFormPage, skipOffstage: false), findsNothing);
    }

    wholeAppTest('goes back to it from the checkout, on again, and leaves both once it is paid', (app) async {
      await toCheckout(app);
      await app.back();
      onlyTheForm();
      await app.tap(next);
      await app.pass();
      expect(app.api.sent('POST', shop.sessions), hasLength(2));
      app.api.reply('POST', shop.balanceRoute, shop.balanceAnswer, status: 201);
      await app.tap(find.textContaining('Pay '));
      await app.pass(1500);
      expect(find.byType(PlacedPage), findsOneWidget);
      neitherPage();
    }, answers: answers);

    wholeAppTest('is not led back to it once a payment page was opened', (app) async {
      await toCheckout(app);
      app.api.reply('POST', shop.payRoute, shop.payAnswer, status: 201);
      await app.tap(find.textContaining('Pay '));
      expect(find.text('Confirming your payment'), findsOneWidget);
      await app.back();
      expect(find.byType(CheckoutPage), findsOneWidget);
      await app.back();
      neitherPage();
      expect(find.byType(ServicePage), findsOneWidget);
    }, answers: {...answers, shop.session: checkout});

    wholeAppTest(
      'finds it again when the price lock has ended',
      (app) async {
        await toCheckout(app);
        await app.tap(find.text('Start again'));
        onlyTheForm();
        app.api.reply('GET', shop.session, checkout);
        await app.tap(next);
        await app.pass();
        expect(find.textContaining('Pay '), findsOneWidget);
      },
      answers: {
        ...answers,
        shop.session: {...checkout, 'status': 'expired'},
      },
    );

    wholeAppTest('and became a merchant meanwhile orders at the own price, with neither page behind', (app) async {
      await toCheckout(app);
      await app.signIn(AccountFamily.client);
      await app.pass();
      await app.tap(find.text('Order at your price'));
      expect(find.byType(OrderFormPage), findsOneWidget);
      neitherPage();
      await app.back();
      expect(find.byType(ServicePage), findsOneWidget);
    }, answers: answers);
  });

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

  wholeAppTest('a sign-in that took too long says so once, whatever page led to it', (app) async {
    await app.open();
    for (final page in [WelcomePage, SignInPage]) {
      if (page == SignInPage) await app.go(const AppDestination.signIn());
      app.session.pending(SignInStep.code);
      await app.pass();
      app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
      await app.pass(300);
      expect(find.byType(page), findsOneWidget);
      expect(find.text('Your sign-in expired. Start again.'), findsOneWidget, reason: '$page');
      expect(find.byType(Notice), findsOneWidget, reason: '$page');
      await app.pass(5000);
      expect(find.byType(Notice), findsNothing, reason: '$page');
    }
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
    await _asksToUnlock(app);
    await app.open(family: AccountFamily.client);
    await app.go(const AppDestination.invoices());
    expect(app.container.read(appLockProvider), LockState.open);

    await _comeBackLocked(app);
    await app.back();
    expect(calls, contains('SystemNavigator.pop'));

    await _unlock(app);
    expect(find.byType(LockPage), findsNothing);
    expect(find.byType(InvoicesPage), findsOneWidget);
  });

  wholeAppTest('locked, nothing moves under the lock, and the order goes on where it was', (app) async {
    await _asksToUnlock(app);
    await app.open(family: AccountFamily.client);
    await app.go(const AppDestination.order('2481'));
    await app.pass(3000);
    expect(app.tester.hasRunningAnimations, isTrue, reason: 'the ring of a running order');

    await _comeBackLocked(app);
    await app.pass(3000);
    expect(app.tester.hasRunningAnimations, isFalse);
    app.owner.answer = OwnerAnswer.locked;
    await app.tap(find.text('Unlock'));
    expect(find.textContaining('Too many tries'), findsOneWidget, reason: 'the lock page itself goes on');

    await _unlock(app);
    expect(find.byType(LockPage), findsNothing);
    expect(find.byType(MerchantOrderPage), findsOneWidget);
    expect(app.tester.hasRunningAnimations, isTrue);
  }, answers: {orderRoute: orderAnswer(status: 'processing')});

  wholeAppTest('locked at the start, the tabs are there with their content as soon as it opens', (app) async {
    await _asksToUnlock(app);
    app.owner.answer = OwnerAnswer.dismissed;
    // The session of the last time.
    app.container.read(sessionControllerProvider);
    await app.tester.pump();
    await app.tester.runAsync(() => app.app.signIn(AccountFamily.client));
    await app.open();
    await app.pass(2000);
    expect(find.byType(LockPage), findsOneWidget);

    app.owner.answer = OwnerAnswer.confirmed;
    await app.tester.tap(find.text('Unlock'));
    await app.tester.runAsync(pumpEventQueue);
    for (var i = 0; i < 3; i++) {
      await app.tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.byType(LaunchPage), findsNothing);
    expect(find.text('Available balance'), findsWidgets);
  });

  wholeAppTest(
    'the bell swings once for each piece of news, whichever tab it is told on',
    (app) async {
      var unread = 3;
      app.api.on('GET', '/store/v1/me/notifications/unread-count', (_) => FakeReply(200, {'unread': unread}));
      Future<void> grow() {
        unread += 2;
        return app.tester.runAsync(app.container.read(unreadCountProvider.notifier).refresh);
      }

      const tabs = [AppDestination.home(), AppDestination.services(), AppDestination.orders(), AppDestination.wallet()];
      await app.open();
      await app.tester.runAsync(() => app.app.signIn(AccountFamily.store));
      expect(await _swingOf(app), 0, reason: 'the first number is no news');
      expect(find.bySemanticsLabel('Notifications, 3 unread'), findsOneWidget);
      for (final tab in tabs) {
        await app.go(tab);
      }

      await grow();
      expect(await _swingOf(app), greaterThan(0.1), reason: 'on the open tab');
      for (final tab in tabs) {
        app.router.to(tab);
        expect(await _swingOf(app), 0, reason: '$tab opens with news that was told');
        expect(find.bySemanticsLabel('Notifications, 5 unread'), findsOneWidget);
      }
      await grow();
      expect(await _swingOf(app), greaterThan(0.1));
    },
    answers: {
      '/store/v1/me/notifications/unread-count': {'unread': 3},
    },
  );

  for (final family in AccountFamily.values) {
    wholeAppTest('a ${family.name} account that cannot be read is nowhere taken for a visitor', (app) async {
      await _openUnreachable(app, family);
      await app.tap(find.text('Browse services'));
      const reason = 'Could not reach the server. Check your connection and try again.';
      for (final place in const [
        AppDestination.home(),
        AppDestination.wallet(),
        AppDestination.support(),
        AppDestination.notifications(),
        AppDestination.settings(),
      ]) {
        await app.go(place);
        expect(find.text(reason), findsOneWidget, reason: '$place');
        expect(find.text('Try again'), findsOneWidget, reason: '$place');
        expect(find.text('Sign in'), findsNothing, reason: '$place');
        expect(find.text('Create account'), findsNothing, reason: '$place');
        expect(find.byType(SignInPage), findsNothing, reason: '$place');
      }
      expect(find.byType(AccountPage), findsOneWidget);

      // The connection is back: nothing opens that was asked for long ago.
      app.api.example('GET', _me(family));
      await app.tap(find.text('Try again'));
      expect(app.container.read(sessionControllerProvider), isA<SignedIn>());
      expect(find.byType(AccountPage), findsOneWidget);
      expect(find.byType(ProfilePage), findsNothing);
    });
  }

  wholeAppTest('without a connection "Try again" is busy and says so again on Home, Wallet and Support', (app) async {
    await _openUnreachable(app, AccountFamily.client);
    await app.tap(find.text('Browse services'));
    for (final place in const [AppDestination.home(), AppDestination.wallet()]) {
      await app.go(place);
      final answer = Completer<FakeReply>();
      app.api.on('GET', _me(AccountFamily.client), (_) => answer.future);
      await app.tester.tap(find.text('Try again'));
      await app.pass();
      expect(find.bySemanticsLabel('Try again, in progress'), findsOneWidget);
      answer.complete(FakeReply.unreachable());
      await app.pass();
      expect(find.bySemanticsLabel('Try again, in progress'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
    }
    await app.go(const AppDestination.support());
    expect(find.text('What happened?'), findsOneWidget, reason: 'whoever cannot reach the account can still write');
    await app.tap(find.text('Try again'));
    expect(find.byType(Notice), findsOneWidget);
  });
}
