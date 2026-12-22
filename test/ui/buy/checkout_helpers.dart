import 'dart:async';

import 'package:imei_hub/core/session/account_family.dart';

import '../../support/fake_api.dart';
import '../../unit/features/checkout/checkout_fixtures.dart';
import '../support/live.dart';

export '../../unit/features/checkout/checkout_fixtures.dart' hide beforeExpiry, checkoutApp, settle, signInRetail;

/// Lets guests buy in a test, as the shop's settings then have to do too.
const guestBuild = {'GUEST_CHECKOUT': 'true'};

/// An amount of a service that costs no tax.
Map<String, Object?> untaxed(String amount) => {
  'currency': 'USD',
  'fxRate': '1.00000000',
  'net': amount,
  'tax': '0.0000',
  'gross': amount,
  'taxRate': '0.0000',
  'taxCountry': 'JO',
};

/// The service of the design's form: an IMEI and an optional serial number.
Map<String, Object?> get gsxService => serviceJson({
  'title': 'Apple All iPhone / iPad / MacBook Full GSX Check - All GSX info & [MDM] Full Report By IMEI/SN',
  'imageUrl': null,
  'deliveryTime': '6 min',
  'etaText': '6 min',
  'category': {'id': 7, 'slug': '7-gsx', 'name': 'Apple GSX Services'},
  'price': untaxed('0.4700'),
  'fields': [
    {'key': 'imei', 'label': 'IMEI', 'fieldType': 'imei', 'options': <String>[], 'required': true, 'isMainInput': true},
    {
      'key': 'serial',
      'label': 'IMEI/SN',
      'fieldType': 'serial',
      'options': <String>[],
      'required': false,
      'isMainInput': false,
    },
  ],
});

/// A price lock of 29:41 at the moment of the pictures.
final String lockEnd = testNow.add(const Duration(minutes: 29, seconds: 41)).toIso8601String();

Map<String, Object?> _method(String code, String name, String? preset) => {
  'code': code,
  'name': name,
  'supports3ds': false,
  'preset': preset,
  'logoUrl': null,
};

/// An open checkout of [checkoutJson] whose price is still locked.
Map<String, Object?> openJson([Map<String, Object?> changes = const {}]) =>
    checkoutJson({'expiresAt': lockEnd, ...changes});

/// The checkout of the design.
Map<String, Object?> get griffinCheckout => openJson({
  'service': {
    'id': 12,
    'name': 'Griffin-Unlocker Create New Account 12 Months',
    'type': 'server',
    'deliveryTime': '5 min',
  },
  'imei': null,
  'country': 'JO',
  'currency': 'USD',
  'fxRate': '1.00000000',
  'taxRate': '0.0000',
  'amounts': {
    for (final kind in ['usd', 'display']) kind: {'net': '43.3000', 'tax': '0.0000', 'gross': '43.3000'},
  },
  'consent': {
    'required': ['terms', 'privacy', 'refund_policy'],
    'granted': <String>[],
    'complete': false,
  },
  'paymentMethods': [
    _method('binance', 'Binance Pay', 'binance_pay'),
    _method('daftar', 'DaftarCash', 'daftar_cash'),
    _method('nowpayments', 'NOWPayments', 'nowpayments'),
  ],
  'balancePayable': true,
});

/// Every agreement of [checkout] is already recorded.
Map<String, Object?> agreed(Map<String, Object?> checkout) => {
  ...checkout,
  'consent': {
    'required': ['terms', 'privacy'],
    'granted': ['terms', 'privacy'],
    'complete': true,
  },
};

const payAnswer = {
  'payment': {
    'id': 9001,
    'reference': 'PAY-9001',
    'status': 'pending',
    'method': 'card',
    'currency': 'USD',
    'amount': '43.3000',
  },
  'gateway': {'code': 'binance', 'name': 'Binance Pay', 'supports3ds': false},
  'paymentUrl': 'https://pay.example/c/cs_9001',
};

const balanceAnswer = {
  'payment': {
    'id': 9002,
    'reference': 'PAY-9002',
    'status': 'captured',
    'method': 'balance',
    'currency': 'USD',
    'amountUsd': '43.3000',
  },
  'order': {'id': 7, 'trackingToken': orderToken},
  'wallet': {'balance': '6.7000', 'available': '6.7000'},
};

/// What the screens of the checkout read: the shop's settings, the service and the wallet.
extension CheckoutScreen on LiveScreen {
  /// With [waits] the service never comes.
  void shop({
    Map<String, Object?>? config,
    Map<String, Object?>? service,
    Map<String, Object?>? wallet,
    bool waits = false,
  }) {
    if (waits) {
      api.on('GET', serviceRoute, (_) => Completer<FakeReply>().future);
    } else {
      api.reply('GET', serviceRoute, service ?? gsxService);
    }
    api
      ..reply('GET', '/store/v1/config', config ?? configJson())
      ..reply(
        'GET',
        serviceList,
        [
          serviceJson({'id': 12}),
        ],
        headers: {'x-total-count': '1'},
      )
      ..reply('GET', '/store/v1/me/wallet', wallet ?? walletJson());
  }

  /// The customer of the design: pays in dollars and lives where no tax is due.
  Future<void> customer() => signIn(AccountFamily.store, account: {'currency': 'USD', 'country': 'JO'});
}
