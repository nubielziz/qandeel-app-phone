import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/data/payment_method_dto.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';

import '../../../support/test_app.dart';
import 'samples.dart';

PaymentMethod _method([Map<String, Object?> changes = const {}]) =>
    PaymentMethodDto.fromJson(methodJson(changes)).toDomain();

/// The icon of a method with these words; a type the app does not know stands for none.
PaymentIconKind _icon({String type = '', String? preset, String code = 'x'}) =>
    _method({'methodType': type, 'preset': preset, 'code': code}).iconKind;

void main() {
  group('the icon of a method', () {
    test('follows its type first', () {
      expect(_icon(type: 'bank'), PaymentIconKind.bank);
      expect(_icon(type: 'usdt'), PaymentIconKind.crypto);
      expect(_icon(type: 'card'), PaymentIconKind.card);
      expect(_icon(type: 'wise'), PaymentIconKind.transfer);
      expect(_icon(type: 'card', preset: 'binance_pay', code: 'crypto'), PaymentIconKind.card);
      expect(_icon(type: 'wise', code: 'crypto'), PaymentIconKind.transfer);
    });

    test('then the ready-made method it was made from', () {
      for (final preset in ['bank_transfer', 'vodafone_cash', 'fawry_transfer', 'instapay', 'daftar_cash']) {
        expect(_icon(preset: preset), PaymentIconKind.bank, reason: preset);
      }
      for (final preset in ['crypto_transfer', 'binance_pay', 'nowpayments', 'binance_pay_auto']) {
        expect(_icon(preset: preset), PaymentIconKind.crypto, reason: preset);
      }
    });

    test('then the words of the code, then a card', () {
      expect(_icon(code: 'crypto'), PaymentIconKind.crypto);
      expect(_icon(code: 'USDT-TRC20'), PaymentIconKind.crypto);
      expect(_icon(code: 'btc'), PaymentIconKind.crypto);
      expect(_icon(code: 'bank_eg'), PaymentIconKind.bank);
      expect(_icon(code: 'stripe'), PaymentIconKind.card);
      expect(_icon(preset: 'something_new'), PaymentIconKind.card);
    });
  });

  test('only a picture of the shop is taken as the logo', () {
    const uploaded = '/store/v1/media/7db48410b0249faa175969aa2caa6d31.webp';
    expect(_method({'logoUrl': uploaded}).logoPath, uploaded);
    for (final other in ['https://evil.example/a.png', '/store/v1/media/', 'data:image/png;base64,AAAA', null]) {
      expect(_method({'logoUrl': other}).logoPath, isNull, reason: '$other');
    }
  });

  test('the only usable method is preselected, and a hold takes the online ones away', () {
    final manual = _method({'id': 1, 'kind': 'manual'});
    final online = _method({'id': 2, 'kind': 'automatic'});
    expect(preselectedMethod([manual]), manual);
    expect(preselectedMethod([manual, online]), isNull);
    expect(preselectedMethod([manual, online], walletOnHold: true), manual);
    expect(preselectedMethod([online], walletOnHold: true), isNull);
    expect(online.isUsable(walletOnHold: true), isFalse);
    expect(manual.isUsable(walletOnHold: true), isTrue);
  });

  test('each family reads its own list of methods', () async {
    for (final (family, route) in [
      (AccountFamily.store, methodsRoute),
      (AccountFamily.client, '/client/payment-methods'),
    ]) {
      final app = TestApp();
      app.api.example('GET', route);
      await app.signIn(family);
      app.watch(paymentMethodsProvider);
      await pumpEventQueue();
      expect(app.container.read(paymentMethodsProvider).requireValue, isNotEmpty);
      expect(app.api.requests.map((request) => request.path), contains(route));
    }
  });
}
