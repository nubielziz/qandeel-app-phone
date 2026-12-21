import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/launch/external_launcher.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

const topUpsRoute = '/store/v1/me/wallet/top-ups';
const topUpRoute = '/store/v1/me/wallet/top-ups/{id}';
const receiptRoute = '/store/v1/me/wallet/top-ups/{id}/receipt';
const cancelRoute = '/store/v1/me/wallet/top-ups/{id}/cancel';
const methodsRoute = '/store/v1/me/wallet/top-up-methods';
const walletRoute = '/store/v1/me/wallet';

Map<String, dynamic> _exampleObject(String template, [String method = 'GET']) =>
    contractRoute(method, template).example! as Map<String, dynamic>;

/// The contract's retail wallet: switched on, 50 dollars, limits from 5 to 500.
Map<String, Object?> walletJson({
  bool enabled = true,
  String balance = '50.0000',
  String? frozenAt,
  Map<String, Object?> limits = const {},
}) => {
  ..._exampleObject(walletRoute),
  'enabled': enabled,
  'balance': balance,
  'available': balance,
  'frozen': frozenAt == null ? null : {'at': frozenAt},
  'limits': {..._exampleObject(walletRoute)['limits'] as Map<String, dynamic>, ...limits},
};

/// The contract's new manual top-up (42), changed by [changes].
Map<String, Object?> topUpJson({
  String status = 'awaiting_payment',
  String kind = 'manual',
  Map<String, Object?> changes = const {},
}) {
  final example = _exampleObject(topUpsRoute, 'POST');
  return {
    ...example,
    'status': status,
    'method': {...example['method'] as Map<String, dynamic>, 'kind': kind},
    ...changes,
  };
}

/// A new online top-up with this payment page.
Map<String, Object?> onlineTopUpJson([String paymentUrl = 'https://pay.example.com/session/abc']) =>
    topUpJson(kind: 'automatic', changes: {'instructions': '', 'paymentUrl': paymentUrl});

/// The contract's payment method, changed by [changes].
Map<String, Object?> methodJson([Map<String, Object?> changes = const {}]) => {
  ...(contractRoute('GET', methodsRoute).example! as List<dynamic>).first as Map<String, dynamic>,
  ...changes,
};

final class _ThrowingLauncher implements ExternalLauncher {
  @override
  Future<bool> openInBrowserTab(Uri address) async => throw PlatformException(code: 'ACTIVITY_NOT_FOUND');

  @override
  Future<bool> openOutside(Uri address) async => throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
}

/// The account and the API of [app] on a device that cannot open a page: the plugin then throws, it does not answer false.
ProviderContainer withThrowingLauncher(TestApp app) => ProviderContainer.test(
  overrides: [
    apiClientProvider.overrideWithValue(app.container.read(apiClientProvider)),
    accountScopeOrNullProvider.overrideWithValue(app.container.read(accountScopeOrNullProvider)),
    externalLauncherProvider.overrideWithValue(_ThrowingLauncher()),
  ],
);

/// Signs out as the app does, and waits for what follows from it.
Future<void> signOut(TestApp app) async {
  app.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
  await app.container.read(sessionControllerProvider.notifier).signOut();
  await pumpEventQueue();
}
