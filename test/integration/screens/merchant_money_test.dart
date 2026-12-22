import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/navigation/app_routes.dart';
import 'package:imei_hub/app/ui/parts/keypad.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/format/money_format.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/invoices/application/invoices_controllers.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/invoices/domain/invoice_filter.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/statement.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

import '../support/local_backend.dart';
import '../support/real_phone.dart';

/// Credits for the account of a tool, delivered from stock at once: nothing tells a second order from the first one.
const _credits = AppDestination.service('z3x-credits-x10');

final Finder _field = find.byType(EditableText).hitTestable();
final _pay = RegExp(r'^Pay \$');

void main() {
  usePhones();
  late final shop = LocalBackend.instance;

  Future<TestAccount> merchant(String money) async {
    final account = await shop.newAccount(isMerchant: true);
    await shop.credit(account, money);
    return account;
  }

  Future<void> stock() async => shop.staff('ensureStock', [
    await shop.staff('serviceIdByCode', ['SRV-Z3X-10']),
    10,
    'Z3X',
  ]);

  phoneTest('two quick taps never answer the page that comes next, and an order is paid once', (phone) async {
    await stock();
    await phone.signIn(await merchant('100'));
    await phone.sees('Home');
    const quick = Duration(milliseconds: 300);
    await phone.follow(_credits);
    await phone.tapTwice('Order now', between: quick);
    await phone.sees(_field);
    await phone.look();
    expect(phone.words, isNot(contains('This field is required.')), reason: 'nobody pressed Continue');
    await phone.type(_field, 'my-tool-account');
    await phone.tapTwice('Continue to payment', between: quick);
    await phone.sees(_pay);
    await phone.look(1500);
    expect(await _orders(phone), isEmpty, reason: 'nobody pressed Pay');
    await phone.tapTwice(_pay, between: quick);
    await phone.look(1500);
    // The page that says so still stands. It may already have the result.
    await phone.sees('Payment confirmed');
    await phone.sees('Back to home');
    final order = (await _orders(phone)).single;
    expect((await _wallet(phone)).available, _usd('100') - order.totalPrice);
  });

  /// From a page of the shop to the button that pays.
  Future<void> openReview(RealPhone phone) async {
    await phone.sees('Home');
    await phone.follow(_credits);
    await phone.tap('Order now');
    await phone.type(_field, 'my-tool-account');
    await phone.tap('Continue to payment');
    await phone.sees(_pay);
  }

  // The same form sends the same order again: `order_form_test.dart` proves that. These two have lost it.
  for (final (way, leave) in <(String, Future<void> Function(RealPhone))>[
    ('left form', (phone) => phone.follow(const AppDestination.home())),
    ('restart', (phone) => phone.open()),
  ]) {
    phoneTest('an order whose answer was lost is not paid a second time without a word, after a $way', (phone) async {
      await stock();
      await phone.signIn(await merchant('100'));
      await openReview(phone);
      phone.app.network.loseNextAnswer('POST', '/orders');
      await phone.tap(_pay);
      await phone.look(1000);
      expect(await _orders(phone), hasLength(1), reason: 'the shop has the order');
      await leave(phone);
      await openReview(phone);
      await phone.tap(_pay);
      await phone.look(1500);
      expect(await _orders(phone), hasLength(1), reason: phone.words.join('\n'));
    });
  }

  phoneTest('an order waits while the wallet is too small or on hold, and a cancel gives its money back', (
    phone,
  ) async {
    final account = await merchant('1');
    await phone.signIn(account);
    await phone.sees('Home');
    // Done by the team by hand, so the money is held first, and the order can be cancelled.
    final unlock = (await shop.staff('serviceIdByCode', ['IMEI-ICL-LOST']))! as int;
    final imei = _imei();
    phone.container.read(appRouterProvider).orderAgain(unlock);
    await phone.type(_field, imei);
    await phone.tap('Continue to payment');
    await phone.sees('Your available balance is lower than this total.');
    await phone.tap(find.text('Add funds').hitTestable().last);
    final invoice = await _topUp(phone, atLeast: '100');
    await _sendReceipt(phone);
    await shop.staff('approveTopUp', [account.id]);
    await phone.sees('This invoice is paid');
    await phone.sees(formatMoney(invoice.netAmount));
    await phone.back();

    // The form is as it was left, and knows the money by itself.
    final available = _usd('1') + invoice.netAmount;
    await phone.sees(imei);
    await phone.sees(formatMoney(available));
    await phone.seesNoMore('Your available balance is lower than this total.');
    await shop.staff('freezeWallet', [account.id]);
    await phone.tap(_pay);
    // The news of the top-up is still there, and may not cover the answer.
    await phone.sees(RegExp('on hold'), within: const Duration(seconds: 3));
    expect(await _orders(phone), isEmpty);
    await shop.staff('unfreezeWallet', [account.id]);
    await phone.tap(_pay);
    await phone.sees('Order placed');
    final order = (await _orders(phone)).single;
    await _seesMoney(phone, available: available - order.totalPrice, reserved: order.totalPrice);
    await phone.sees('\u2212${formatMoney(order.totalPrice)}');

    await phone.follow(AppDestination.order('${order.id}'));
    await phone.tap('Cancel order');
    await phone.look(800);
    await phone.tap('Yes, cancel the order');
    await phone.sees('Back in your wallet. You paid nothing.');
    await _seesMoney(phone, available: available, reserved: _usd('0'));
    await phone.sees('+${formatMoney(order.totalPrice)}');
  });

  phoneTest('a receipt whose answer is lost shows no failure, and a rejected one is called rejected', (phone) async {
    final account = await merchant('1');
    await phone.signIn(account);
    await phone.sees('Home');
    await phone.follow(const AppDestination.addFunds());
    await _topUp(phone, atLeast: '30');
    phone.app.network.loseNextAnswer('POST', '/receipt');
    await _sendReceipt(phone);
    await phone.seesNoMore(RegExp('^Could not reach the server'), within: const Duration(seconds: 3));
    await shop.staff('rejectTopUp', [account.id, 'The receipt shows another amount.']);
    await phone.pull();
    await phone.sees('Your receipt was rejected');
    expect(phone.words, isNot(contains('No payment is needed.')), reason: 'the person has sent the money');
  });

  phoneTest('a long statement goes on by itself, adds up line by line, and its file holds the same lines', (
    phone,
  ) async {
    // The team adds at most 500 at a time.
    await phone.signIn(await merchant('13000'));
    await phone.sees('Home');
    await phone.follow(const AppDestination.wallet());
    final repository = phone.container.read(walletRepositoryProvider);
    final lines = (await repository.statement(
      AccountFamily.client,
      start: 0,
      limit: 100,
      range: const StatementRange.all(),
    )).items;
    expect(lines.length, greaterThan(25), reason: 'one page of the app');
    await phone.sees(formatMoney(lines.first.balanceAfter));
    await phone.tap(find.bySemanticsLabel('Download statement (CSV)'));
    await phone.sees('File saved');
    final rows = const LineSplitter().convert(utf8.decode(phone.system.saved.single.bytes)).skip(1).toList();
    expect(rows, hasLength(lines.length));
    for (final (index, line) in lines.indexed) {
      expect(rows[index], endsWith(',${line.amount.amount},${line.balanceAfter.amount}'));
    }
    final seen = <String>{};
    for (var i = 0; i < 40 && !seen.contains(formatMoney(lines.last.balanceAfter)); i++) {
      seen.addAll(phone.words);
      await phone.tester.drag(find.byType(CustomScrollView).hitTestable().first, const Offset(0, -400));
      await phone.look(150);
    }
    for (final (index, line) in lines.indexed) {
      final before = index + 1 < lines.length ? lines[index + 1].balanceAfter : _usd('0');
      expect(line.balanceAfter, before + line.amount);
      expect(seen, containsAll([formatMoney(line.balanceAfter), '+${formatMoney(line.amount)}']));
    }
  });
}

