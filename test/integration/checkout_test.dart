import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_controller.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_state.dart';
import 'package:imei_hub/features/checkout/application/checkout_problem.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_controller.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_state.dart';
import 'package:imei_hub/features/checkout/application/payment_wait_controller.dart';
import 'package:imei_hub/features/checkout/domain/balance_option.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/application/tracked_order_controllers.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/domain/tracked_order.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/wallet/application/statement_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';

import 'support/local_backend.dart';
import 'support/purchase.dart';
import 'support/real_app.dart';

Money _usd(String amount) => Money.parse(amount, accountCurrency);

void main() {
  late final backend = LocalBackend.instance;

  /// A customer with [money] in the store balance, signed in on one phone.
  Future<(RealApp, TestAccount)> customer(String money) async {
    final account = await backend.newAccount();
    await backend.credit(account, money);
    final app = RealApp();
    await app.signIn(account);
    await app.loaded(walletProvider);
    return (app, account);
  }

  OpenCheckoutState stateOf(RealApp app, String token) => app.container.read(openCheckoutProvider(token));

  int payments(RealApp app) => app.network.paths.where((path) => path.endsWith('/balance-payment')).length;

  group('against the local backend', skip: LocalBackend.skip, () {
    test('a customer buys from the balance, follows the order and gets its receipt', () async {
      final (app, account) = await customer('50');
      app
        ..watch(unfinishedCheckoutProvider)
        ..watch(retailOrdersProvider);

      final provider = checkoutFormProvider((slug: imeiService, quantity: null));
      final form = app.hold(provider, provider.notifier);
      final ready = await app.waitFor(provider, (state) => state is FormReady) as FormReady;
      expect((ready.email, ready.emailLocked), (account.email, true));
      expect((ready.asksCountry, ready.isTaxKnown, ready.asksQuantity), (false, true, false));
      final imei = ready.service.fields.firstWhere((field) => field.type == OrderFieldType.imei).key;

      await form.submit();
      expect((app.container.read(provider) as FormReady).errors.keys, ['inputs.$imei']);
      expect(app.network.paths.where((path) => path.endsWith('/checkout-sessions')), isEmpty);

      form.setInput(imei, '4901 5420-3237 518');
      await form.submit();
      final token = (app.container.read(provider) as FormOpened).token;
      expect(app.container.read(unfinishedCheckoutProvider)?.token, token);

      final page = openCheckoutProvider(token);
      final checkout = app.hold(page, page.notifier);
      final open = await app.waitFor(page, (state) => state is CheckoutOpen) as CheckoutOpen;
      final gross = open.checkout.usd.gross;
      expect((gross, open.checkout.display), (ready.estimatedTotal, open.checkout.usd));
      expect(open.checkout.email, isNot(account.email), reason: 'the API masks it');
      expect(
        open.balance,
        isA<BalanceReady>()
            .having((balance) => balance.available, 'available', _usd('50'))
            .having((balance) => balance.total, 'total', gross),
      );
      expect(open.choice, const BalanceChoice());

      await checkout.pay();
      expect((stateOf(app, token) as CheckoutOpen).unticked, open.checkout.consent.requiredPurposes.toSet());
      expect(payments(app), 0);

      await acceptAll(app, token);
      await Future.wait([checkout.pay(), checkout.pay()]);
      expect(payments(app), 1);
      final order = (stateOf(app, token) as CheckoutPaid).checkout.trackingToken!;
      await app.waitFor(walletProvider, (wallet) => wallet.value?.balance == _usd('50') - gross);
      await app.waitFor(unfinishedCheckoutProvider, (kept) => kept == null);

      final row = (await app.waitFor(
        retailOrdersProvider,
        (list) => list.value?.items.isNotEmpty ?? false,
      )).requireValue.items.single;
      expect((row.trackingToken, row.quantity, row.paidIn), (order, 1, null));
      expect((row.totalPrice, row.taxAmount), (gross, open.checkout.usd.tax));
      final line = (await app.loaded(statementProvider)).items.first;
      expect((line.kind, line.amount, line.orderId), ('b2c_payment', -gross, row.id));

      final tracked = trackedOrderProvider(order);
      final placed = (await app.loaded(tracked))!;
      expect((placed.serviceName, placed.result), (row.serviceName, null));
      expect(placed.timeline.map((entry) => entry.type), contains(TimelineType.paid));
      await backend.staff('completeOrder', [row.id, 'CLEAN: no lock found']);
      await app.container.read(tracked.notifier).refresh();
      final done = app.container.read(tracked).requireValue!;
      expect((done.status, done.result?.code), (OrderStatus.completed, 'CLEAN: no lock found'));

      final receipt = app.hold(receiptProvider(order), receiptProvider(order).notifier);
      final file = await receipt.download();
      expect(app.container.read(receiptProvider(order)).failure, isNull);
      expect(String.fromCharCodes(file!.bytes.take(5)), '%PDF-');

      // The address of its page opens it on a phone nobody is signed in on, which keeps it.
      final link = '${backend.environment.shopOrigin}/en/account/orders/$order';
      final visitor = RealApp();
      expect(await visitor.settled(), isA<SignedOut>());
      final destination = visitor.container.read(appLinksProvider).fromPath(link)! as OrderDestination;
      expect((await visitor.loaded(trackedOrderProvider(destination.id)))!.status, OrderStatus.completed);
      await visitor.waitFor(guestOrderListProvider, (list) => list.value?.firstOrNull?.token == order);
    });

    for (final restarted in [false, true]) {
      final how = restarted ? 'opens the app again' : 'presses again';

      test('a customer loses the answer to the payment, $how, and has paid once', () async {
        var (app, _) = await customer('50');
        final token = await openCheckout(app);
        final checkout = await acceptAll(app, token);
        final gross = (stateOf(app, token) as CheckoutOpen).checkout.usd.gross;

        app.network.loseNextAnswer('POST', '/balance-payment');
        await checkout.pay();
        final lost = stateOf(app, token) as CheckoutOpen;
        expect(lost.payment, isA<PaymentIdle>());
        expect(lost.choice, const BalanceChoice());
        expect(lost.problem!.message, failureText(const NetworkFailure()));

        if (restarted) {
          app.container.dispose();
          app = RealApp(secureStore: app.secureStore);
          expect(await app.settled(), isA<SignedIn>());
          final kept = await app.waitFor(unfinishedCheckoutProvider, (kept) => kept != null);
          expect(kept!.token, token);
          await app.waitFor(openCheckoutProvider(token), (state) => state is CheckoutPaid);
          await app.waitFor(unfinishedCheckoutProvider, (kept) => kept == null);
        } else {
          await checkout.pay();
        }
        expect((stateOf(app, token) as CheckoutPaid).checkout.trackingToken, isNotNull);
        final lines = (await app.loaded(statementProvider)).items;
        expect([for (final line in lines) line.amount], [-gross, _usd('50')]);
        expect((await app.loaded(retailOrdersProvider)).items, hasLength(1));
      });
    }

    test(
      'a customer with too little money meets a gateway that fails, then a balance on hold, and pays at last',
      () async {
        final (app, account) = await customer('1');
        final token = await openCheckout(app);
        final checkout = await acceptAll(app, token);
        var open = stateOf(app, token) as CheckoutOpen;
        final gross = open.checkout.usd.gross;
        expect(open.balance, isA<BalanceInsufficient>().having((balance) => balance.available, 'available', _usd('1')));
        final gateway = GatewayChoice(open.checkout.paymentMethods.first.code);
        expect(open.choice, gateway);

        // The gateways of the demo data have no keys, so the provider refuses: nothing is opened and nothing is owed.
        await checkout.pay();
        open = stateOf(app, token) as CheckoutOpen;
        expect(open.problem!.message, contains('you were not charged'));
        expect(open.checkout.consent.complete, isTrue);
        expect(app.launcher.tabs, isEmpty);
        expect(app.container.read(unfinishedCheckoutProvider)!.paymentStarted, isFalse);

        await backend.credit(account, '30');
        await app.container.read(walletProvider.notifier).refresh();
        open = stateOf(app, token) as CheckoutOpen;
        expect(open.balance, isA<BalanceReady>());
        expect(open.choice, gateway);

        checkout.choose(const BalanceChoice());
        await backend.staff('freezeWallet', [account.id]);
        await checkout.pay();
        open = await app.waitFor(
          openCheckoutProvider(token),
          (state) => state is CheckoutOpen && state.balance is BalanceFrozen,
        ) as CheckoutOpen;
        expect(open.problem, isNotNull);
        expect(open.choice, gateway);

        await backend.staff('unfreezeWallet', [account.id]);
        await app.container.read(walletProvider.notifier).refresh();
        checkout.choose(const BalanceChoice());
        await checkout.pay();
        expect(stateOf(app, token), isA<CheckoutPaid>());
        await app.waitFor(walletProvider, (wallet) => wallet.value?.balance == _usd('31') - gross);
      },
    );

    test(
      'a visitor buys without an account only where the build allows it, and an account takes the phone over',
      () async {
        final usual = RealApp();
        final closed = checkoutFormProvider((slug: imeiService, quantity: null));
        expect(await usual.waitFor(closed, (state) => state is! FormLoading), isA<FormSignIn>());

        final settings = LocalBackend.environmentWith({'GUEST_CHECKOUT': 'true'});
        final app = RealApp(environment: settings);
        final token = await openCheckout(app, email: LocalBackend.freshEmail('guest'));
        final checkout = await acceptAll(app, token);
        final open = stateOf(app, token) as CheckoutOpen;
        expect(open.balance, isA<BalanceHidden>());
        expect(open.choice, isA<GatewayChoice>());
        await checkout.pay();
        expect((stateOf(app, token) as CheckoutOpen).problem!.message, contains('you were not charged'));
        app.container.dispose();

        final again = RealApp(secureStore: app.secureStore, environment: settings);
        final kept = await again.waitFor(unfinishedCheckoutProvider, (kept) => kept != null);
        expect((kept!.token, kept.slug, kept.quantity, kept.ownerId), (token, imeiService, 1, null));
        final resumed =
            await again.waitFor(openCheckoutProvider(token), (state) => state is CheckoutOpen) as CheckoutOpen;
        expect(resumed.accepted, resumed.checkout.consent.requiredPurposes.toSet());

        final account = await backend.newAccount();
        await backend.credit(account, '50');
        await again.signIn(account);
        await again.waitFor(unfinishedCheckoutProvider, (kept) => kept == null);
        final foreign = await again.waitFor(
          openCheckoutProvider(token),
          (state) => state is CheckoutOpen && state.restart != null,
        ) as CheckoutOpen;
        expect(foreign.balance, isA<BalanceReopen>());
        expect(foreign.restart, (slug: imeiService, quantity: 1));
        final order = await buyFromBalance(again);
        expect(order.trackingToken, isNotNull);
        expect(await again.container.read(guestOrdersProvider).all(), isEmpty);
      },
    );

    test(
      'an open checkout is paid only by its own customer, and every phone waiting for it hears of the payment',
      () async {
        final (phone, account) = await customer('50');
        final token = await openCheckout(phone);

        final visitor = RealApp();
        expect(await visitor.settled(), isA<SignedOut>());
        final seen =
            await visitor.waitFor(openCheckoutProvider(token), (state) => state is CheckoutOpen) as CheckoutOpen;
        expect(seen.balance, isA<BalanceSignIn>());

        final (other, _) = await customer('50');
        final theirs = await acceptAll(other, token);
        await theirs.pay();
        final refused = await other.waitFor(
          openCheckoutProvider(token),
          (state) => state is CheckoutOpen && state.problem != null && state.restart != null,
        ) as CheckoutOpen;
        expect(refused.problem!.wayOut, CheckoutWayOut.reopen);
        expect(refused.restart, (slug: imeiService, quantity: 1));
        expect((await other.loaded(walletProvider)).balance, _usd('50'));

        final merchant = RealApp();
        await merchant.signIn(await backend.newAccount(isMerchant: true));
        final notHere = await merchant.waitFor(openCheckoutProvider(token), (state) => state is! CheckoutLoading);
        final form = checkoutFormProvider((slug: imeiService, quantity: null));
        final ownForm = await merchant.waitFor(form, (state) => state is! FormLoading) as FormMerchant;
        expect((notHere as CheckoutForMerchant).checkout.service.id, ownForm.serviceId);

        final tablet = RealApp();
        await tablet.signIn(account);
        tablet.watch(openCheckoutProvider(token));
        final waiting = [
          for (final app in [tablet, visitor])
            app.waitFor(paymentWaitProvider(token), (state) => state is! WaitingForPayment),
        ];
        await (await acceptAll(phone, token)).pay();
        final paid = (stateOf(phone, token) as CheckoutPaid).checkout.trackingToken;
        for (final state in await Future.wait(waiting)) {
          expect((state as PaymentReceived).checkout.trackingToken, paid);
        }
        await tablet.waitFor(openCheckoutProvider(token), (state) => state is CheckoutPaid);
        // Only the phone that opened a checkout as a guest keeps the token of its order.
        expect(await visitor.container.read(guestOrdersProvider).all(), isEmpty);
      },
    );

    test('a customer buys several in another currency although the team changes how many are sold', () async {
      const slug = 'verizon-usa-clean-unlock';
      final before = (await backend.staff('storeService', [slug]))! as Map<String, dynamic>;
      Future<void> sell(int min, int max) => backend.staff('ensureQuantityRule', [
        slug,
        {'min': min, 'max': max},
      ]);
      addTearDown(() {
        final rule = before['quantity'] as Map<String, dynamic>;
        return sell(rule['min'] as int, rule['max'] as int);
      });
      await sell(2, 6);

      final (app, _) = await customer('100');
      await app.loaded(currencyProvider);
      await app.container.read(currencyProvider.notifier).choose('GBP');
      final provider = checkoutFormProvider((slug: slug, quantity: 9));
      final form = app.hold(provider, provider.notifier);
      var ready = await app.waitFor(provider, (state) => state is FormReady) as FormReady;
      expect((ready.currency, ready.quantity, ready.quantityChanged, ready.asksQuantity), ('GBP', '2', true, true));
      for (final field in ready.service.fields) {
        if (field.type == OrderFieldType.imei) form.setInput(field.key, testImei);
      }
      form.setQuantity('7');
      await form.submit();
      expect((app.container.read(provider) as FormReady).errors.keys, ['quantity']);

      await sell(2, 4);
      form.setQuantity('6');
      await form.submit();
      ready = app.container.read(provider) as FormReady;
      expect((ready.service.quantity.max, ready.quantity, ready.sending), (4, '6', false));
      expect(ready.errors['quantity'], ready.service.quantity.invalidText);

      form.setQuantity('3');
      ready = await app.waitFor(provider, (state) => state is FormReady && !state.pricing) as FormReady;
      final estimate = ready.estimatedTotal;
      await form.submit();
      final token = (app.container.read(provider) as FormOpened).token;
      final checkout = await acceptAll(app, token);
      final open = stateOf(app, token) as CheckoutOpen;
      expect((open.checkout.quantity, open.checkout.currency, open.checkout.display.gross.currency), (3, 'GBP', 'GBP'));
      expect(open.checkout.usd.gross.currency, 'USD');
      // The estimate multiplies the rounded price of one, the checkout rounds the whole: a cent for each at most.
      expect((open.checkout.display.gross - estimate).units.abs(), lessThanOrEqualTo(3 * Money.scale ~/ 100));
      expect(open.balance.note('GBP'), contains('This order takes'));
      await checkout.pay();
      expect(stateOf(app, token), isA<CheckoutPaid>());
      final row = (await app.waitFor(
        retailOrdersProvider,
        (list) => list.value?.items.isNotEmpty ?? false,
      )).requireValue.items.single;
      // The balance pays in dollars, whatever the checkout showed.
      expect((row.quantity, row.totalPrice, row.paidIn), (3, open.checkout.usd.gross, null));
    });
  });
}
