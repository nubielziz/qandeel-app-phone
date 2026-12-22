import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/wallet/application/top_up_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/top_up.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'samples.dart';

void main() {
  late TestApp app;

  setUp(() async {
    app = TestApp();
    await app.signIn(AccountFamily.store);
  });

  /// Puts the top-up 42 and the wallet on screen.
  Future<void> open() async {
    app.api.reply('GET', topUpRoute, topUpJson());
    app.api.reply('GET', walletRoute, walletJson());
    app.watch(topUpProvider(42));
    app.watch(walletProvider);
    app.watch(topUpReceiptProvider(42));
    app.watch(topUpCancelProvider(42));
    await pumpEventQueue();
  }

  Future<TopUp?> sendReceipt({int? fileId = 5, String reference = ''}) =>
      app.container.read(topUpReceiptProvider(42).notifier).send(fileId: fileId, reference: reference);

  Future<TopUp?> cancel() => app.container.read(topUpCancelProvider(42).notifier).cancel();

  TopUp shown() => app.container.read(topUpProvider(42)).requireValue;

  List<String> keys(String route) => [
    for (final request in app.api.sent('POST', route)) request.headers['idempotency-key']!,
  ];

  group('a receipt', () {
    test('is sent with its trimmed reference and a key; the answer is shown and the wallet read again', () async {
      await open();
      app.api.reply('POST', receiptRoute, topUpJson(status: 'in_review', changes: {'receiptUploaded': true}));
      await sendReceipt(reference: '  TRX 5521  ');
      final request = app.api.sent('POST', receiptRoute).single;
      expect(request.body, {'fileId': 5, 'reference': 'TRX 5521'});
      expect(request.headers['idempotency-key'], isNotEmpty);
      expect(shown().status, TopUpStatus.inReview);
      await pumpEventQueue();
      expect(app.api.sent('GET', walletRoute), hasLength(2));
    });

    test('without a reference sends the file only', () async {
      await open();
      app.api.reply('POST', receiptRoute, topUpJson(status: 'in_review'));
      await sendReceipt(reference: '   ');
      expect(app.api.sent('POST', receiptRoute).single.body, {'fileId': 5});
    });

    test('needs a file and at most 64 characters of reference', () async {
      await open();
      await sendReceipt(fileId: null, reference: 'x' * 65);
      final failure = app.container.read(topUpReceiptProvider(42)).failure! as ValidationFailure;
      expect(failure.fields.map((field) => (field.field, field.code)), [
        ('fileId', 'required'),
        ('reference', 'too_long'),
      ]);
      expect(app.api.sent('POST', receiptRoute), isEmpty);
      app.api.reply('POST', receiptRoute, topUpJson(status: 'in_review'));
      expect(await sendReceipt(reference: ' ${'x' * 64} '), isNotNull);
    });

    test('keeps its key for the same file and reference, takes a new one for another', () async {
      await open();
      app.api.on('POST', receiptRoute, (_) => FakeReply.unreachable());
      await sendReceipt();
      await sendReceipt();
      await sendReceipt(reference: 'TRX');
      expect(keys(receiptRoute)[0], keys(receiptRoute)[1]);
      expect(keys(receiptRoute)[2], isNot(keys(receiptRoute)[1]));
    });

    test('two taps send once', () async {
      await open();
      final answer = Completer<FakeReply>();
      app.api.on('POST', receiptRoute, (_) => answer.future);
      final first = sendReceipt();
      expect(await sendReceipt(), isNull);
      answer.complete(FakeReply(201, topUpJson(status: 'in_review')));
      expect(await first, isNotNull);
      expect(app.api.sent('POST', receiptRoute), hasLength(1));
    });

    test('a refused field is kept as it came', () async {
      await open();
      app.api.problem('POST', receiptRoute, 422, 'VALIDATION_FAILED', errors: [(field: 'fileId', code: 'taken')]);
      await sendReceipt();
      final failure = app.container.read(topUpReceiptProvider(42)).failure! as ApiFailure;
      expect(failure.field('fileId')!.code, 'taken');
      await pumpEventQueue();
      expect(app.api.sent('GET', topUpRoute), hasLength(1));
    });

    for (final code in ['CONFLICT', 'INVALID_TRANSITION']) {
      test('on $code the top-up moved on and is read again', () async {
        await open();
        app.api.problem('POST', receiptRoute, 409, code);
        app.api.reply('GET', topUpRoute, topUpJson(status: 'credited'));
        await sendReceipt();
        await pumpEventQueue();
        expect(shown().status, TopUpStatus.credited);
        expect(app.api.sent('GET', walletRoute), hasLength(2));
      });
    }

    test('that arrived although its answer is lost is no failure', () async {
      await open();
      app.api
        ..on('POST', receiptRoute, (_) => FakeReply.unreachable())
        ..reply('GET', topUpRoute, topUpJson(status: 'in_review', changes: {'receiptUploaded': true}));
      expect((await sendReceipt())?.status, TopUpStatus.inReview);
      expect(app.container.read(topUpReceiptProvider(42)).failure, isNull);
      await pumpEventQueue();
      expect(app.api.sent('GET', walletRoute), hasLength(2));
    });

    test('that did not arrive keeps its failure, also when the top-up cannot be read', () async {
      await open();
      app.api.on('POST', receiptRoute, (_) => FakeReply.unreachable());
      expect(await sendReceipt(), isNull);
      expect(app.container.read(topUpReceiptProvider(42)).failure, isA<NetworkFailure>());

      app.api.problem('GET', topUpRoute, 500, 'INTERNAL_ERROR');
      expect(await sendReceipt(), isNull);
      expect(app.container.read(topUpReceiptProvider(42)).failure, isA<NetworkFailure>());
      expect(keys(receiptRoute).toSet(), hasLength(1));
    });

    test('a key used for another request is forgotten', () async {
      await open();
      app.api.problem('POST', receiptRoute, 409, 'IDEMPOTENCY_KEY_REUSED');
      await sendReceipt();
      await sendReceipt();
      expect(keys(receiptRoute).toSet(), hasLength(2));
    });
  });

  group('a cancellation', () {
    test('has no body and a key of its own, and shows the answer', () async {
      await open();
      app.api.reply('POST', cancelRoute, topUpJson(status: 'cancelled'));
      await cancel();
      final request = app.api.sent('POST', cancelRoute).single;
      expect(request.rawBody, isEmpty);
      expect(request.headers['idempotency-key'], isNotEmpty);
      expect(shown().status, TopUpStatus.cancelled);
    });

    test('keeps its key while the answer is unknown', () async {
      await open();
      app.api.on('POST', cancelRoute, (_) => FakeReply.unreachable());
      await cancel();
      await cancel();
      expect(keys(cancelRoute).toSet(), hasLength(1));
      expect(shown().status, TopUpStatus.awaitingPayment);
    });

    test('whose answer is lost reads the top-up and the wallet again', () async {
      await open();
      app.api.on('POST', cancelRoute, (_) => FakeReply.unreachable());
      await cancel();
      await pumpEventQueue();
      expect(app.api.sent('GET', topUpRoute), hasLength(2));
      expect(app.api.sent('GET', walletRoute), hasLength(2));
    });

    test('that was done although its answer is lost is no failure', () async {
      await open();
      app.api
        ..on('POST', cancelRoute, (_) => FakeReply.unreachable())
        ..reply('GET', topUpRoute, topUpJson(status: 'cancelled'));
      expect((await cancel())?.status, TopUpStatus.cancelled);
      expect(app.container.read(topUpCancelProvider(42)).failure, isNull);
    });

    test('a top-up that moved on is read again', () async {
      await open();
      app.api.problem('POST', cancelRoute, 409, 'CONFLICT');
      app.api.reply('GET', topUpRoute, topUpJson(status: 'in_review'));
      await cancel();
      await pumpEventQueue();
      expect(shown().status, TopUpStatus.inReview);
    });

    test('whose sheet is closed before the answer still reaches the top-up on screen', () async {
      app.api.reply('GET', topUpRoute, topUpJson());
      app.watch(topUpProvider(42));
      final sheet = app.container.listen(topUpCancelProvider(42), (_, _) {});
      await pumpEventQueue();
      final answer = Completer<FakeReply>();
      app.api.on('POST', cancelRoute, (_) => answer.future);
      app.api.reply('GET', topUpRoute, topUpJson(status: 'cancelled'));
      final cancelling = cancel();
      await pumpEventQueue();
      sheet.close();
      await pumpEventQueue();
      answer.complete(FakeReply(200, topUpJson(status: 'cancelled')));
      await cancelling;
      await pumpEventQueue();
      expect(shown().status, TopUpStatus.cancelled);
    });

    test('a sign-out on the way leaves nothing', () async {
      await open();
      final answer = Completer<FakeReply>();
      app.api.on('POST', cancelRoute, (_) => answer.future);
      final cancelling = cancel();
      await pumpEventQueue();
      await signOut(app);
      answer.complete(FakeReply(200, topUpJson(status: 'cancelled')));
      expect(await cancelling, isNull);
      await pumpEventQueue();
      expect(app.container.read(topUpProvider(42)).value, isNull);
    });
  });

  group('the lists', () {
    test('the wallet has the ten newest', () async {
      app.api.example('GET', topUpsRoute, total: 40);
      app.watch(latestTopUpsProvider);
      await pumpEventQueue();
      expect(app.api.sent('GET', topUpsRoute).single.query, {
        '_start': ['0'],
        '_end': ['10'],
      });
      expect(app.container.read(latestTopUpsProvider).requireValue, isNotEmpty);
    });

    test('the whole list loads by page', () async {
      app.api.reply('GET', topUpsRoute, [topUpJson()], headers: {'x-total-count': '30'});
      app.api.reply(
        'GET',
        topUpsRoute,
        [
          topUpJson(changes: {'id': 43}),
        ],
        headers: {'x-total-count': '30'},
      );
      app.watch(topUpsProvider);
      await pumpEventQueue();
      await app.container.read(topUpsProvider.notifier).loadMore();
      expect(app.container.read(topUpsProvider).requireValue.items.map((topUp) => topUp.id), [42, 43]);
      expect(app.api.sent('GET', topUpsRoute).last.query, {
        '_start': ['1'],
        '_end': ['26'],
      });
    });

    test('keep every loaded row on screen after a movement of money and after an action', () {
      fakeAsync((time) {
        final rows = [
          for (var id = 90; id > 0; id--) topUpJson(changes: {'id': id}),
        ];
        app.api.on('GET', topUpsRoute, (request) => pageOf(rows, request));
        app.watch(topUpsProvider);
        time.elapse(const Duration(seconds: 1));
        app.container.read(topUpsProvider.notifier).loadMore().ignore();
        time.elapse(const Duration(seconds: 1));
        List<int> shown() => [for (final topUp in app.container.read(topUpsProvider).requireValue.items) topUp.id];
        expect(shown(), hasLength(50));

        rows.insert(0, topUpJson(changes: {'id': 91}));
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'wallet'));
        time.elapse(const Duration(seconds: 5));
        expect(shown(), [for (var id = 91; id > 41; id--) id]);

        rows.insert(0, topUpJson(changes: {'id': 92}));
        app.container.read(walletViewsProvider).refresh();
        time.elapse(const Duration(seconds: 1));
        expect(shown(), [for (var id = 92; id > 42; id--) id]);
        expect(app.api.sent('GET', topUpsRoute), hasLength(4));
      });
    });

    test('are read again after a movement of money, not after another event', () {
      fakeAsync((time) {
        app.api.example('GET', topUpsRoute);
        app.watch(latestTopUpsProvider);
        app.watch(topUpsProvider);
        time.elapse(const Duration(seconds: 1));
        final bus = app.container.read(liveBusProvider)..add(const LiveNotice(category: 'order'));
        time.elapse(const Duration(seconds: 5));
        expect(app.api.sent('GET', topUpsRoute), hasLength(2));
        bus.add(const LiveNotice(category: 'billing'));
        time.elapse(const Duration(seconds: 5));
        expect(app.api.sent('GET', topUpsRoute), hasLength(4));
      });
    });
  });

  test('a merchant account reads no top-up: a clear state and no request', () async {
    final merchant = TestApp();
    await merchant.signIn(AccountFamily.client);
    merchant.watch(latestTopUpsProvider);
    merchant.watch(topUpsProvider);
    merchant.watch(topUpProvider(42));
    merchant.watch(topUpCancelProvider(42));
    await merchant.container.read(topUpCancelProvider(42).notifier).cancel();
    await pumpEventQueue();
    for (final state in [
      merchant.container.read(latestTopUpsProvider),
      merchant.container.read(topUpsProvider),
      merchant.container.read(topUpProvider(42)),
    ]) {
      expect((state.error! as ApiFailure).code, ApiCodes.rankNotAllowed);
    }
    expect(merchant.container.read(topUpCancelProvider(42)).failure!.code, ApiCodes.rankNotAllowed);
    expect(merchant.api.requests.map((request) => request.path), ['/client/auth/me']);
  });
}
