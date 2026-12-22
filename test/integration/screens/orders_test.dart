import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/format/money_format.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/presentation/orders_rows.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

import '../support/local_backend.dart';
import '../support/purchase.dart';
import '../support/real_app.dart';
import '../support/real_phone.dart';

void main() {
  usePhones();
  late final shop = LocalBackend.instance;

  phoneTest('a merchant follows an order to its result, copies and shares it, and asks for a check', (phone) async {
    final merchant = await _Merchant.open();
    final imei = _imei();
    final id = await merchant.place(imei);
    await phone.signIn(merchant.account);
    await phone.tap('Orders');
    await phone.sees('Running now');
    await phone.tap('#$id');
    await phone.sees('Order #$id');
    await phone.sees('The result will appear here');

    const result = 'CLEAN: no lock found';
    await shop.staff('completeOrder', [id, result]);
    await phone.pull();
    await phone.tap('Copy');
    expect(phone.system.secrets.last, result);
    await phone.tap(find.bySemanticsLabel('Share'));
    expect(phone.system.shared.single, allOf(contains('$id'), contains(imei), contains(result)));

    await phone.tap('Request verification');
    await phone.sees('Not now');
    await phone.tap(find.text('Request verification').last);
    await phone.sees('Verification requested');
    await phone.seesNoMore('Not now');
    final order = await merchant.order(id);
    expect((order.status, order.verificationStatus), (OrderStatus.completed, VerificationStatus.requested));
    expect(phone.words, contains(formatMoney(order.totalPrice)));

    await phone.back();
    await phone.sees('Finished');
    await phone.seesNoMore('Running now');
  });

  phoneTest('two taps in a hurry do not cancel an order; the answer does, once, and the money is back', (phone) async {
    final merchant = await _Merchant.open();
    final before = await merchant.balance();
    final id = await merchant.place(_imei());
    await phone.signIn(merchant.account);
    await phone.sees('Home');
    await phone.follow(AppDestination.order('$id'));
    await phone.tap(find.text('Cancel order'));
    final yes = phone.tester.getCenter(await phone.sees('Yes, cancel the order'));
    await phone.tap('Keep the order');

    // A person who scrolls has the button anywhere on the screen, also where the answer will stand.
    final button = find.text('Cancel order');
    final page = Scrollable.of(phone.tester.element(button)).position;
    page.jumpTo(page.pixels + phone.tester.getCenter(button).dy - yes.dy);
    await phone.look();
    await phone.tester.tapAt(yes);
    await phone.look(350);
    await phone.tester.tapAt(yes);
    await phone.look(1500);
    expect((await merchant.order(id)).status, OrderStatus.pending, reason: 'nobody read the question yet');

    await phone.tapTwice('Yes, cancel the order');
    await phone.sees(RegExp('Order cancelled'));
    expect(phone.app.network.paths.where((path) => path.endsWith('/cancel')), hasLength(1));
    expect((await merchant.order(id)).status, OrderStatus.rejected);
    expect(await merchant.balance(), before);
    await phone.sees(RegExp('Back in your wallet'));
  }, size: const Size(360, 640));

  phoneTest('the question about an order goes when the order has moved on meanwhile', (phone) async {
    final merchant = await _Merchant.open();
    await phone.signIn(merchant.account);
    await phone.sees('Home');
    final meanwhile = <Future<void> Function(int)>[
      (id) => shop.staff('completeOrder', [id, 'CLEAN: no lock found']),
      (_) async => phone.app.network.loseNextAnswer('POST', '/cancel'),
    ];
    for (final happens in meanwhile) {
      final id = await merchant.place(_imei());
      await phone.follow(AppDestination.order('$id'));
      await phone.tap('Cancel order');
      await phone.sees('Cancel this order?');
      await happens(id);
      await phone.tap('Yes, cancel the order');
      // The page behind the question has read the order again.
      await phone.sees(
        find.text((await merchant.order(id)).status == OrderStatus.completed ? 'Completed' : 'Rejected'),
      );
      await phone.seesNoMore('Yes, cancel the order', within: const Duration(seconds: 4));
      await phone.back();
    }
  });

  phoneTest('an order is found by its number, its IMEI and its service, and the file holds what is listed', (
    phone,
  ) async {
    final merchant = await _Merchant.open();
    final imeis = [for (var i = 0; i < 3; i++) _imei()];
    final ids = [for (final imei in imeis) await merchant.place(imei)];
    await shop.staff('completeOrder', [ids[0], 'CLEAN: no lock found']);
    await phone.signIn(merchant.account);
    await phone.tap('Orders');

    final field = find.byType(EditableText).hitTestable();
    final service = (await merchant.order(ids[1])).serviceName;
    final imei = imeis[1];
    for (final (text, found) in [
      ('${ids[1]}', [ids[1]]),
      (imei, [ids[1]]),
      (imei.substring(9), [ids[1]]),
      (service.toLowerCase(), [ids[2], ids[1], ids[0]]),
      // As the app itself writes the number, and as a phone writes an IMEI.
      ('#${ids[1]}', [ids[1]]),
      ('${imei.substring(0, 6)} ${imei.substring(6, 12)} ${imei.substring(12)}', [ids[1]]),
    ]) {
      await phone.type(field, 'no such order');
      await phone.sees('No orders match');
      await phone.type(field, text);
      await phone.seesNoMore('No orders match', within: const Duration(seconds: 3));
      await phone.sees('Home');
      await phone.look(300);
      expect(_listed(), found, reason: 'searched for "$text"');
    }
    await phone.type(field, '');
    await phone.sees('Running now');
    for (final (status, listed) in [
      ('Rejected', <int>[]),
      ('Processing', [ids[2], ids[1]]),
      ('Completed', [ids[0]]),
    ]) {
      await phone.tap(status);
      await phone.look(1000);
      expect(_listed(), listed, reason: status);
    }

    await phone.tap(find.bySemanticsLabel(RegExp('^Filters')));
    await phone.tapTwice('Export CSV');
    await phone.sees('File saved');
    final rows = const LineSplitter().convert(utf8.decode(phone.system.saved.single.bytes));
    expect(rows, hasLength(2));
    final done = await merchant.order(ids[0]);
    expect(rows.last, startsWith('${done.id},'));
    expect(rows.last, allOf(contains(imeis[0]), contains('completed'), contains(done.totalPrice.amount)));
  });

  phoneTest('a long list goes on by itself, shows every order once and keeps its place', (phone) async {
    final merchant = await _Merchant.open(money: '1500');
    // More than the 25 orders of one page.
    await Future.wait([for (var i = 0; i < 30; i++) merchant.place(_imei())]);
    final all = await merchant.orders();
    await phone.signIn(merchant.account);
    await phone.tap('Orders');
    await phone.sees('Running now');
    final seen = <int>{};
    for (var i = 0; i < 30 && seen.length < all.length; i++) {
      seen.addAll(_listed());
      await phone.tester.drag(find.byType(CustomScrollView).hitTestable().first, const Offset(0, -400));
      await phone.look(150);
    }
    expect(seen.toList(), all);

    final last = find.text('#${all.last}');
    await phone.tester.ensureVisible(last);
    await phone.look();
    final place = phone.tester.getRect(last);
    await phone.tap(last);
    await phone.sees('Order #${all.last}');
    await phone.back();
    expect(phone.tester.getRect(await phone.sees(last)), place);
  });

  phoneTest('an order on its way stays on Home when five newer ones are done', (phone) async {
    final merchant = await _Merchant.open();
    final running = await merchant.place(_imei());
    final done = await Future.wait([for (var i = 0; i < 5; i++) merchant.place(_imei())]);
    await Future.wait([
      for (final id in done) shop.staff('completeOrder', [id, 'CLEAN: no lock found']),
    ]);
    await phone.signIn(merchant.account);
    final card = await phone.sees(RegExp('^Ordered '));
    await phone.look(1000);
    await phone.tester.tap(card);
    await phone.sees('Order #$running');
  });

  phoneTest('whoever has the link follows an order; its owner hears of the result and gets the receipt', (phone) async {
    final account = await shop.newAccount();
    await shop.credit(account, '50');
    final other = RealApp();
    addTearDown(() => other.network.close(force: true));
    await other.signIn(account);
    final order = await buyFromBalance(other);

    await phone.tap('Browse services');
    await phone.follow(const AppDestination.order('no-such-order'));
    await phone.sees('We could not find this order');
    await phone.back();
    await phone.follow(AppDestination.order(order.trackingToken!));
    await phone.sees(order.serviceName);
    await phone.back();
    await phone.open();
    await phone.tap('Browse services');
    await phone.tap('Orders');
    await phone.sees(order.serviceName);

    await phone.signIn(account);
    await phone.tap('Orders');
    await phone.tap(order.number);
    await phone.sees('Your order');
    const result = 'CLEAN: no lock found';
    await shop.staff('completeOrder', [order.id, result]);
    // Nobody pulls: the news comes to the open page.
    await phone.sees(result);
    await phone.tap('Download receipt');
    await phone.sees('File saved');
    expect(ascii.decode(phone.system.saved.single.bytes.sublist(0, 5)), '%PDF-');
  });
}

