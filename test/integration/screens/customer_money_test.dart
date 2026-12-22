import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/keypad.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/format/money_format.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/retail_order.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';

import '../support/local_backend.dart';
import '../support/purchase.dart';
import '../support/real_phone.dart';

const _service = AppDestination.service(imeiService);
final Finder _field = find.byType(EditableText).hitTestable();
final _pay = RegExp(r'^Pay \$');

Money _usd(String amount) => Money.parse(amount, accountCurrency);

/// A new customer with [money] in the store balance.
Future<TestAccount> _customer({String? money}) async {
  final account = await LocalBackend.instance.newAccount();
  if (money != null) await LocalBackend.instance.credit(account, money);
  return account;
}

/// The only order of the customer and the balance, as the API has them, past the screens and their controllers.
Future<(RetailOrder, Money)> _booked(RealPhone phone) async {
  final orders = await phone.container.read(ordersRepositoryProvider).retailOrders(const {}, start: 0, limit: 10);
  final wallet = await phone.container.read(walletRepositoryProvider).wallet(AccountFamily.store);
  return (orders.items.single, wallet.balance);
}

/// From the service to the page where it is paid.
Future<void> _openReview(RealPhone phone) async {
  await phone.follow(_service);
  await phone.tap('Order now');
  await phone.type(_field, testImei);
  await phone.tap('Continue to payment');
  await phone.sees('Before you pay');
}

/// Ticks every box, also the one of the offers.
Future<void> _agree(RealPhone phone) async {
  final boxes = find.byType(CheckPicture);
  for (var i = 0; i < boxes.evaluate().length; i++) {
    await phone.tester.ensureVisible(boxes.at(i));
    await phone.look(100);
    await phone.tester.tap(boxes.at(i));
  }
  await phone.look(100);
}

/// From "Add funds" to the page of a new transfer of [amount].
Future<void> _transfer(RealPhone phone, String amount) async {
  await phone.sees(find.byType(Keypad));
  for (final key in amount.split('')) {
    await phone.tester.tap(find.descendant(of: find.byType(Keypad), matching: find.text(key)));
    await phone.look(50);
  }
  final methods = await phone.app.loaded(paymentMethodsProvider);
  await phone.tap('Choose');
  final transfer = methods.firstWhere((method) => method.kind == MethodKind.manual).name;
  await phone.tap(find.text(transfer).hitTestable());
  await phone.tap('Continue');
  await phone.sees('Send the amount');
}

/// Sends a receipt nobody has sent before: the shop refuses the same file twice.
Future<void> _sendReceipt(RealPhone phone) async {
  final bytes = utf8.encode('%PDF-1.4\n% ${LocalBackend.freshEmail()}\n%%EOF\n');
  phone.files.files = [UploadFile(name: 'receipt.pdf', mimeType: 'application/pdf', bytes: bytes)];
  await phone.tap('Choose file');
  await phone.sees('Ready to send');
  await phone.tap('Send receipt');
  await phone.sees('We are checking your receipt');
}