Money _usd(String amount) => Money.parse(amount, accountCurrency);

/// What the API has, past the screens and their controllers.
Future<List<MerchantOrder>> _orders(RealPhone phone) async =>
    (await phone.container
            .read(ordersRepositoryProvider)
            .merchantOrders(const MerchantOrderFilter(), start: 0, limit: 10))
        .items;

Future<MerchantWallet> _wallet(RealPhone phone) async =>
    await phone.container.read(walletRepositoryProvider).wallet(AccountFamily.client) as MerchantWallet;

/// Home and the wallet say the same as the API, and that is what is expected.
Future<void> _seesMoney(RealPhone phone, {required Money available, required Money reserved}) async {
  final wallet = await _wallet(phone);
  expect((wallet.available, wallet.reserved), (available, reserved));
  await phone.follow(const AppDestination.home());
  await phone.sees(formatMoney(available));
  await phone.follow(const AppDestination.wallet());
  await phone.sees(formatMoney(available));
  await phone.sees(formatMoney(reserved));
}

/// From "Add funds" to the page of a new invoice of at least [atLeast], by a transfer. Two quick taps make one invoice, and it
/// holds what the page has promised.
Future<Invoice> _topUp(RealPhone phone, {required String atLeast}) async {
  await phone.sees(find.byType(Keypad));
  final methods = await phone.app.loaded(paymentMethodsProvider);
  final method = methods.firstWhere((method) => method.kind == MethodKind.manual);
  await phone.tap('Choose');
  await phone.tap(find.text(method.name).last);
  final amount = method.minAmount > _usd(atLeast) ? method.minAmount : _usd(atLeast);
  for (final key in amount.amount.split('.').first.split('')) {
    await phone.tester.tap(find.descendant(of: find.byType(Keypad), matching: find.text(key)));
    await phone.look(50);
  }
  await phone.look();
  final promised = phone.words;
  await phone.tapTwice('Continue');
  await phone.sees('Send the amount');
  final invoices = await phone.container
      .read(invoicesRepositoryProvider)
      .invoices(start: 0, limit: 10, filter: const InvoiceFilter());
  final invoice = invoices.items.single;
  expect(invoice.amount, amount);
  expect(promised.join(' '), contains(formatMoney(invoice.netAmount)));
  await phone.sees(formatMoney(invoice.total));
  return invoice;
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

/// A valid IMEI nobody else has ordered.
String _imei() {
  final random = Random();
  final digits = [3, 5, for (var i = 0; i < 12; i++) random.nextInt(10)];
  var sum = 0;
  for (final (index, digit) in digits.indexed) {
    final counted = index.isOdd ? digit * 2 : digit;
    sum += counted > 9 ? counted - 9 : counted;
  }
  return '${digits.join()}${(10 - sum % 10) % 10}';
}
