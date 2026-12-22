import 'package:imei_hub/core/session/account_family.dart';

import '../../support/contract.dart';
import '../support/live.dart';

/// The merchant of the design.
const merchant = {
  'name': 'Zain Mobile Hub',
  'email': 'ops@zainmobilehub.example',
  'rank': {'id': 1, 'name': 'Merchant', 'kind': 'merchant', 'discountPercent': '0.0000'},
  'company': 'Zain Mobile Hub Trading',
  'username': 'zainmobilehub',
  'phone': '+962 7 9000 0000',
  'country': 'JO',
  'taxId': '100200300',
  'address': '',
  'emailVerifiedAt': '2025-03-14T09:30:00.000Z',
  'createdAt': '2025-03-14T09:30:00.000Z',
};

/// The customer of the design.
const customer = {
  'name': 'Lina Saleh',
  'email': 'lina@example.com',
  'rank': {'id': 4, 'name': 'Retail', 'kind': 'retail', 'discountPercent': '0.0000'},
  'currency': 'USD',
  'marketingOptIn': true,
  'phone': '+962 7 9000 0000',
  'country': 'JO',
  'emailVerifiedAt': '2026-11-02T09:30:00.000Z',
  'createdAt': '2026-11-02T09:30:00.000Z',
};

const merchantRoute = '/client/profile';
const customerRoute = '/store/v1/me';

/// The account as the API answers it after a save.
Map<String, Object?> saved(AccountFamily family, Map<String, Object?> changes) => family == AccountFamily.client
    ? {...contractRoute('PATCH', merchantRoute).example! as Map<String, dynamic>, ...merchant, ...changes}
    : {...contractRoute('PATCH', customerRoute).example! as Map<String, dynamic>, ...customer, ...changes};

Future<void> signInMerchant(LiveScreen screen, [Map<String, Object?> changes = const {}]) =>
    screen.signIn(AccountFamily.client, account: {...merchant, ...changes});

/// The shop sells to Jordan and Germany, in two currencies.
Future<void> signInCustomer(LiveScreen screen, [Map<String, Object?> changes = const {}]) {
  final config = contractRoute('GET', '/store/v1/config').example! as Map<String, dynamic>;
  final tax = (config['taxRates'] as List).first as Map<String, dynamic>;
  screen.api.reply('GET', '/store/v1/config', {
    ...config,
    'taxRates': [
      for (final country in const ['JO', 'DE']) {...tax, 'country': country},
    ],
  });
  return screen.signIn(AccountFamily.store, account: {...customer, ...changes});
}