void main() {
  usePhones();
  late final shop = LocalBackend.instance;

  phoneTest('a visitor signs in at a service, taps twice on a slow network and pays once what the page said', (
    phone,
  ) async {
    final account = await _customer(money: '50');
    await phone.tap(RegExp('^Browse'));
    await phone.sees('Home');
    await phone.follow(_service);
    await phone.sees('Sign in to order this service.');
    await phone.signIn(account);
    await phone.sees('Order now');
    phone.app.network.delay = const Duration(milliseconds: 600);
    await phone.tapTwice('Order now');
    await phone.sees(_field);
    await phone.tap('Continue to payment');
    await phone.sees('This field is required.');
    await phone.type(_field, testImei);
    await phone.tapTwice('Continue to payment');
    await phone.sees('Before you pay');
    await phone.tap(_pay);
    await phone.sees('Tick this box to continue.');
    await _agree(phone);
    final review = phone.words;
    await phone.tapTwice(_pay);
    await phone.sees('Order placed');
    phone.app.network.delay = Duration.zero;

    final (order, balance) = await _booked(phone);
    final total = order.totalPrice + order.taxAmount;
    expect(balance, _usd('50') - total);
    expect(review, containsAll([formatMoney(total), 'Pay ${formatMoney(total)}']));
    await phone.follow(const AppDestination.orders());
    await phone.sees(order.serviceName);
    await phone.sees(formatMoney(order.totalPrice));
    await phone.follow(const AppDestination.wallet());
    await phone.sees(formatMoney(balance));
    await phone.sees(RegExp('${RegExp.escape(formatMoney(total))}\$'));
  });

  phoneTest('two quick taps do not answer the page that comes next, and a notice leaves its buttons free', (
    phone,
  ) async {
    await phone.signIn(await _customer(money: '50'));
    await phone.sees('Home');
    const quick = Duration(milliseconds: 300);
    await phone.follow(_service);
    await phone.tapTwice('Order now', between: quick);
    await phone.sees(_field);
    await phone.look();
    expect(phone.words, isNot(contains('This field is required.')));
    await phone.type(_field, testImei);
    await phone.tapTwice('Continue to payment', between: quick);
    await phone.sees('Before you pay');
    await phone.look();
    expect(phone.words, isNot(contains('Tick this box to continue.')));
    await _agree(phone);
    await phone.tapTwice(_pay, between: quick);
    await phone.sees('Order placed');
    await phone.sees('Follow the order');
    for (var i = 0; i < 25; i++) {
      await phone.look(100);
      expect(find.text('Follow the order').hitTestable(), findsOneWidget, reason: '${phone.words}');
    }
    final (order, balance) = await _booked(phone);
    expect(balance, _usd('50') - order.totalPrice - order.taxAmount);
  });

  phoneTest('a balance that is too small is filled by a transfer, and the checkout knows it once staff approve', (
    phone,
  ) async {
    final account = await _customer();
    await phone.signIn(account);
    await phone.sees('Home');
    await _openReview(phone);
    await phone.sees('Your balance is lower than this order.');
    await phone.tap('Add funds');
    await _transfer(phone, '25');
    await _sendReceipt(phone);
    await shop.staff('approveTopUp', [account.id]);
    await phone.pull();
    await phone.sees('Added to your balance');
    await phone.back();
    await phone.sees(RegExp('Available: ${RegExp.escape(formatMoney(_usd('25')))}'));
    await phone.tap('Store balance');
    await _agree(phone);
    await phone.tap(_pay);
    await phone.sees('Order placed');
    final (order, balance) = await _booked(phone);
    expect(balance, _usd('25') - order.totalPrice - order.taxAmount);
  });

  phoneTest('a receipt and a cancel whose answer is lost show what the shop has, and no failure', (phone) async {
    final account = await _customer();
    await phone.signIn(account);
    await phone.sees('Home');
    await phone.follow(const AppDestination.addFunds());
    await _transfer(phone, '30');
    phone.app.network.loseNextAnswer('POST', '/receipt');
    await _sendReceipt(phone);
    await phone.seesNoMore(RegExp('^Could not reach the server'), within: const Duration(seconds: 3));
    const reason = 'The receipt shows another amount.';
    await shop.staff('rejectTopUp', [account.id, reason]);
    await phone.pull();
    await phone.sees(RegExp(reason));

    await phone.tap('Start a new top-up');
    await _transfer(phone, '40');
    await phone.tap('Cancel top-up');
    phone.app.network.loseNextAnswer('POST', '/cancel');
    await phone.tap('Yes, cancel it');
    await phone.sees(find.text('This top-up was cancelled'));
    await phone.seesNoMore('Yes, cancel it', within: const Duration(seconds: 3));
  });

  phoneTest('an order that was paid without an answer is paid once, and never called unpaid', (phone) async {
    await phone.signIn(await _customer(money: '20'));
    await phone.sees('Home');
    await _openReview(phone);
    await _agree(phone);
    // The money moves, the phone hears nothing of it and is switched off.
    phone.app.network
      ..loseNextAnswer('POST', '/balance-payment')
      ..beforeNextAnswer('/balance-payment', () async => phone.app.network.offline = true);
    await phone.tap(_pay);
    await phone.look();
    await phone.open();
    await phone.sees('Home');
    final (order, balance) = await _booked(phone);
    expect(balance, _usd('20') - order.totalPrice - order.taxAmount);
    await phone.sees(formatMoney(balance));
    await phone.look(1500);
    await phone.seesNoMore(RegExp('did not finish paying'), within: const Duration(seconds: 3));
  });

  phoneTest('after a start with a payment page still open, its wait comes before any other way to pay', (phone) async {
    await phone.signIn(await _customer(money: '20'));
    await phone.sees('Home');
    await _openReview(phone);
    // What the app notes when it hands out the page of a card provider, which this machine cannot reach.
    final token = phone.container.read(unfinishedCheckoutProvider)!.token;
    await phone.container.read(unfinishedCheckoutProvider.notifier).paymentStarted(token);
    await phone.open();
    await phone.tester.tap(await phone.sees('Continue your checkout'));
    await phone.sees('Confirming your payment', within: const Duration(seconds: 5));
    expect(find.textContaining(_pay), findsNothing);
  });
}
