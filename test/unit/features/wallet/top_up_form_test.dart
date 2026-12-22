import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/wallet/application/return_check_controller.dart';
import 'package:imei_hub/features/wallet/application/top_up_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/data/payment_method_dto.dart';
import 'package:imei_hub/features/wallet/data/wallet_dto.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/return_check.dart';
import 'package:imei_hub/features/wallet/domain/top_up_refusal.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'samples.dart';

final _manual = PaymentMethodDto.fromJson(methodJson({'id': 7, 'kind': 'manual'})).toDomain();
final _online = PaymentMethodDto.fromJson(methodJson({'id': 8, 'kind': 'automatic'})).toDomain();

RetailWallet _wallet({String? frozenAt}) =>
    RetailWalletDto.fromJson(walletJson(frozenAt: frozenAt)).toDomain() as RetailWallet;

void main() {
  late TestApp app;
  late ProviderSubscription<ActionState<TopUpStart>> form;

  setUp(() async {
    app = TestApp();
    await app.signIn(AccountFamily.store);
    form = app.container.listen(topUpFormProvider, (_, _) {});
  });

  Future<TopUpStart?> send({String amount = '50', PaymentMethod? method, RetailWallet? wallet}) => app.container
      .read(topUpFormProvider.notifier)
      .send(wallet: wallet ?? _wallet(), method: method ?? _manual, amount: amount);

  Failure failure() => app.container.read(topUpFormProvider).failure!;

  List<String> keys() => [for (final request in app.api.sent('POST', topUpsRoute)) request.headers['idempotency-key']!];

  test('a manual method creates the top-up and shows it with its instructions', () async {
    app.api.reply('POST', topUpsRoute, topUpJson());
    final start = await send(amount: '50.5');
    expect(start, isA<TopUpCreated>());
    expect(start!.topUp.instructions, isNotEmpty);
    final request = app.api.sent('POST', topUpsRoute).single;
    expect(request.body, {'amount': '50.5000', 'gatewayId': 7});
    expect(request.headers['idempotency-key'], isNotEmpty);
    expect(app.launcher.tabs, isEmpty);
  });

  test('an online method opens its payment page and follows the payment', () async {
    app.api.reply('POST', topUpsRoute, onlineTopUpJson());
    app.api.reply('GET', topUpRoute, topUpJson(status: 'credited', kind: 'automatic'));
    final start = await send(method: _online);
    expect(start, isA<TopUpPaymentOpened>());
    expect(app.launcher.tabs, [Uri.parse('https://pay.example.com/session/abc')]);
    await pumpEventQueue();
    expect(app.api.sent('GET', topUpRoute), hasLength(1));
    expect(app.container.read(returnCheckProvider(42)), isA<PaymentCredited>());
  });

  test('an address that is not of the web is never opened', () async {
    app.api.reply('POST', topUpsRoute, onlineTopUpJson('javascript:alert(1)'));
    final start = await send(method: _online);
    expect(start, isA<TopUpPaymentNotOpened>());
    expect(start!.topUp.id, 42);
    expect(app.launcher.tabs, isEmpty);
    await pumpEventQueue();
    expect(app.api.sent('GET', topUpRoute), isEmpty);
  });

  test('a page the device cannot open is said, with the top-up', () async {
    app.launcher.succeeds = false;
    app.api.reply('POST', topUpsRoute, onlineTopUpJson());
    expect(await send(method: _online), isA<TopUpPaymentNotOpened>());
    await pumpEventQueue();
    expect(app.api.sent('GET', topUpRoute), isEmpty);
  });

  test(
    'a form that is closed before its answer opens nothing, and the balance on screen is still read again',
    () async {
      app.api.reply('GET', walletRoute, walletJson());
      app.watch(walletProvider);
      final answer = Completer<FakeReply>();
      app.api.on('POST', topUpsRoute, (_) => answer.future);
      final sending = send(method: _online);
      await pumpEventQueue();
      form.close();
      await pumpEventQueue();
      answer.complete(FakeReply(201, onlineTopUpJson()));
      expect(await sending, isNull);
      await pumpEventQueue();
      expect(app.launcher.tabs, isEmpty);
      expect(app.api.sent('GET', walletRoute), hasLength(2));
    },
  );

  test('two taps send once', () async {
    final answer = Completer<FakeReply>();
    app.api.on('POST', topUpsRoute, (_) => answer.future);
    final first = send();
    final second = send();
    expect(await second, isNull);
    answer.complete(FakeReply(201, topUpJson()));
    expect(await first, isA<TopUpCreated>());
    expect(app.api.sent('POST', topUpsRoute), hasLength(1));
  });

  test('the same amount and method keep their key after a lost connection; a change takes a new one', () async {
    app.api.on('POST', topUpsRoute, (_) => FakeReply.unreachable());
    expect(await send(), isNull);
    expect(failure(), isA<NetworkFailure>());
    await send(amount: '50.00');
    await send(amount: '60');
    await send(amount: '60', method: PaymentMethodDto.fromJson(methodJson({'id': 9})).toDomain());
    expect(keys()[0], keys()[1]);
    expect(keys().toSet(), hasLength(3));
  });

  test('a success forgets the key: the next one is another top-up on purpose', () async {
    app.api.reply('POST', topUpsRoute, topUpJson());
    await send();
    await send();
    expect(keys().toSet(), hasLength(2));
  });

  test('a key in use keeps it, a key used for another request gets a new one', () async {
    app.api.problem('POST', topUpsRoute, 409, 'IDEMPOTENCY_IN_PROGRESS');
    app.api.problem('POST', topUpsRoute, 409, 'IDEMPOTENCY_KEY_REUSED');
    app.api.problem('POST', topUpsRoute, 502, 'GATEWAY_ERROR');
    await send();
    await send();
    await send();
    expect(keys()[0], keys()[1]);
    expect(keys()[2], isNot(keys()[1]));
  });

  test('what is sure to be refused is not sent, and each input says why', () async {
    await app.container.read(topUpFormProvider.notifier).send(wallet: _wallet(), method: null, amount: '1,000');
    expect((failure() as ValidationFailure).fields.map((field) => (field.field, field.code)), [
      ('gatewayId', 'required'),
      ('amount', 'amount_shape'),
    ]);
    await send(amount: '2');
    final refusal = topUpRefusals(failure(), TopUpAction.create, method: _manual, limits: _wallet().limits).single;
    expect(refusal.text, startsWith('The smallest top-up is'));
    expect(app.api.sent('POST', topUpsRoute), isEmpty);
  });

  test('a balance on hold takes no online method, a bank transfer still works', () async {
    app.api.reply('POST', topUpsRoute, topUpJson());
    final held = _wallet(frozenAt: '2026-11-01T12:00:00.000Z');
    expect(await send(method: _online, wallet: held), isNull);
    expect((failure() as ValidationFailure).fields.single.code, 'unavailable');
    expect(app.api.sent('POST', topUpsRoute), isEmpty);
    expect(await send(wallet: held), isA<TopUpCreated>());
  });

  test('a refusal of the API stays under its input, and the wallet is read again', () async {
    app.api.reply('GET', walletRoute, walletJson());
    app.watch(walletProvider);
    await pumpEventQueue();
    app.api.problem('POST', topUpsRoute, 422, 'VALIDATION_FAILED', errors: [(field: 'amount', code: 'max_balance')]);
    await send();
    final refusal = topUpRefusals(failure(), TopUpAction.create, limits: _wallet().limits).single;
    expect(refusal.field, 'amount');
    await pumpEventQueue();
    expect(app.api.sent('GET', walletRoute), hasLength(2));
  });

  test('a success reads the wallet and the newest top-ups again', () async {
    app.api.reply('GET', walletRoute, walletJson());
    app.api.example('GET', topUpsRoute);
    app.watch(walletProvider);
    app.watch(latestTopUpsProvider);
    await pumpEventQueue();
    app.api.reply('POST', topUpsRoute, topUpJson());
    await send();
    await pumpEventQueue();
    expect(app.api.sent('GET', walletRoute), hasLength(2));
    expect(app.api.sent('GET', topUpsRoute), hasLength(2));
  });

  test('a lost answer reads the wallet and the newest top-ups again, also when the form was closed', () async {
    app.api.reply('GET', walletRoute, walletJson());
    app.api.example('GET', topUpsRoute);
    app.watch(walletProvider);
    app.watch(latestTopUpsProvider);
    await pumpEventQueue();
    app.api.on('POST', topUpsRoute, (_) => FakeReply.unreachable());
    await send();
    await pumpEventQueue();
    expect(app.api.sent('GET', walletRoute), hasLength(2));
    expect(app.api.sent('GET', topUpsRoute), hasLength(2));

    final answer = Completer<FakeReply>();
    app.api.on('POST', topUpsRoute, (_) => answer.future);
    final sending = send();
    await pumpEventQueue();
    form.close();
    await pumpEventQueue();
    answer.complete(FakeReply.unreachable());
    await sending;
    await pumpEventQueue();
    expect(app.api.sent('GET', walletRoute), hasLength(3));
    expect(app.api.sent('GET', topUpsRoute), hasLength(3));
  });

  group('after a lost answer', () {
    /// The wallet as it looks once the top-up of the lost answer counts: no other one fits in today.
    RetailWallet full() =>
        RetailWalletDto.fromJson(walletJson(limits: {'topUpsLeftToday': 0})).toDomain() as RetailWallet;

    test(
      'the same top-up is sent once more although the wallet now takes no other, and is told by its answer',
      () async {
        app.api
          ..on('POST', topUpsRoute, (_) => FakeReply.unreachable())
          ..reply('POST', topUpsRoute, topUpJson());
        expect(await send(), isNull);
        expect(await send(amount: '50.00', wallet: full()), isA<TopUpCreated>());
        expect(keys(), hasLength(2));
        expect(keys().toSet(), hasLength(1));

        // That was its answer: the next one is a new top-up, and none fits in.
        expect(await send(wallet: full()), isNull);
        expect((failure() as ValidationFailure).fields.single.code, 'daily_count');
        expect(keys(), hasLength(2));
      },
    );

    test('another amount or method is checked as ever', () async {
      app.api.on('POST', topUpsRoute, (_) => FakeReply.unreachable());
      await send();
      await send(amount: '60', wallet: full());
      expect((failure() as ValidationFailure).fields.single.code, 'daily_count');
      await send(
        method: _online,
        wallet: _wallet(frozenAt: '2026-11-01T12:00:00.000Z'),
      );
      expect((failure() as ValidationFailure).fields.single.code, 'unavailable');
      expect(keys(), hasLength(1));
    });

    test('being asked to slow down says nothing about it: the same top-up still goes again', () async {
      app.api
        ..on('POST', topUpsRoute, (_) => FakeReply.unreachable())
        ..problem('POST', topUpsRoute, 429, 'RATE_LIMITED')
        ..reply('POST', topUpsRoute, topUpJson());
      await send();
      await send(wallet: full());
      expect((failure() as ApiFailure).isRateLimited, isTrue);
      expect(await send(wallet: full()), isA<TopUpCreated>());
      expect(keys(), hasLength(3));
      expect(keys().toSet(), hasLength(1));
    });

    test('and so is the first one once another was sent: that one took its key', () async {
      app.api
        ..on('POST', topUpsRoute, (_) => FakeReply.unreachable())
        ..problem('POST', topUpsRoute, 429, 'RATE_LIMITED');
      await send();
      await send(amount: '60');
      expect(keys().toSet(), hasLength(2));
      await send(wallet: full());
      expect((failure() as ValidationFailure).fields.single.code, 'daily_count');
      expect(keys(), hasLength(2));
    });

    test('a refusal of the same top-up ends that', () async {
      app.api
        ..on('POST', topUpsRoute, (_) => FakeReply.unreachable())
        ..problem('POST', topUpsRoute, 422, 'VALIDATION_FAILED', errors: [(field: 'amount', code: 'daily_count')]);
      await send();
      await send(wallet: full());
      expect(keys(), hasLength(2));
      await send(wallet: full());
      expect((failure() as ValidationFailure).fields.single.code, 'daily_count');
      expect(keys(), hasLength(2));
    });
  });

  test('a sign-out on the way leaves nothing and opens nothing', () async {
    final answer = Completer<FakeReply>();
    app.api.on('POST', topUpsRoute, (_) => answer.future);
    final sending = send(method: _online);
    await pumpEventQueue();
    await signOut(app);
    answer.complete(FakeReply(201, onlineTopUpJson()));
    expect(await sending, isNull);
    await pumpEventQueue();
    expect(app.launcher.tabs, isEmpty);
    expect(app.container.read(topUpFormProvider).failure, isNull);
    expect(app.api.sent('GET', topUpRoute), isEmpty);
  });

  test('a merchant account sends nothing', () async {
    final merchant = TestApp();
    await merchant.signIn(AccountFamily.client);
    merchant.watch(topUpFormProvider);
    await merchant.container.read(topUpFormProvider.notifier).send(wallet: _wallet(), method: _manual, amount: '50');
    expect(merchant.container.read(topUpFormProvider).failure!.code, ApiCodes.rankNotAllowed);
    expect(merchant.api.sent('POST', topUpsRoute), isEmpty);
  });
}
