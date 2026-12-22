import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';

const merchantWallet = '/client/wallet';
const merchantStatement = '/client/wallet/statement';
const customerWallet = '/store/v1/me/wallet';
const customerStatement = '/store/v1/me/wallet/statement';
const topUps = '/store/v1/me/wallet/top-ups';
const topUp = '/store/v1/me/wallet/top-ups/{id}';
const customerOrders = '/store/v1/me/orders';

/// The Wallet tab in the frame the shell gives it, with the bar of the tabs over its end.
class WalletTab extends StatelessWidget {
  const WalletTab({super.key, this.returnedTopUp});

  final int? returnedTopUp;

  @override
  Widget build(BuildContext context) => AppPage(
    child: Stack(
      children: [
        WalletPage(returnedTopUp: returnedTopUp),
        Align(
          alignment: Alignment.bottomCenter,
          child: AppNavigationBar(tab: AppTab.wallet, onTab: (_) {}, onScan: () {}, runningOrders: 2),
        ),
      ],
    ),
  );
}

Map<String, Object?> _exampleOf(String route, [Map<String, Object?> changes = const {}]) {
  final example = contractRoute('GET', route).example;
  return {...(example is List ? example.first : example) as Map<String, dynamic>, ...changes};
}

/// A merchant's wallet with the amounts of the design.
Map<String, Object?> merchantWalletJson([Map<String, Object?> changes = const {}]) => _exampleOf(merchantWallet, {
  'balance': '2693.8500',
  'creditLimit': '500.0000',
  'available': '3193.8500',
  'reserved': '53.1000',
  ...changes,
});

Map<String, Object?> customerWalletJson([Map<String, Object?> changes = const {}]) =>
    _exampleOf(customerWallet, changes);

Map<String, Object?> _merchantLine(int id, String at, String kind, String memo, String amount, String after) =>
    _exampleOf(merchantStatement, {
      'id': id,
      'transactionId': id,
      'kind': kind,
      'memo': memo,
      'amount': amount,
      'balanceAfter': after,
      'createdAt': '2026-11-$at:00.000Z',
    });

/// The statement of the design, with two days before it.
final merchantLines = [
  _merchantLine(9, '09T16:20', 'order_hold', 'Order #2482, Griffin-Unlocker', '-43.3000', '2693.8500'),
  _merchantLine(8, '09T11:04', 'order_hold', 'Order #2481, USA AT&T', '-9.8000', '2737.1500'),
  _merchantLine(7, '09T09:41', 'order_hold', 'Order #2479, Apple GSX', '-0.4700', '2746.9500'),
  _merchantLine(6, '08T18:12', 'order_release', 'Order #2478 was rejected', '20.5500', '2747.4200'),
  _merchantLine(5, '08T15:30', 'order_hold', 'Order #2478, Samsung FRP', '-20.5500', '2726.8700'),
  _merchantLine(4, '08T10:02', 'order_hold', 'Order #2475, Carrier check', '-1.2000', '2747.4200'),
  _merchantLine(3, '06T13:45', 'deposit', 'Deposit PAY-1041 (Binance Pay)', '250.0000', '2748.6200'),
  _merchantLine(2, '02T08:15', 'fee', '', '-2.0000', '2498.6200'),
  _merchantLine(1, '01T08:00', 'adjustment', 'Balance adjustment', '0.0000', '2500.6200'),
];

Map<String, Object?> customerLine(int id, String at, String kind, String amount, String after, {int? order}) =>
    _exampleOf(customerStatement, {
      'id': id,
      'transactionId': id,
      'kind': kind,
      'orderId': order,
      'amount': amount,
      'balanceAfter': after,
      'createdAt': '2026-11-$at:00.000Z',
    });

final customerLines = [
  customerLine(5, '09T16:20', 'b2c_payment', '-16.5000', '83.5000', order: 4021),
  customerLine(4, '09T09:30', 'deposit', '50.0000', '100.0000'),
  customerLine(3, '08T12:00', 'refund', '12.0000', '50.0000', order: 3980),
  customerLine(2, '05T12:00', 'chargeback', '-25.0000', '38.0000'),
];

Map<String, Object?> topUpJson(int id, String status, String amount, {String type = 'bank', String? name}) => {
  ..._exampleOf(topUps),
  'id': id,
  'number': 'INV-2026-00$id',
  'status': status,
  'amount': amount,
  'netAmount': amount,
  'createdAt': '2026-11-0${id % 9 + 1}T09:30:00.000Z',
  'method': {..._exampleOf(topUps)['method']! as Map<String, dynamic>, 'name': ?name, 'methodType': type},
};

final someTopUps = [
  topUpJson(43, 'awaiting_payment', '25.0000', type: 'usdt', name: 'USDT (TRC20)'),
  topUpJson(42, 'credited', '50.0000'),
  topUpJson(41, 'rejected', '100.0000', type: 'card', name: 'Visa and Mastercard'),
  topUpJson(40, 'in_review', '75.0000', type: 'wise', name: 'Wise'),
  topUpJson(39, 'cancelled', '10.0000'),
];

extension WalletAnswers on LiveScreen {
  void list(String route, List<Object?> rows, {int? total}) =>
      api.reply('GET', route, rows, headers: {'x-total-count': '${total ?? rows.length}'});

  /// The top-up 42 as its own page reads it.
  Map<String, Object?> detail(String status) => _exampleOf(topUp, {'status': status});

  void offline(String route) => api.on('GET', route, (_) => FakeReply.unreachable());

  /// Scrolls the page until [finder] is built and in view.
  Future<void> reach(Finder finder) =>
      tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);

  /// Pulls the page down until it reads again.
  Future<void> pull() async {
    await tester.dragFrom(const Offset(200, 120), const Offset(0, 320));
    await settle();
  }

  /// Signs in a merchant. Without [reads] the wallet itself is answered by the test.
  Future<void> merchant({
    bool reads = true,
    Map<String, Object?> wallet = const {},
    List<Object?>? lines,
    int? total,
  }) async {
    if (reads) api.reply('GET', merchantWallet, merchantWalletJson(wallet));
    list(merchantStatement, lines ?? merchantLines, total: total);
    api.reply('GET', '/client/notifications/unread-count', {'unread': 3});
    api.example('GET', '/store/v1/config');
    await signIn(AccountFamily.client);
  }

  /// Signs in a customer. Without [reads] the wallet itself is answered by the test.
  Future<void> customer({
    bool reads = true,
    Map<String, Object?> wallet = const {},
    List<Object?>? lines,
    List<Object?>? topUpRows,
  }) async {
    if (reads) api.reply('GET', customerWallet, customerWalletJson(wallet));
    list(customerStatement, lines ?? customerLines);
    list(topUps, topUpRows ?? someTopUps);
    api.reply('GET', '/store/v1/me/notifications/unread-count', {'unread': 0});
    api.example('GET', '/store/v1/config');
    await signIn(AccountFamily.store);
  }
}
