import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/data/wallet_dto.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:imei_hub/features/wallet/domain/wallet_rules.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'samples.dart';

RetailWallet _wallet({bool enabled = true, String balance = '50.0000', String? frozenAt}) =>
    RetailWalletDto.fromJson(walletJson(enabled: enabled, balance: balance, frozenAt: frozenAt)).toDomain()
        as RetailWallet;

/// What the wallet allows, as `show, canAddFunds, canPay, frozen, negative`.
List<bool> _allows(RetailWallet wallet) {
  final can = walletCapabilities(wallet);
  return [can.show, can.canAddFunds, can.canPay, can.frozenAt != null, can.isNegative];
}

ShopCurrency _currency(String code, String rate) =>
    ShopCurrency(code: code, name: code, decimals: 2, fxRate: DecimalValue.parse(rate));

Money? _approximate(String usd, String rate, {String code = 'JOD'}) =>
    approximateIn(Money.parse(usd, accountCurrency), _currency(code, rate));

void main() {
  group('what a retail wallet allows', () {
    const frozen = '2026-11-01T12:00:00.000Z';

    test('switched on with nothing in it: shown, funds can be added and it pays', () {
      expect(_allows(_wallet(balance: '0.0000')), [true, true, true, false, false]);
    });

    test('switched off: nothing when empty, only shown with a balance', () {
      expect(_allows(_wallet(enabled: false, balance: '0.0000')), [false, false, false, false, false]);
      expect(_allows(_wallet(enabled: false)), [true, false, false, false, false]);
      expect(_allows(_wallet(enabled: false, balance: '-0.0100')), [true, false, false, false, true]);
    });

    test('a hold stops payment but not adding funds, and keeps only its date', () {
      final wallet = _wallet(frozenAt: frozen);
      expect(_allows(wallet), [true, true, false, true, false]);
      expect(walletCapabilities(wallet).frozenAt, DateTime.utc(2026, 11, 1, 12));
      expect(_allows(_wallet(enabled: false, balance: '0.0000', frozenAt: frozen)).first, isFalse);
    });

    test('below zero it does not pay', () {
      expect(_allows(_wallet(balance: '-5.0000')), [true, true, false, false, true]);
    });

    test('the switched-off notice follows the switch', () {
      expect(walletCapabilities(_wallet(enabled: false)).isSwitchedOff, isTrue);
      expect(walletCapabilities(_wallet()).isSwitchedOff, isFalse);
    });
  });

  group('the balance of the home screen', () {
    test('a retail balance says whether funds can be added', () {
      final on = homeBalance(_wallet(balance: '12.5000')) as HomeAvailable;
      expect((on.available, on.canAddFunds), (Money.parse('12.5', 'USD'), true));
      final off = homeBalance(_wallet(enabled: false)) as HomeAvailable;
      expect(off.canAddFunds, isFalse);
    });

    test('a retail account without a wallet has none', () {
      expect(homeBalance(_wallet(enabled: false, balance: '0.0000')), isA<HomeNoWallet>());
    });

    test('a merchant always has one and can add funds, also at zero', () {
      for (final amount in ['250.0000', '0.0000']) {
        final money = Money.parse(amount, 'USD');
        final home = homeBalance(
          Wallet.merchant(balance: money, reserved: money, creditLimit: money, available: money),
        ) as HomeAvailable;
        expect((home.available, home.canAddFunds), (money, true));
      }
    });

    test('is not a sign-in while the stored session is still being read', () async {
      final app = TestApp();
      final answer = Completer<FakeReply>();
      app.api.on('GET', '/store/v1/me', (_) => answer.future);
      await app.storeSession(AccountFamily.store);
      expect(app.watch(homeBalanceProvider), isNull);
      await pumpEventQueue();
      expect(app.container.read(homeBalanceProvider), isNull);

      app.api.reply('GET', walletRoute, walletJson());
      answer.complete(FakeReply(200, contractRoute('GET', '/store/v1/me').example));
      await pumpEventQueue();
      expect(app.container.read(homeBalanceProvider), isA<HomeAvailable>());
    });

    test('is a sign-in for a visitor, no wallet when it cannot be read, and follows the account', () async {
      final app = TestApp();
      app.watch(homeBalanceProvider);
      await pumpEventQueue();
      expect(app.container.read(homeBalanceProvider), isA<HomeSignedOut>());

      app.api.problem('GET', walletRoute, 500, 'INTERNAL_ERROR');
      await app.signIn(AccountFamily.store);
      expect(app.container.read(homeBalanceProvider), isNull);
      await pumpEventQueue();
      expect(app.container.read(homeBalanceProvider), isA<HomeNoWallet>());
      expect(app.watch(walletCapabilitiesProvider), isNull);

      app.api.reply('GET', walletRoute, walletJson());
      await app.container.read(walletProvider.notifier).refresh();
      expect(app.container.read(homeBalanceProvider), isA<HomeAvailable>());
      expect(app.container.read(walletCapabilitiesProvider)!.canPay, isTrue);

      await signOut(app);
      expect(app.container.read(homeBalanceProvider), isA<HomeSignedOut>());
      expect(app.container.read(walletCapabilitiesProvider), isNull);
    });
  });

  group('the approximate amount in the shop currency', () {
    test('is the amount times the rate, half up at the fourth decimal, on both sides of zero', () {
      const cases = [
        ('50.0000', '0.709', '35.4500'),
        ('20.0000', '3.72505', '74.5010'),
        ('0.0001', '0.5', '0.0001'),
        ('0.0001', '0.4999', '0.0000'),
        ('1.0000', '0.33335', '0.3334'),
        ('1.0000', '0.33334999', '0.3333'),
        ('12.3457', '0.709', '8.7531'),
        ('5.0000', '2', '10.0000'),
        ('5.5000', '0.5', '2.7500'),
        ('100.0000', '0.9338', '93.3800'),
      ];
      for (final (usd, rate, result) in cases) {
        expect(_approximate(usd, rate), Money.parse(result, 'JOD'), reason: '$usd x $rate');
        expect(_approximate('-$usd', rate), -Money.parse(result, 'JOD'), reason: '-$usd x $rate');
      }
      expect(_approximate('-0.0001', '0.4999')!.amount, '0.0000');
    });

    test('is nothing for dollars or for a rate that is not above zero', () {
      expect(_approximate('20.0000', '1', code: 'USD'), isNull);
      expect(_approximate('20.0000', '0'), isNull);
      expect(_approximate('20.0000', '-0.7'), isNull);
    });
  });
}
