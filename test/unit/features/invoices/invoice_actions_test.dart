import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/invoices/application/invoices_controllers.dart';
import 'package:imei_hub/features/invoices/data/invoice_dto.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/data/payment_method_dto.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import '../wallet/samples.dart' show signOut;
import 'samples.dart';

final _bank = PaymentMethodDto.fromJson(methodJson()).toDomain();
final _other = PaymentMethodDto.fromJson(methodJson({'id': 4})).toDomain();

InvoiceDetail _detail({bool gateway = true}) => InvoiceDetailDto.fromJson(detailJson(gateway: gateway)).toDomain();

void main() {
  late TestApp app;
  late ProviderSubscription<ActionState<InvoiceStart>> form;
  late ProviderSubscription<ActionState<InvoicePayment>> sheet;

  setUp(() async {
    app = TestApp();
    await app.signIn(AccountFamily.client);
    form = app.container.listen(invoiceFormProvider, (_, _) {});
    sheet = app.container.listen(invoiceReceiptProvider(312), (_, _) {});
  });

  Future<InvoiceStart?> create({String amount = '250', PaymentMethod? method}) =>
      app.container.read(invoiceFormProvider.notifier).send(method: method ?? _bank, amount: amount);

  Future<InvoicePayment?> sendReceipt({
    InvoiceDetail? invoice,
    int? fileId = 5,
    String reference = '',
    int? methodId,
  }) => app.container
      .read(invoiceReceiptProvider(312).notifier)
      .send(invoice ?? _detail(), fileId: fileId, reference: reference, methodId: methodId);

  List<String> keys() => [
    for (final request in app.api.sent('POST', invoicesRoute)) request.headers['idempotency-key']!,
  ];

  Failure formFailure() => app.container.read(invoiceFormProvider).failure!;

  group('a new invoice', () {
    test('of a manual method is shown, with a key and the amount of four decimals', () async {
      app.api.reply('POST', invoicesRoute, createdJson());
      final start = await create();
      expect(start, isA<InvoiceCreated>());
      expect(start!.detail.invoice.id, 312);
      final request = app.api.sent('POST', invoicesRoute).single;
      expect(request.body, {'amount': '250.0000', 'gatewayId': 3});
      expect(request.headers['idempotency-key'], isNotEmpty);
      expect(app.launcher.tabs, isEmpty);
    });

    test('of an online method goes to its payment page', () async {
      app.api.reply('POST', invoicesRoute, createdJson(paymentUrl: 'https://pay.example.com/session/abc'));
      expect(await create(), isA<InvoicePaymentOpened>());
      expect(app.launcher.tabs, [Uri.parse('https://pay.example.com/session/abc')]);
    });

    test('never follows an address that is not of the web', () async {
      for (final url in ['javascript:alert(1)', 'data:text/html,x', 'not a url']) {
        app.api.reply('POST', invoicesRoute, createdJson(paymentUrl: url));
        expect(await create(), isA<InvoicePaymentNotOpened>(), reason: url);
      }
      expect(app.launcher.tabs, isEmpty);
    });

    test('keeps the key while the same request still runs or the connection is lost', () async {
      app.api.problem('POST', invoicesRoute, 409, 'IDEMPOTENCY_IN_PROGRESS');
      app.api.on('POST', invoicesRoute, (_) => FakeReply.unreachable());
      await create();
      await create();
      await create();
      expect(keys().toSet(), hasLength(1));
      expect(formFailure(), isA<NetworkFailure>());
    });

    test('has a key of its own after a success: the next one is another invoice on purpose', () async {
      app.api.reply('POST', invoicesRoute, createdJson());
      await create();
      await create();
      expect(keys().toSet(), hasLength(2));
    });

    test('two taps make one invoice', () async {
      final answer = Completer<FakeReply>();
      app.api.on('POST', invoicesRoute, (_) => answer.future);
      final first = create();
      expect(await create(), isNull);
      answer.complete(FakeReply(201, createdJson()));
      expect(await first, isNotNull);
      expect(app.api.sent('POST', invoicesRoute), hasLength(1));
    });

    test('is not sent for an amount the method refuses, or without a method', () async {
      await create(amount: '10');
      expect((formFailure() as ValidationFailure).fields.single.code, 'min');
      await create(amount: '1,000');
      expect((formFailure() as ValidationFailure).fields.single.code, 'amount_shape');
      await app.container.read(invoiceFormProvider.notifier).send(method: null, amount: '');
      expect((formFailure() as ValidationFailure).fields.map((field) => field.field), ['gatewayId', 'amount']);
      expect(app.api.sent('POST', invoicesRoute), isEmpty);
    });

    test('reads the list and the wallet again', () async {
      app.api.reply('GET', invoicesRoute, [invoiceJson()]);
      app.api.reply('GET', '/client/wallet', contractRoute('GET', '/client/wallet').example);
      app.watch(invoicesProvider);
      app.watch(walletProvider);
      await pumpEventQueue();
      app.api.reply('POST', invoicesRoute, createdJson());
      await create();
      await pumpEventQueue();
      expect(app.api.sent('GET', invoicesRoute), hasLength(2));
      expect(app.api.sent('GET', '/client/wallet'), hasLength(2));
    });

    test('whose form is closed before the answer opens nothing, and the list on screen is read again', () async {
      app.api.reply('GET', invoicesRoute, [invoiceJson()]);
      app.watch(invoicesProvider);
      await pumpEventQueue();
      final answer = Completer<FakeReply>();
      app.api.on('POST', invoicesRoute, (_) => answer.future);
      final creating = create();
      await pumpEventQueue();
      form.close();
      await pumpEventQueue();
      answer.complete(FakeReply(201, createdJson(paymentUrl: 'https://pay.example.com/x')));
      expect(await creating, isNull);
      await pumpEventQueue();
      expect(app.launcher.tabs, isEmpty);
      expect(app.api.sent('GET', invoicesRoute), hasLength(2));
    });

    test('whose answer is lost reads the list and the wallet again, also when the form was closed', () async {
      app.api.reply('GET', invoicesRoute, [invoiceJson()]);
      app.api.reply('GET', '/client/wallet', contractRoute('GET', '/client/wallet').example);
      app.watch(invoicesProvider);
      app.watch(walletProvider);
      await pumpEventQueue();
      app.api.on('POST', invoicesRoute, (_) => FakeReply.unreachable());
      await create();
      await pumpEventQueue();
      expect(app.api.sent('GET', invoicesRoute), hasLength(2));
      expect(app.api.sent('GET', '/client/wallet'), hasLength(2));

      final answer = Completer<FakeReply>();
      app.api.on('POST', invoicesRoute, (_) => answer.future);
      final creating = create();
      await pumpEventQueue();
      form.close();
      await pumpEventQueue();
      answer.complete(FakeReply.unreachable());
      await creating;
      await pumpEventQueue();
      expect(app.api.sent('GET', invoicesRoute), hasLength(3));
      expect(app.api.sent('GET', '/client/wallet'), hasLength(3));
    });

    group('after a lost answer', () {
      /// Creates an invoice whose answer never comes. The [next] answers are for what is sent after it.
      Future<void> lose(TestApp app, List<FakeReply> next) async {
        app.api.on('POST', invoicesRoute, (_) => FakeReply.unreachable());
        for (final answer in next) {
          app.api.on('POST', invoicesRoute, (_) => answer);
        }
        await create();
        expect(formFailure(), isA<NetworkFailure>());
      }

      FakeReply created([Map<String, Object?> changes = const {}, String? paymentUrl]) =>
          FakeReply(201, {'invoice': invoiceJson(changes), 'paymentUrl': ?paymentUrl});

      test('takes the same key for whatever is asked for next: the API creates it only once', () async {
        await lose(app, [FakeReply.unreachable()]);
        await create(amount: '300');
        await create(amount: '300', method: _other);
        await create();
        expect(keys(), hasLength(4));
        expect(keys().toSet(), hasLength(1));
      });

      test('takes it also in the next opening of the form and after the app was started again', () async {
        await lose(app, [FakeReply.unreachable()]);
        form.close();
        await pumpEventQueue();
        form = app.container.listen(invoiceFormProvider, (_, _) {});
        await create();
        expect(keys().toSet(), hasLength(1));
        final [lost, _] = keys();

        final kept = app.secureStore.values;
        app = TestApp();
        app.secureStore.values.addAll(kept);
        await app.signIn(AccountFamily.client);
        app.watch(invoiceFormProvider);
        app.api.reply('POST', invoicesRoute, createdJson());
        expect((await create())?.detail.invoice.id, 312);
        expect(keys(), [lost]);
      });

      test('has nothing to do with the invoices of another account', () async {
        await lose(app, [created()]);
        await signOut(app);
        await app.signIn(AccountFamily.client, account: {'id': 9001});
        expect(await create(), isA<InvoiceCreated>());
        expect(keys().toSet(), hasLength(2));
      });

      test(
        'says when the lost one was a different one and exists, and creates the next one only when asked again',
        () async {
          app.api.reply('GET', invoicesRoute, [invoiceJson()]);
          app.watch(invoicesProvider);
          await pumpEventQueue();
          await lose(app, [problemReply(409, ApiCodes.idempotencyKeyReused), created()]);
          await pumpEventQueue();
          final reads = app.api.sent('GET', invoicesRoute).length;
          expect(await create(amount: '300'), isNull);
          expect(formFailure().code, ApiCodes.idempotencyKeyReused);
          await pumpEventQueue();
          expect(app.api.sent('GET', invoicesRoute), hasLength(reads + 1));

          expect(await create(amount: '300'), isA<InvoiceCreated>());
          final [lost, refused, own] = keys();
          expect(refused, lost);
          expect(own, isNot(lost));
        },
      );

      test('creates a new one when the lost one was found and paid by now', () async {
        for (final status in ['paid', 'void']) {
          await lose(app, [
            created({'status': status}),
            created({'id': 313}),
          ]);
          expect((await create())?.detail.invoice.id, 313, reason: status);
          final [lost, replayed, own] = keys().sublist(keys().length - 3);
          expect(replayed, lost);
          expect(own, isNot(lost));
        }
      });

      test('opens the payment page of the lost one for a day, then creates a new one', () async {
        const page = 'https://pay.example.com/session/abc';
        final made = DateTime.utc(2026, 12, 22);
        final first = {'createdAt': made.toIso8601String()};
        for (final (age, id) in const [(Duration(hours: 23), 312), (Duration(hours: 25), 313)]) {
          app = TestApp(clock: () => made.add(age));
          await app.signIn(AccountFamily.client);
          app.watch(invoiceFormProvider);
          await lose(app, [
            created(first, page),
            created({'id': 313}, page),
          ]);
          final start = await create();
          expect(start, isA<InvoicePaymentOpened>());
          expect(start!.detail.invoice.id, id);
        }
      });
    });

    test('a sign-out on the way opens nothing', () async {
      final answer = Completer<FakeReply>();
      app.api.on('POST', invoicesRoute, (_) => answer.future);
      final creating = create();
      await pumpEventQueue();
      await signOut(app);
      answer.complete(FakeReply(201, createdJson(paymentUrl: 'https://pay.example.com/x')));
      expect(await creating, isNull);
      expect(app.launcher.tabs, isEmpty);
    });
  });

  group('a receipt', () {
    /// Puts the invoice on screen.
    Future<void> open() async {
      app.api.reply('GET', invoiceRoute, detailJson());
      app.watch(invoiceProvider(312));
      await pumpEventQueue();
    }

    void accept() => app.api.example('POST', receiptRoute);

    test('is sent without an idempotency key, and the invoice is read again', () async {
      await open();
      accept();
      expect(await sendReceipt(reference: ' TRX 1 '), isNotNull);
      final request = app.api.sent('POST', receiptRoute).single;
      expect(request.body, {'fileId': 5, 'reference': 'TRX 1'});
      expect(request.headers.containsKey('idempotency-key'), isFalse);
      await pumpEventQueue();
      expect(app.api.sent('GET', invoiceRoute), hasLength(2));
    });

    test('whose sheet is closed before the answer still reaches the invoice on screen', () async {
      await open();
      final answer = Completer<FakeReply>();
      app.api.on('POST', receiptRoute, (_) => answer.future);
      app.api.reply('GET', invoiceRoute, detailJson(status: 'paid'));
      final sending = sendReceipt();
      await pumpEventQueue();
      sheet.close();
      await pumpEventQueue();
      answer.complete(FakeReply(201, contractRoute('POST', receiptRoute).example));
      await sending;
      await pumpEventQueue();
      expect(app.container.read(invoiceProvider(312)).requireValue.invoice.status, InvoiceStatus.paid);
    });

    test('names the method only for an invoice without one', () async {
      accept();
      await sendReceipt(methodId: 9);
      await sendReceipt(invoice: _detail(gateway: false), methodId: 9);
      expect(app.api.sent('POST', receiptRoute).map((request) => request.body), [
        {'fileId': 5},
        {'fileId': 5, 'gatewayId': 9},
      ]);
    });

    test('needs a file, a short reference and, without a gateway, a method', () async {
      await sendReceipt(invoice: _detail(gateway: false), fileId: null, reference: 'x' * 65);
      final failure = app.container.read(invoiceReceiptProvider(312)).failure! as ValidationFailure;
      expect(failure.fields.map((field) => (field.field, field.code)), [
        ('fileId', 'required'),
        ('reference', 'too_long'),
        ('gatewayId', 'required'),
      ]);
      expect(app.api.sent('POST', receiptRoute), isEmpty);
    });

    test('two taps send once', () async {
      final answer = Completer<FakeReply>();
      app.api.on('POST', receiptRoute, (_) => answer.future);
      final first = sendReceipt();
      expect(await sendReceipt(), isNull);
      answer.complete(FakeReply(201, contractRoute('POST', receiptRoute).example));
      expect(await first, isNotNull);
      expect(app.api.sent('POST', receiptRoute), hasLength(1));
    });

    test('writes the digits of an Arabic keyboard as the API reads them', () async {
      accept();
      await sendReceipt(reference: '\u0661\u0662\u0663-\u06f4');
      expect(app.api.sent('POST', receiptRoute).single.body, {'fileId': 5, 'reference': '123-4'});
    });

    test('whose answer is lost reads the invoice again, and fails when it shows no new payment', () async {
      app.api.reply('GET', invoiceRoute, detailJson(payments: ['rejected']));
      app.watch(invoiceProvider(312));
      await pumpEventQueue();
      app.api.on('POST', receiptRoute, (_) => FakeReply.unreachable());
      final shown = app.container.read(invoiceProvider(312)).requireValue;
      expect(await sendReceipt(invoice: shown), isNull);
      expect(app.container.read(invoiceReceiptProvider(312)).failure, isA<NetworkFailure>());
      expect(app.api.sent('GET', invoiceRoute), hasLength(2));
    });

    test('whose answer is lost has arrived when the invoice shows its payment', () async {
      app.api.reply('GET', invoiceRoute, detailJson(payments: ['rejected']));
      app.watch(invoiceProvider(312));
      await pumpEventQueue();
      app.api
        ..on('POST', receiptRoute, (_) => FakeReply.unreachable())
        ..reply('GET', invoiceRoute, detailJson(payments: ['rejected', 'pending']));
      final shown = app.container.read(invoiceProvider(312)).requireValue;
      expect((await sendReceipt(invoice: shown))?.id, 8802);
      expect(app.container.read(invoiceReceiptProvider(312)).failure, isNull);
      expect(app.container.read(invoiceProvider(312)).requireValue.isAwaitingReview, isTrue);
    });

    test('whose answer is lost stays a failure while the invoice cannot be read either', () async {
      await open();
      app.api
        ..on('POST', receiptRoute, (_) => FakeReply.unreachable())
        ..problem('GET', invoiceRoute, 500, 'INTERNAL_ERROR');
      expect(await sendReceipt(), isNull);
      expect(app.container.read(invoiceReceiptProvider(312)).failure, isA<NetworkFailure>());
    });

    test('whose answer is lost says nothing to whoever signs in meanwhile', () async {
      await open();
      final read = Completer<FakeReply>();
      app.api
        ..on('POST', receiptRoute, (_) => FakeReply.unreachable())
        ..on('GET', invoiceRoute, (_) => read.future);
      final sending = sendReceipt();
      await pumpEventQueue();
      await signOut(app);
      read.complete(FakeReply(200, detailJson(payments: ['pending'])));
      expect(await sending, isNull);
      expect(app.container.read(invoiceReceiptProvider(312)).failure, isNull);
    });

    test('on a conflict the invoice is read again', () async {
      await open();
      app.api.problem('POST', receiptRoute, 409, 'CONFLICT');
      app.api.reply('GET', invoiceRoute, detailJson(status: 'paid'));
      expect(await sendReceipt(), isNull);
      await pumpEventQueue();
      expect(app.container.read(invoiceProvider(312)).requireValue.invoice.status, InvoiceStatus.paid);
    });

    test('a refused field is kept and nothing is read again', () async {
      await open();
      app.api.problem('POST', receiptRoute, 422, 'VALIDATION_FAILED', errors: [(field: 'fileId', code: 'invalid')]);
      await sendReceipt();
      final failure = app.container.read(invoiceReceiptProvider(312)).failure! as ApiFailure;
      expect(failure.field('fileId')!.code, 'invalid');
      await pumpEventQueue();
      expect(app.api.sent('GET', invoiceRoute), hasLength(1));
    });
  });
}
