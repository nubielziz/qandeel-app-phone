import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/session/account_family.dart';

import '../../../support/contract.dart';
import '../../../support/test_app.dart';

const token = 'Zk3b0jY8mQe1xVn7hT2cLw';
const sessions = '/store/v1/checkout-sessions';
const session = '/store/v1/checkout-sessions/{token}';
const consents = '/store/v1/checkout-sessions/{token}/consents';
const payRoute = '/store/v1/checkout-sessions/{token}/pay';
const balanceRoute = '/store/v1/checkout-sessions/{token}/balance-payment';
const serviceRoute = '/store/v1/services/{slug}';
const serviceList = '/store/v1/services';
const slug = 'icloud-clean-lost-check';
const imei = '490154203237518';
const orderToken = 'q8Zr2LwT5mKx9PvA';

/// Before the example checkout expires.
final beforeExpiry = DateTime.utc(2026, 11, 7, 12);

Map<String, Object?> _example(String method, String route) =>
    contractRoute(method, route).example! as Map<String, dynamic>;

Map<String, Object?> checkoutJson([Map<String, Object?> changes = const {}]) => {
  ..._example('GET', session),
  ...changes,
};

Map<String, Object?> serviceJson([Map<String, Object?> changes = const {}]) => {
  ..._example('GET', serviceRoute),
  ...changes,
};

Map<String, Object?> rule(int min, int max, [List<int> options = const []]) => {
  'quantity': {'min': min, 'max': max, 'options': options},
};

Map<String, Object?> configJson({bool guestCheckout = true, List<Map<String, Object?>>? taxRates}) {
  final config = _example('GET', '/store/v1/config');
  return {
    ...config,
    'policies': {'guestCheckout': guestCheckout, 'withdrawalWaiver': true},
    'taxRates': taxRates ?? config['taxRates'],
  };
}

Map<String, Object?> walletJson([Map<String, Object?> changes = const {}]) => {
  ..._example('GET', '/store/v1/me/wallet'),
  ...changes,
};

/// A build that allows guests when [guests], with the answers for the shop's settings, [service] and the wallet.
TestApp checkoutApp({
  bool guests = false,
  Map<String, Object?>? config,
  Map<String, Object?>? service,
  DateTime Function()? clock,
}) {
  final app = TestApp(environment: {if (guests) 'GUEST_CHECKOUT': 'true'}, clock: clock ?? () => beforeExpiry);
  app.api.reply('GET', '/store/v1/config', config ?? configJson());
  app.api.reply('GET', serviceRoute, service ?? serviceJson());
  app.api.reply('GET', '/store/v1/me/wallet', walletJson());
  return app;
}

/// Lets the running requests finish.
Future<void> settle() => pumpEventQueue(times: 60);

Future<void> signInRetail(TestApp app, {Map<String, Object?> account = const {}}) =>
    app.signIn(AccountFamily.store, account: account);
