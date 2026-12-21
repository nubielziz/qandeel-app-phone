import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/links/legacy_paths.dart';

/// The result for a path written with slashes, itself written with slashes.
String? moved(String path) => switch (legacySegments(path.isEmpty ? [] : path.split('/'))) {
  final segments? => segments.join('/'),
  null => null,
};

void main() {
  test('every old page has its new one', () {
    const table = {
      'merchant': 'account',
      'merchant/services': 'services',
      'merchant/services/9': 'account/services/9',
      'account/services': 'services',
      'merchant/orders': 'account/orders',
      'merchant/orders/42': 'account/orders/42',
      'merchant/wallet': 'account/wallet',
      'merchant/wallet/top-up': 'account/wallet/add-funds',
      'merchant/invoices': 'account/invoices',
      'merchant/invoices/17': 'account/invoices/17',
      'merchant/api-keys': 'account/settings/api-keys',
      'merchant/webhooks': 'account/settings/api-keys',
      'merchant/webhooks/12': 'account/settings/api-keys',
      'merchant/webhooks/12/deliveries': 'account/settings/api-keys',
      'merchant/referrals': 'account',
      'merchant/notifications': 'account/notifications',
      'merchant/support': 'account/support',
      'merchant/support/new': 'account/support/new',
      'merchant/support/5': 'account/support/5',
      'merchant/settings': 'account/settings',
      'merchant/settings/security': 'account/settings/security',
      'merchant/settings/notifications': 'account/settings/notifications',
      'merchant/settings/verification': 'account/settings',
      'merchant/set-password': 'set-password',
      'merchant/verify-email': 'verify-email',
      'merchant/register': 'become-a-merchant',
      'account/tickets': 'account/support',
      'account/tickets/new': 'account/support/new',
      'track': 'account/orders',
      'track/t_abc123': 'account/orders/t_abc123',
    };
    table.forEach((from, to) => expect(moved(from), to, reason: from));
  });

  test('an id is copied as it was written', () {
    expect(moved('merchant/orders/ab-12_c'), 'account/orders/ab-12_c');
    expect(moved('merchant/orders/a%20b'), 'account/orders/a%20b');
  });

  test('an unknown old portal address ends at the overview', () {
    for (final path in ['merchant/x', 'merchant/x/y/z', 'merchant/orders/42/refund']) {
      expect(moved(path), 'account', reason: path);
    }
  });

  test('a segment that could leave its page is no parameter', () {
    for (final id in ['.', '..', '%2e%2e', '%2E%2E', '%2Fevil.test', '%5Cevil.test', '%', '']) {
      expect(moved('merchant/orders/$id'), 'account', reason: id);
      expect(moved('track/$id'), isNull, reason: id);
    }
  });

  test('a current address is not an old one, and no result is moved again', () {
    const current = [
      '',
      'account',
      'account/orders/42',
      'account/settings/api-keys',
      'account/support/new',
      'account/services/9',
      'account/tickets/42',
      'services/imei-unlock',
      'sign-in',
      'set-password',
      'merchants',
      'merchantx/orders',
      'tracking',
      'track/t_abc/extra',
      'account/track/t_abc',
    ];
    for (final path in current) {
      expect(moved(path), isNull, reason: path);
    }
  });
}