/// The ids of the merchant's orders in the list on screen, from the top.
List<int> _listed() => [
  for (final element
      in find.byWidgetPredicate((widget) => widget is RunningOrderRow || widget is FinishedOrderRow).evaluate())
    switch (element.widget) {
      RunningOrderRow(:final order) || FinishedOrderRow(:final order) => order.id as int,
      _ => throw StateError('no order'),
    },
];

/// A merchant with money whose second phone places the orders that the first one shows.
final class _Merchant {
  _Merchant._(this.account, this._app, this._service);

  final TestAccount account;
  final RealApp _app;
  final int _service;

  static Future<_Merchant> open({String money = '400'}) async {
    final shop = LocalBackend.instance;
    final account = await shop.newAccount(isMerchant: true);
    await shop.credit(account, money);
    final app = RealApp();
    addTearDown(() => app.network.close(force: true));
    await app.signIn(account);
    // The team delivers it by hand; it can be cancelled before and checked after.
    return _Merchant._(account, app, (await shop.staff('serviceIdByCode', ['IMEI-ICL-LOST']))! as int);
  }

  Future<int> place(String imei) async {
    final placed = await _app.container.read(ordersRepositoryProvider).place({
      'serviceId': _service,
      'inputs': {'imei': imei},
    }, idempotencyKey: 'orders-screen-$imei');
    return placed.order.id;
  }

  /// The order as the API has it now.
  Future<MerchantOrder> order(int id) async =>
      (await _app.container.read(ordersRepositoryProvider).merchantOrder(id)).order;

  /// The ids of all orders as the API lists them, the newest first.
  Future<List<int>> orders() async {
    final page = await _app.container
        .read(ordersRepositoryProvider)
        .merchantOrders(const MerchantOrderFilter(), start: 0, limit: 100);
    return [for (final order in page.items) order.id];
  }

  Future<Money> balance() async {
    final wallet = await _app.container.read(walletRepositoryProvider).wallet(AccountFamily.client);
    return (wallet as MerchantWallet).available;
  }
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
