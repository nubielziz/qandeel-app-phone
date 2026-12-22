import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/keypad.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/wallet/presentation/add_funds_page.dart';

import '../../support/fake_api.dart';
import '../../unit/features/invoices/samples.dart' as invoices;
import '../../unit/features/wallet/samples.dart' as wallet;
import '../support/live.dart';
import '../support/pump.dart';
import 'add_funds_samples.dart';

void main() {
  setUpAll(loadAppFont);

  /// [instead] is the method on the card, once there is one.
  Future<void> choose(LiveScreen screen, String method, {String instead = 'Payment method'}) async {
    await screen.tap(find.text(instead));
    await screen.tap(find.text(method).last);
  }

  /// The head may be closed where the page is longer than the phone.
  Future<void> quick(LiveScreen screen, String amount) async {
    await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
    await screen.pass();
    await screen.tester.tap(find.widgetWithText(Pressable, amount));
    await screen.pass();
  }

  screenPictures(
    'money_add_funds',
    prepare: (screen) => merchantWith(screen, designMethods),
    page: AddFundsPage.new,
    after: (screen) async {
      await choose(screen, 'InstaPay');
      await quick(screen, r'$50');
    },
  );

  screenPictures(
    'money_add_funds_start',
    prepare: (screen) => customerWith(screen, designMethods),
    page: AddFundsPage.new,
  );

  screenPictures(
    'money_add_funds_methods',
    prepare: (screen) =>
        customerWith(screen, designMethods, walletJson: wallet.walletJson(frozenAt: '2026-11-08T10:00:00.000Z')),
    page: AddFundsPage.new,
    after: (screen) async {
      await choose(screen, 'InstaPay');
      await screen.tap(find.text('InstaPay'));
    },
  );

  screenPictures(
    'money_add_funds_refused',
    prepare: (screen) => customerWith(screen, designMethods),
    page: AddFundsPage.new,
    after: (screen) async {
      screen.api.problem(
        'POST',
        wallet.topUpsRoute,
        422,
        'VALIDATION_FAILED',
        errors: [(field: 'amount', code: 'max_balance'), (field: 'gatewayId', code: 'unavailable')],
      );
      await choose(screen, 'Vodafone Cash');
      await quick(screen, r'$250');
      await screen.tap(find.text('Continue'));
    },
  );

  screenPictures(
    'money_add_funds_conflict',
    prepare: (screen) => merchantWith(screen, [designMethods.first]),
    page: AddFundsPage.new,
    after: (screen) async {
      screen.api.problem('POST', invoices.invoicesRoute, 409, 'CONFLICT');
      await quick(screen, r'$100');
      await screen.tap(find.text('Continue'));
    },
  );

  screenPictures(
    'money_add_funds_loading',
    prepare: (screen) async {
      screen.api.on('GET', invoices.methodsRoute, (_) => Completer<FakeReply>().future);
      await screen.signIn(AccountFamily.client);
    },
    page: AddFundsPage.new,
  );

  screenPictures(
    'money_add_funds_limit',
    prepare: (screen) =>
        customerWith(screen, designMethods, walletJson: wallet.walletJson(limits: {'topUpsLeftToday': 0})),
    page: AddFundsPage.new,
  );

  Finder key(String sign) => find.descendant(
    of: find.byType(Keypad, skipOffstage: false),
    matching: find.text(sign, skipOffstage: false),
    skipOffstage: false,
  );

  Future<void> press(LiveScreen screen, String signs) async {
    for (final sign in signs.split('')) {
      await screen.tester.tap(sign == '<' ? find.bySemanticsLabel('Delete') : key(sign));
      await screen.tester.pump();
    }
    await screen.pass();
  }

  Finder amount(String text) => find.bySemanticsLabel('Amount, $text');

  Matcher bodyWith(Object? amount, int method) =>
      isA<SentRequest>().having((sent) => sent.body, 'body', {'gatewayId': method, 'amount': amount});

  testScreen('the keys write an amount with at most six digits and two decimals', (screen) async {
    await merchantWith(screen, designMethods);
    await screen.show(const AddFundsPage());
    expect(amount(r'$0'), findsOneWidget);

    await press(screen, '0012.555');
    expect(amount(r'$12.55'), findsOneWidget);
    await press(screen, '<<<<.');
    expect(amount(r'$1.'), findsOneWidget);
    await press(screen, '<<.5');
    expect(amount(r'$0.5'), findsOneWidget);
    await press(screen, '<<<1234567');
    expect(amount(r'$123,456'), findsOneWidget);
    await press(screen, '<<<<<<<');
    expect(amount(r'$0'), findsOneWidget);
  });

  testScreen('a hardware keyboard writes the amount as well', (screen) async {
    await merchantWith(screen, designMethods);
    await screen.show(const AddFundsPage());
    for (final key in [
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.period,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.backspace,
    ]) {
      await screen.tester.sendKeyEvent(key);
    }
    await screen.pass();
    expect(amount(r'$5.2'), findsOneWidget);
  });

  testScreen('a merchant gets an invoice to pay, in place of the form', (screen) async {
    await merchantWith(screen, designMethods);
    screen.api.reply('POST', invoices.invoicesRoute, invoices.createdJson());
    await screen.show(const AddFundsPage());

    await choose(screen, 'Vodafone Cash');
    await press(screen, '120.00');
    expect(find.textContaining(r'$1.20', findRichText: true), findsOneWidget);
    expect(find.textContaining(r'$118.80', findRichText: true), findsOneWidget);
    await screen.tap(find.text('Continue'));

    expect(screen.api.sent('POST', invoices.invoicesRoute).single, bodyWith('120.0000', 2));
    expect(screen.routes.replaced, const [AppDestination.invoice(312)]);
    expect(screen.app.launcher.tabs, isEmpty);
  });

  testScreen('an online payment of a merchant opens its page first', (screen) async {
    await merchantWith(screen, designMethods);
    screen.api.reply('POST', invoices.invoicesRoute, invoices.createdJson(paymentUrl: 'https://pay.example.com/1'));
    await screen.show(const AddFundsPage());

    await choose(screen, 'Binance Pay');
    await quick(screen, r'$100');
    await screen.tap(find.text('Continue'));

    expect(screen.app.launcher.tabs, [Uri.parse('https://pay.example.com/1')]);
    expect(screen.routes.replaced, const [AppDestination.invoice(312)]);
  });

  testScreen('a payment page that does not open is told, and the invoice is shown', (screen) async {
    await merchantWith(screen, designMethods);
    screen.app.launcher.succeeds = false;
    screen.api.reply('POST', invoices.invoicesRoute, invoices.createdJson(paymentUrl: 'https://pay.example.com/1'));
    await screen.show(const AddFundsPage());

    await choose(screen, 'Binance Pay');
    await quick(screen, r'$100');
    await screen.tap(find.text('Continue'));

    expect(find.textContaining('The payment page could not be opened'), findsOneWidget);
    expect(screen.routes.replaced, const [AppDestination.invoice(312)]);
  });

  testScreen('a customer gets a top-up, in place of the form', (screen) async {
    await customerWith(screen, [designMethods.first]);
    screen.api.reply('POST', wallet.topUpsRoute, wallet.topUpJson());
    await screen.show(const AddFundsPage());
    expect(find.text('Change'), findsNothing);

    await quick(screen, r'$50');
    await screen.tap(find.text('Continue'));

    expect(screen.api.sent('POST', wallet.topUpsRoute).single, bodyWith('50.0000', 1));
    expect(screen.routes.replaced, const [AppDestination.topUp(42)]);
  });

  testScreen('an online payment of a customer opens its page first', (screen) async {
    await customerWith(screen, designMethods);
    screen.api
      ..reply('POST', wallet.topUpsRoute, wallet.onlineTopUpJson())
      ..reply('GET', wallet.topUpRoute, wallet.onlineTopUpJson());
    await screen.show(const AddFundsPage());

    await choose(screen, 'Binance Pay');
    await quick(screen, r'$50');
    await screen.tap(find.text('Continue'));

    expect(screen.app.launcher.tabs, [Uri.parse('https://pay.example.com/session/abc')]);
    expect(screen.routes.replaced, const [AppDestination.topUp(42)]);
  });

  testScreen('an amount outside the limits cannot be sent', (screen) async {
    await customerWith(screen, designMethods);
    await screen.show(const AddFundsPage());
    await choose(screen, 'InstaPay');
    const hint = r'Enter an amount from $5 to $500';

    for (final typed in ['4.99', '500.01']) {
      await press(screen, '<<<<<<$typed');
      expect(find.text(hint), findsOneWidget);
      await screen.tap(find.text(hint));
    }
    await press(screen, '<<<<<<500');

    expect(find.text('Continue'), findsOneWidget);
    expect(screen.api.sent('POST', wallet.topUpsRoute), isEmpty);
  });

  testScreen('the round amounts and the limits follow the method and the wallet', (screen) async {
    await customerWith(screen, [
      designMethods.first,
      {...designMethods[1], 'minAmount': '40.0000', 'maxAmount': '0.0000'},
    ], walletJson: wallet.walletJson(limits: {'maxTopUp': '2000.0000', 'room': '700.0000'}));
    await screen.show(const AddFundsPage());

    await choose(screen, 'Vodafone Cash');

    expect(find.text(r'Min $40.00 · Max $2,000.00'), findsOneWidget);
    expect(find.text(r'$25'), findsNothing);
    for (final round in [r'$50', r'$100', r'$250', r'$500']) {
      expect(find.text(round), findsOneWidget);
    }
  });

  testScreen('without a method nothing is sent, and the form says so', (screen) async {
    await merchantWith(screen, designMethods);
    await screen.show(const AddFundsPage());

    await quick(screen, r'$50');
    await screen.tap(find.text('Continue'));
    expect(find.text('Choose a payment method.'), findsOneWidget);
    expect(screen.api.sent('POST', invoices.invoicesRoute), isEmpty);

    await choose(screen, 'InstaPay');
    expect(find.text('Choose a payment method.'), findsNothing);
  });

  testScreen('sends once, and takes no change while it sends', (screen) async {
    await merchantWith(screen, [designMethods.first]);
    final answer = Completer<void>();
    screen.api.on('POST', invoices.invoicesRoute, (_) async {
      await answer.future;
      return FakeReply(201, invoices.createdJson());
    });
    await screen.show(const AddFundsPage());
    await quick(screen, r'$50');

    final send = find.byType(AppButton);
    await screen.tap(send);
    await screen.tap(send);
    await press(screen, '9');
    await quick(screen, r'$100');
    expect(amount(r'$50'), findsOneWidget);
    expect(screen.api.sent('POST', invoices.invoicesRoute), hasLength(1));

    answer.complete();
    await screen.pass();
    await screen.tap(send);
    expect(screen.api.sent('POST', invoices.invoicesRoute), hasLength(1));
    expect(screen.routes.visited, hasLength(1));
  });

  testScreen('an answer under another page leads on once the form is seen again', (screen) async {
    await merchantWith(screen, [designMethods.first]);
    final answer = Completer<FakeReply>();
    screen.api.on('POST', invoices.invoicesRoute, (_) => answer.future);
    await screen.show(const AddFundsPage());
    await quick(screen, r'$50');
    await screen.tap(find.byType(AppButton));
    await screen.cover();
    answer.complete(FakeReply(201, invoices.createdJson()));
    await screen.settle();
    expect(screen.coveringPage, findsOneWidget);
    expect(screen.routes.visited, isEmpty);

    await screen.back();
    expect(screen.routes.replaced, const [AppDestination.invoice(312)]);
  });

  testScreen('a refused amount says why until it is changed', (screen) async {
    await customerWith(screen, [designMethods.first]);
    screen.api.problem(
      'POST',
      wallet.topUpsRoute,
      422,
      'VALIDATION_FAILED',
      errors: [(field: 'amount', code: 'daily_amount')],
    );
    await screen.show(const AddFundsPage());
    await quick(screen, r'$100');
    await screen.tap(find.text('Continue'));
    expect(find.textContaining('24 hours'), findsOneWidget);
    expect(screen.routes.visited, isEmpty);

    await press(screen, '<');

    expect(find.textContaining('24 hours'), findsNothing);
    expect(amount(r'$10'), findsOneWidget);
  });

  testScreen('what was refused stays marked until that part is changed', (screen) async {
    await customerWith(screen, designMethods);
    screen.api.problem(
      'POST',
      wallet.topUpsRoute,
      422,
      'VALIDATION_FAILED',
      errors: [(field: 'amount', code: 'daily_amount'), (field: 'gatewayId', code: 'unavailable')],
    );
    await screen.show(const AddFundsPage());
    final (amountRefused, methodRefused) = (
      find.textContaining('24 hours'),
      find.textContaining('This payment method is not available'),
    );

    await choose(screen, 'InstaPay');
    await quick(screen, r'$100');
    await screen.tap(find.text('Continue'));
    expect(amountRefused, findsOneWidget);
    expect(methodRefused, findsOneWidget);

    await press(screen, '<');
    expect(amountRefused, findsNothing);
    expect(methodRefused, findsOneWidget);

    await choose(screen, 'Vodafone Cash', instead: 'InstaPay');
    expect(methodRefused, findsNothing);

    await screen.tap(find.text('Continue'));
    expect(amountRefused, findsOneWidget);
    // The limits of the amount follow the method.
    await choose(screen, 'InstaPay', instead: 'Vodafone Cash');
    expect(amountRefused, findsNothing);
    expect(methodRefused, findsNothing);
  });

  testScreen('a refusal is felt once, and its number follows the wallet', (screen) async {
    final felt = <Object?>[];
    final channel = screen.tester.binding.defaultBinaryMessenger;
    channel.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
      return null;
    });
    addTearDown(() => channel.setMockMethodCallHandler(SystemChannels.platform, null));
    await customerWith(screen, [designMethods.first]);
    screen.api.problem(
      'POST',
      wallet.topUpsRoute,
      422,
      'VALIDATION_FAILED',
      errors: [(field: 'amount', code: 'max_balance')],
    );
    await screen.show(const AddFundsPage());
    await quick(screen, r'$100');
    final read = Completer<void>();
    screen.api.on('GET', wallet.walletRoute, (_) async {
      await read.future;
      return FakeReply(200, wallet.walletJson(limits: {'room': '60.0000'}));
    });
    await screen.tap(find.text('Continue'));
    expect(find.textContaining(r'You can add up to $950.00 more'), findsOneWidget);

    read.complete();
    await screen.pass();

    expect(find.textContaining(r'You can add up to $60.00 more'), findsOneWidget);
    expect(felt, ['HapticFeedbackType.errorNotification']);
  });

  testScreen(
    'a refused amount comes back into view on a small phone, and the keys stay under the finger',
    (screen) async {
      await customerWith(screen, [designMethods.first]);
      screen.api.problem(
        'POST',
        wallet.topUpsRoute,
        422,
        'VALIDATION_FAILED',
        errors: [(field: 'amount', code: 'daily_amount'), (field: 'gatewayId', code: 'unavailable')],
      );
      await screen.show(const AddFundsPage());
      await screen.tap(key('5'));
      await screen.tap(key('0'));
      expect(find.text(r'$25').hitTestable(), findsNothing);
      expect(amount(r'$50').hitTestable(), findsOneWidget);

      await screen.tap(find.text('Continue'));
      await screen.settle();

      expect(find.textContaining('24 hours').hitTestable(), findsOneWidget);

      await screen.tester.ensureVisible(key('0'));
      await screen.tester.pump();
      await screen.tester.tap(key('0'));
      await screen.settle();
      expect(amount(r'$500'), findsOneWidget);
      expect(find.textContaining('This payment method is not available', skipOffstage: false), findsOneWidget);
      expect(key('0').hitTestable(), findsOneWidget);
    },
    size: smallPhone,
    text: 2,
  );

  testScreen('too many unpaid invoices lead to them, and the next try can work', (screen) async {
    await merchantWith(screen, [designMethods.first]);
    screen.api
      ..problem('POST', invoices.invoicesRoute, 409, 'CONFLICT')
      ..reply('POST', invoices.invoicesRoute, invoices.createdJson());
    await screen.show(const AddFundsPage());
    await quick(screen, r'$50');
    await screen.tap(find.text('Continue'));

    await screen.tap(find.text('Open your invoices'));
    expect(screen.routes.visited, const [AppDestination.invoices()]);
    expect(screen.routes.replaced, isEmpty);

    await screen.tap(find.text('Continue'));
    expect(find.text('Open your invoices'), findsNothing);
    expect(screen.routes.visited.last, const AppDestination.invoice(312));
  });

  testScreen(
    'every key can be reached beside a long refusal in a large text',
    (screen) async {
      await merchantWith(screen, [designMethods.first]);
      screen.api.problem('POST', invoices.invoicesRoute, 409, 'CONFLICT');
      await screen.show(const AddFundsPage());
      await quick(screen, r'$50');
      await screen.tap(find.text('Continue'));

      await screen.tap(key('0'));

      await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
      await screen.pass();
      expect(amount(r'$500').hitTestable(), findsOneWidget);
    },
    size: smallPhone,
    text: 2,
  );

  testScreen('too many unpaid top-ups lead to the wallet', (screen) async {
    await customerWith(screen, [designMethods.first]);
    screen.api.problem('POST', wallet.topUpsRoute, 409, 'CONFLICT');
    await screen.show(const AddFundsPage());
    await quick(screen, r'$50');
    await screen.tap(find.text('Continue'));

    await screen.tap(find.text('Open wallet'));

    expect(screen.routes.visited, const [AppDestination.wallet()]);
  });

  testScreen('a lost connection keeps what was typed, and the same payment is asked for again', (screen) async {
    await merchantWith(screen, [designMethods.first]);
    screen.api
      ..on('POST', invoices.invoicesRoute, (_) => FakeReply.unreachable())
      ..reply('POST', invoices.invoicesRoute, invoices.createdJson());
    await screen.show(const AddFundsPage());
    await quick(screen, r'$50');
    await screen.tap(find.text('Continue'));
    expect(find.textContaining('We could not confirm your invoice, so it may have been created.'), findsOneWidget);
    expect(amount(r'$50'), findsOneWidget);
    // The list tells whether it was created.
    await screen.tap(find.text('Open your invoices'));
    expect(screen.routes.visited, const [AppDestination.invoices()]);

    await screen.tap(find.text('Continue'));

    final sent = screen.api.sent('POST', invoices.invoicesRoute);
    expect(sent, hasLength(2));
    expect({for (final request in sent) request.headers['idempotency-key']}, hasLength(1));
    expect(screen.routes.replaced, const [AppDestination.invoice(312)]);
  });

  for (final (family, route, sentence, way, destination) in [
    (
      AccountFamily.client,
      invoices.invoicesRoute,
      'Your last invoice was created after all, so nothing was created now.',
      'Open your invoices',
      const AppDestination.invoices(),
    ),
    (
      AccountFamily.store,
      wallet.topUpsRoute,
      'Your last top-up was created after all, so nothing was created now.',
      'Open wallet',
      const AppDestination.wallet(),
    ),
  ]) {
    testScreen('one of another amount that was created after all is told to a ${family.name} before one more', (
      screen,
    ) async {
      final merchant = family == AccountFamily.client;
      await (merchant ? merchantWith(screen, [designMethods.first]) : customerWith(screen, [designMethods.first]));
      screen.api
        ..on('POST', route, (_) => FakeReply.unreachable())
        ..problem('POST', route, 409, 'IDEMPOTENCY_KEY_REUSED')
        ..reply('POST', route, merchant ? invoices.createdJson() : wallet.topUpJson());
      await screen.show(const AddFundsPage());
      await quick(screen, r'$50');
      await screen.tap(find.text('Continue'));
      await quick(screen, r'$100');

      // One tap too many would create the one that nobody wants any more.
      final button = screen.tester.getCenter(find.text('Continue'));
      for (final gap in [0, 250, 250, 250]) {
        await screen.pass(gap);
        await screen.tester.tapAt(button);
        await screen.tester.pump();
      }
      await screen.pass();
      expect(find.textContaining(sentence), findsOneWidget);
      expect(screen.api.sent('POST', route), hasLength(2));
      expect(screen.routes.visited, isEmpty);
      await screen.tap(find.text(way));
      expect(screen.routes.visited, [destination]);

      await screen.tap(find.text('Continue'));
      final sent = screen.api.sent('POST', route);
      expect(sent, hasLength(3));
      expect(sent[1].headers['idempotency-key'], sent[0].headers['idempotency-key']);
      expect(sent[2].headers['idempotency-key'], isNot(sent[0].headers['idempotency-key']));
      expect(screen.routes.replaced, hasLength(1));
    });
  }

  testScreen('a form that is opened again after a lost answer asks for the same invoice', (screen) async {
    await merchantWith(screen, [designMethods.first]);
    screen.api
      ..on('POST', invoices.invoicesRoute, (_) => FakeReply.unreachable())
      ..reply('POST', invoices.invoicesRoute, invoices.createdJson());
    for (var form = 0; form < 2; form++) {
      await screen.show(const AddFundsPage());
      await quick(screen, r'$50');
      await screen.tap(find.text('Continue'));
      await screen.show(const SizedBox());
    }
    final sent = screen.api.sent('POST', invoices.invoicesRoute);
    expect(sent, hasLength(2));
    expect({for (final request in sent) request.headers['idempotency-key']}, hasLength(1));
    expect(screen.routes.replaced, const [AppDestination.invoice(312)]);
  });

  testScreen('with a balance on hold only a manual method can be chosen', (screen) async {
    await customerWith(screen, designMethods, walletJson: wallet.walletJson(frozenAt: '2026-11-08T10:00:00.000Z'));
    await screen.show(const AddFundsPage());
    expect(find.text('Your balance is on hold'), findsOneWidget);

    await choose(screen, 'Binance Pay');
    expect(find.text('Not available while your balance is on hold'), findsNWidgets(2));

    await screen.tap(find.text('InstaPay'));
    await screen.settle();
    expect(find.text('Not available while your balance is on hold'), findsNothing);
    expect(find.text('Change'), findsOneWidget);
  });

  for (final (what, json, title) in [
    ('a switched off balance', wallet.walletJson(enabled: false), 'Adding funds is paused'),
    ("today's last top-up", wallet.walletJson(limits: {'topUpsLeftToday': 0}), "You have reached today's limit"),
    ('a full balance', wallet.walletJson(limits: {'room': '0.0000'}), 'Your balance is at its limit'),
  ]) {
    testScreen('$what leads back to the wallet', (screen) async {
      await customerWith(screen, designMethods, walletJson: json);
      await screen.show(const AddFundsPage());
      expect(find.text(title), findsOneWidget);
      expect(find.byType(Keypad), findsNothing);

      await screen.tap(find.text('Back to wallet'));

      expect(screen.routes.replaced, const [AppDestination.wallet()]);
    });
  }

  testScreen('without any method there is the way to support', (screen) async {
    await merchantWith(screen, []);
    await screen.show(const AddFundsPage());
    expect(find.text('No payment methods are available'), findsOneWidget);

    await screen.tap(find.text('Contact support'));

    expect(screen.routes.visited, const [AppDestination.support()]);
  });

  testScreen('reads the methods again after a failure', (screen) async {
    var online = false;
    screen.api
      ..example('GET', '/store/v1/config')
      ..on('GET', invoices.methodsRoute, (_) => online ? FakeReply(200, designMethods) : FakeReply.unreachable());
    await screen.signIn(AccountFamily.client);
    await screen.show(const AddFundsPage());
    expect(find.text('You are offline'), findsOneWidget);

    online = true;
    await screen.tap(find.text('Try again'));
    await screen.settle();

    expect(find.byType(Keypad), findsOneWidget);
    expect(find.text('Payment method'), findsOneWidget);
  });

  testScreen('reads the wallet of a customer again after a failure', (screen) async {
    var online = false;
    screen.api
      ..example('GET', '/store/v1/config')
      ..reply('GET', wallet.methodsRoute, designMethods)
      ..on('GET', wallet.walletRoute, (_) => online ? FakeReply(200, wallet.walletJson()) : FakeReply.unreachable());
    await screen.signIn(AccountFamily.store);
    await screen.show(const AddFundsPage());
    expect(find.text('You are offline'), findsOneWidget);

    online = true;
    await screen.tap(find.text('Try again'));
    await screen.settle();

    expect(find.text(r'Min $5.00 · Max $500.00'), findsOneWidget);
    expect(screen.api.sent('GET', wallet.methodsRoute), hasLength(1));
  });

  testScreen('a sign-out in the middle of a payment leads nowhere', (screen) async {
    await merchantWith(screen, designMethods);
    final answer = Completer<void>();
    screen.api.on('POST', invoices.invoicesRoute, (_) async {
      await answer.future;
      return FakeReply(201, invoices.createdJson(paymentUrl: 'https://pay.example.com/1'));
    });
    await screen.show(const AddFundsPage());
    await choose(screen, 'Binance Pay');
    await quick(screen, r'$50');
    await screen.tap(find.text('Continue'));

    await screen.tester.runAsync(() => wallet.signOut(screen.app));
    answer.complete();
    await screen.settle();

    expect(find.byType(Keypad), findsNothing);
    expect(screen.app.launcher.tabs, isEmpty);
    expect(screen.routes.visited, isEmpty);
  });
}
