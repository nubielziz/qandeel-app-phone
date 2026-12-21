import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

const _merchant = {'balance': '10.0000', 'reserved': '0.0000', 'creditLimit': '0.0000', 'available': '10.0000'};

void main() {
  late TestApp app;

  setUp(() => app = TestApp());

  test('reads the wallet of the account family', () async {
    app.api.example('GET', '/store/v1/me/wallet');
    await app.signIn(AccountFamily.store);
    app.watch(walletProvider);
    await pumpEventQueue();
    expect(app.container.read(walletProvider).value, isA<RetailWallet>());
  });

  test('a merchant amount is in the currency of the accounts', () async {
    app.api.reply('GET', '/client/wallet', _merchant);
    await app.signIn(AccountFamily.client);
    app.watch(walletProvider);
    await pumpEventQueue();
    final wallet = app.container.read(walletProvider).requireValue;
    expect(wallet, isA<MerchantWallet>());
    expect(wallet.available, Money.parse('10.0000', 'USD'));
  });

  test('reads again after a live event that moves money, not after another one', () {
    fakeAsync((time) {
      app.api.reply('GET', '/client/wallet', _merchant);
      app.signIn(AccountFamily.client).ignore();
      time.flushMicrotasks();
      app.watch(walletProvider);
      time.flushMicrotasks();
      final bus = app.container.read(liveBusProvider)..add(const LiveNotice(category: 'support'));
      time.elapse(const Duration(seconds: 5));
      expect(app.api.sent('GET', '/client/wallet'), hasLength(1));

      app.api.reply('GET', '/client/wallet', {..._merchant, 'available': '4.0000'});
      bus.add(const LiveNotice(category: 'order'));
      time.elapse(const Duration(seconds: 5));
      expect(app.container.read(walletProvider).requireValue.available, Money.parse('4', 'USD'));
    });
  });

  test('nothing of the wallet stays after a sign-out', () async {
    app.api.reply('GET', '/client/wallet', _merchant);
    await app.signIn(AccountFamily.client);
    app.watch(walletProvider);
    await pumpEventQueue();
    expect(app.container.read(walletProvider).hasValue, isTrue);
    app.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    await app.container.read(sessionControllerProvider.notifier).signOut();
    await pumpEventQueue();
    expect(
      app.container.read(walletProvider),
      isA<AsyncError<Wallet>>().having((state) => state.value, 'value', isNull),
    );
  });
}
