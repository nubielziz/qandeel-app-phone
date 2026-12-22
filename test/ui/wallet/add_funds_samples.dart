import 'package:imei_hub/core/session/account_family.dart';

import '../../unit/features/invoices/samples.dart' as invoices;
import '../../unit/features/wallet/samples.dart' as wallet;
import '../support/live.dart';

/// The four methods of the design.
final designMethods = [
  _method(1, 'InstaPay', 'instapay'),
  _method(2, 'Vodafone Cash', 'vodafone_cash', percent: '1.0000'),
  _method(3, 'Binance Pay', 'binance_pay', kind: 'automatic', type: 'usdt'),
  _method(
    4,
    'NOWPayments',
    'nowpayments',
    kind: 'automatic',
    type: 'usdt',
    percent: '0.5000',
    fixed: '0.3000',
    hold: 24,
  ),
];

Map<String, Object?> _method(
  int id,
  String name,
  String preset, {
  String kind = 'manual',
  String type = 'bank',
  String percent = '0.0000',
  String fixed = '0.0000',
  int hold = 0,
}) => invoices.methodJson({
  'id': id,
  'code': preset,
  'name': name,
  'kind': kind,
  'methodType': type,
  'feePercent': percent,
  'feeFixed': fixed,
  'minAmount': '5.0000',
  'maxAmount': '500.0000',
  'holdHours': hold,
  'preset': preset,
});

/// A signed-in merchant who can pay with [methods].
Future<void> merchantWith(LiveScreen screen, List<Map<String, Object?>> methods) async {
  screen.api
    ..example('GET', '/store/v1/config')
    ..reply('GET', invoices.methodsRoute, methods);
  await screen.signIn(AccountFamily.client);
}

/// A signed-in customer with this wallet, who can pay with [methods].
Future<void> customerWith(
  LiveScreen screen,
  List<Map<String, Object?>> methods, {
  Map<String, Object?>? walletJson,
}) async {
  screen.api
    ..example('GET', '/store/v1/config')
    ..reply('GET', wallet.walletRoute, walletJson ?? wallet.walletJson())
    ..reply('GET', wallet.methodsRoute, methods);
  await screen.signIn(AccountFamily.store);
}
