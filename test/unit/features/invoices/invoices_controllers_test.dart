import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/invoices/application/invoices_controllers.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/invoices/domain/invoice_filter.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import '../wallet/samples.dart' show signOut;
import 'samples.dart';

void main() {
  late TestApp app;

  setUp(() => app = TestApp());

  test('the list reads 20 newest, and a filter starts it again', () async {
    app.api.reply('GET', invoicesRoute, [invoiceJson()], headers: {'x-total-count': '41'});
    await app.signIn(AccountFamily.client);
    app.watch(invoicesProvider);
    await pumpEventQueue();
    expect(app.api.sent('GET', invoicesRoute).single.query, {
      '_start': ['0'],
      '_end': ['20'],
      '_sort': ['createdAt'],
      '_order': ['desc'],
    });
    final invoice = app.container.read(invoicesProvider).requireValue.items.single;
    expect(
      (invoice.status, invoice.total, invoice.gatewayName),
      (InvoiceStatus.open, Money.parse('100', 'USD'), 'Bank transfer'),
    );

    app.container
        .read(invoiceFilterProvider.notifier)
        .choose(
          const InvoiceFilter(
            status: InvoiceStatus.voided,
            kind: InvoiceKind.topup,
            search: ' INV-2026 ',
            sort: InvoiceSort.totalDown,
          ),
        );
    await pumpEventQueue();
    expect(app.api.sent('GET', invoicesRoute).last.query, {
      '_start': ['0'],
      '_end': ['20'],
      '_sort': ['total'],
      '_order': ['desc'],
      'q': ['INV-2026'],
      'status': ['void'],
      'kind': ['topup'],
    });
  });

  test('counts each state with a list of one row, and a count that fails is unknown', () async {
    app.api.on('GET', invoicesRoute, (request) {
      return switch (request.query['status']!.single) {
        'open' => FakeReply(200, <Object>[], {'x-total-count': '3'}),
        'paid' => FakeReply(200, <Object>[], {'x-total-count': '12'}),
        _ => problemReply(500, 'INTERNAL_ERROR'),
      };
    });
    await app.signIn(AccountFamily.client);
    app.watch(invoiceCountsProvider);
    await pumpEventQueue();
    final counts = app.container.read(invoiceCountsProvider).requireValue;
    expect((counts.open, counts.paid, counts.voided), (3, 12, null));
    for (final request in app.api.sent('GET', invoicesRoute)) {
      expect(request.query['_start'], ['0']);
      expect(request.query['_end'], ['1']);
    }
  });

  test('a count that fails later keeps its number, and a read with none is reported', () async {
    var totals = <String, int?>{'open': 3, 'paid': 12, 'void': 1};
    app.api.on('GET', invoicesRoute, (request) {
      final total = totals[request.query['status']!.single];
      return total == null
          ? problemReply(500, 'INTERNAL_ERROR')
          : FakeReply(200, <Object>[], {'x-total-count': '$total'});
    });
    await app.signIn(AccountFamily.client);
    app.watch(invoiceCountsProvider);
    await pumpEventQueue();
    final controller = app.container.read(invoiceCountsProvider.notifier);
    (int?, int?, int?) shown() {
      final counts = app.container.read(invoiceCountsProvider).requireValue;
      return (counts.open, counts.paid, counts.voided);
    }

    totals = {'open': null, 'paid': 13, 'void': null};
    expect(await controller.refresh(), isNull);
    expect(shown(), (3, 13, 1));

    totals = {};
    expect((await controller.refresh())?.code, 'INTERNAL_ERROR');
    expect(shown(), (3, 13, 1));
  });

  test('leaving the screen while the counts are read is silent', () async {
    final answer = Completer<FakeReply>();
    app.api.on('GET', invoicesRoute, (_) => answer.future);
    await app.signIn(AccountFamily.client);
    final screen = app.container.listen(invoiceCountsProvider, (_, _) {});
    await pumpEventQueue();
    screen.close();
    await pumpEventQueue();
    answer.complete(FakeReply(200, <Object>[], {'x-total-count': '3'}));
    await pumpEventQueue();
    expect(app.api.sent('GET', invoicesRoute), hasLength(3));
  });

  test('a sign-out while the counts are read leaves none', () async {
    final answer = Completer<FakeReply>();
    app.api.on('GET', invoicesRoute, (_) => answer.future);
    await app.signIn(AccountFamily.client);
    app.watch(invoiceCountsProvider);
    await pumpEventQueue();
    await signOut(app);
    answer.complete(FakeReply(200, <Object>[], {'x-total-count': '3'}));
    await pumpEventQueue();
    expect(app.container.read(invoiceCountsProvider).value, isNull);
  });

  test('one invoice has its payments', () async {
    app.api.reply('GET', invoiceRoute, detailJson(payments: ['pending']));
    await app.signIn(AccountFamily.client);
    app.watch(invoiceProvider(312));
    await pumpEventQueue();
    final detail = app.container.read(invoiceProvider(312)).requireValue;
    expect(detail.payments.single.status, PaymentStatus.pending);
    expect(detail.payments.single.receiptFileId, 9101);
    expect(app.api.sent('GET', invoiceRoute).single.path, '/client/invoices/312');
  });

  test('an invoice reads itself again while a receipt is checked, and says when it was rejected', () {
    fakeAsync((time) {
      app.api
        ..reply('GET', invoicesRoute, [invoiceJson()])
        ..reply('GET', invoiceRoute, detailJson());
      app.signIn(AccountFamily.client).ignore();
      time.elapse(const Duration(seconds: 1));
      app.watch(invoicesProvider);
      app.watch(invoiceProvider(312));
      time.elapse(const Duration(minutes: 5));
      expect(app.api.sent('GET', invoiceRoute), hasLength(1), reason: 'nobody checks anything');
      app.api
        ..reply('GET', invoiceRoute, detailJson(payments: ['pending']))
        ..reply('GET', invoiceRoute, detailJson(payments: ['pending']))
        ..reply('GET', invoiceRoute, detailJson(status: 'void', payments: ['rejected']));
      app.container.read(invoiceProvider(312).notifier).refresh().ignore();
      time.elapse(const Duration(seconds: 31));
      expect(app.api.sent('GET', invoiceRoute), hasLength(3));
      expect(app.api.sent('GET', invoicesRoute), hasLength(1));
      time.elapse(const Duration(seconds: 30));
      expect(app.container.read(invoiceProvider(312)).requireValue.invoice.status, InvoiceStatus.voided);
      expect(app.api.sent('GET', invoicesRoute), hasLength(2), reason: 'the list shows it as open');
      time.elapse(const Duration(minutes: 5));
      expect(app.api.sent('GET', invoiceRoute), hasLength(4));
    });
  });

  test('the list, the counts and the invoice are read again after a movement of money', () {
    fakeAsync((time) {
      app.api.reply('GET', invoicesRoute, [invoiceJson()]);
      app.api.reply('GET', invoiceRoute, detailJson());
      app.signIn(AccountFamily.client).ignore();
      time.elapse(const Duration(seconds: 1));
      app.watch(invoicesProvider);
      app.watch(invoiceCountsProvider);
      app.watch(invoiceProvider(312));
      time.elapse(const Duration(seconds: 1));
      app.container.read(liveBusProvider).add(const LiveNotice(category: 'billing'));
      time.elapse(const Duration(seconds: 5));
      expect(app.api.sent('GET', invoicesRoute), hasLength(8));
      expect(app.api.sent('GET', invoiceRoute), hasLength(2));
    });
  });

  test('a movement of money reads every loaded invoice again, so the list keeps its length', () {
    fakeAsync((time) {
      final rows = [
        for (var id = 90; id > 0; id--) {...invoiceJson(), 'id': id},
      ];
      app.api.on('GET', invoicesRoute, (request) => pageOf(rows, request));
      app.signIn(AccountFamily.client).ignore();
      time.elapse(const Duration(seconds: 1));
      app.watch(invoicesProvider);
      time.elapse(const Duration(seconds: 1));
      app.container.read(invoicesProvider.notifier).loadMore().ignore();
      time.elapse(const Duration(seconds: 1));
      rows.insert(0, {...invoiceJson(), 'id': 91});
      app.container.read(liveBusProvider).add(const LiveNotice(category: 'billing'));
      time.elapse(const Duration(seconds: 5));
      final list = app.container.read(invoicesProvider).requireValue;
      expect([for (final invoice in list.items) invoice.id], [for (var id = 91; id > 51; id--) id]);
      expect(app.api.sent('GET', invoicesRoute), hasLength(3));
    });
  });

  test('a retail account asks nothing of the portal', () async {
    await app.signIn(AccountFamily.store);
    app.watch(invoicesProvider);
    app.watch(invoiceCountsProvider);
    app.watch(invoiceProvider(312));
    app.watch(invoiceFormProvider);
    app.watch(invoiceReceiptProvider(312));
    await app.container.read(invoiceFormProvider.notifier).send(method: null, amount: '50');
    await pumpEventQueue();
    for (final state in [
      app.container.read(invoicesProvider),
      app.container.read(invoiceCountsProvider),
      app.container.read(invoiceProvider(312)),
    ]) {
      expect((state.error! as ApiFailure).code, ApiCodes.rankNotAllowed);
    }
    expect(app.container.read(invoiceFormProvider).failure!.code, ApiCodes.rankNotAllowed);
    expect(app.api.requests.where((request) => request.path.startsWith('/client/invoices')), isEmpty);
  });

  test('nothing of the invoices stays after a sign-out', () async {
    app.api.reply('GET', invoicesRoute, [invoiceJson()]);
    app.api.reply('GET', invoiceRoute, detailJson());
    await app.signIn(AccountFamily.client);
    app.watch(invoicesProvider);
    app.watch(invoiceProvider(312));
    app.watch(invoiceFilterProvider);
    app.container.read(invoiceFilterProvider.notifier).choose(const InvoiceFilter(search: 'INV'));
    await pumpEventQueue();
    await signOut(app);
    expect(app.container.read(invoicesProvider).value, isNull);
    expect(app.container.read(invoiceProvider(312)).value, isNull);
    expect(app.container.read(invoiceFilterProvider), const InvoiceFilter());
  });
}
