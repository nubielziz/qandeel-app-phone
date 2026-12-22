import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/wallet/application/statement_controllers.dart';
import 'package:imei_hub/features/wallet/domain/statement.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'samples.dart';

const _retail = '/store/v1/me/wallet/statement';
const _merchant = '/client/wallet/statement';

Map<String, Object?> _line(int id, {String memo = 'Note of staff', int? orderId}) => {
  'id': id,
  'transactionId': id,
  'kind': 'adjustment',
  'memo': memo,
  'orderId': orderId,
  'amount': '-5.0000',
  'balanceAfter': '45.0000',
  'createdAt': '2026-11-10T09:30:00.000Z',
};

void main() {
  late TestApp app;

  setUp(() => app = TestApp());

  group('a range of days', () {
    StatementRange range(String? from, String? to) => StatementRange(from: from, to: to);

    test('keeps real calendar days, also the same day twice and one end only', () {
      expect(
        (range('2026-11-01', '2026-11-13').from, range('2026-11-01', '2026-11-13').to),
        ('2026-11-01', '2026-11-13'),
      );
      expect(range('2026-11-05', '2026-11-05').issue, isNull);
      expect(range('2026-11-05', null).to, isNull);
      expect(range(null, '2026-11-05').from, isNull);
    });

    test('drops what is no day of the calendar', () {
      for (final text in ['2026-02-30', 'tomorrow', '2026-13-01', '20261101', '2026-11-1', '']) {
        expect(range(text, null).from, isNull, reason: text);
      }
    });

    test('a start after the end is a problem of its own', () {
      expect(range('2026-11-13', '2026-11-01').issue, const FieldIssue('invalid_range'));
    });

    test('runs from the first millisecond to the last one, in UTC', () {
      expect(range('2026-11-01', '2026-11-13').filters, {
        'createdAt_gte': '2026-11-01T00:00:00.000Z',
        'createdAt_lte': '2026-11-13T23:59:59.999Z',
      });
      expect(StatementRange.all().filters.values, everyElement(isNull));
    });
  });

  test('a kind has the name of its family, and a new one is written from its word', () {
    expect(statementKindName(AccountFamily.store, 'deposit'), 'Top-up');
    expect(statementKindName(AccountFamily.client, 'deposit'), 'Deposit');
    expect(statementKindName(AccountFamily.store, 'chargeback'), 'Reversed payment');
    expect(statementKindName(AccountFamily.client, 'order_release'), 'Order refund');
    expect(statementKindName(AccountFamily.store, 'order_hold'), 'Order hold');
  });

  test('a retail statement never carries the memo and names the order of a line', () async {
    app.api.reply('GET', _retail, [_line(1, orderId: 12), _line(2)], headers: {'x-total-count': '2'});
    await app.signIn(AccountFamily.store);
    app.watch(statementProvider);
    await pumpEventQueue();
    final lines = app.container.read(statementProvider).requireValue.items;
    expect(lines.map((line) => line.memo), [null, null]);
    expect(lines.map((line) => line.orderName), ['SF-12', null]);
    expect(lines.first.amount, Money.parse('-5.0000', 'USD'));
    expect(app.api.sent('GET', _retail).single.query, {
      '_start': ['0'],
      '_end': ['25'],
    });
  });

  test('a range narrows the retail statement, and an inverted one asks for nothing', () async {
    app.api.reply('GET', _retail, [_line(1)], headers: {'x-total-count': '30'});
    await app.signIn(AccountFamily.store);
    app.watch(statementProvider);
    await pumpEventQueue();

    final range = app.container.read(statementRangeProvider.notifier);
    expect(range.choose(from: '2026-11-01', to: '2026-11-13'), isNull);
    await pumpEventQueue();
    expect(app.api.sent('GET', _retail).last.query['createdAt_gte'], ['2026-11-01T00:00:00.000Z']);
    expect(app.api.sent('GET', _retail).last.query['createdAt_lte'], ['2026-11-13T23:59:59.999Z']);

    await app.container.read(statementProvider.notifier).loadMore();
    expect(app.api.sent('GET', _retail).last.query['_start'], ['1']);
    expect(app.api.sent('GET', _retail).last.query['createdAt_gte'], ['2026-11-01T00:00:00.000Z']);

    final sent = app.api.sent('GET', _retail).length;
    expect(range.choose(from: '2026-11-13', to: '2026-11-01'), const FieldIssue('invalid_range'));
    await pumpEventQueue();
    expect(app.api.sent('GET', _retail), hasLength(sent));
    expect(app.container.read(statementRangeProvider), StatementRange(from: '2026-11-01', to: '2026-11-13'));
  });

  test('a merchant statement shows the memo, has no range and reads the portal route only', () async {
    app.api.reply('GET', _merchant, [_line(1, memo: 'Deposit by bank'), _line(2, memo: '')]..forEach(_withoutOrder));
    await app.signIn(AccountFamily.client);
    app.watch(statementRangeProvider);
    app.container.read(statementRangeProvider.notifier).choose(from: '2026-11-01');
    app.watch(statementProvider);
    await pumpEventQueue();
    final lines = app.container.read(statementProvider).requireValue.items;
    expect(lines.map((line) => line.memo), ['Deposit by bank', null]);
    expect(app.api.sent('GET', _merchant).single.query.keys, ['_start', '_end']);
    expect(app.api.sent('GET', _retail), isEmpty);
  });

  test('is read again as long as it is after a movement of money', () {
    fakeAsync((time) {
      var newest = 40;
      app.api.on('GET', _retail, (request) => pageOf([for (var id = newest; id > 0; id--) _line(id)], request));
      app.signIn(AccountFamily.store).ignore();
      time.flushMicrotasks();
      app.watch(statementProvider);
      time.elapse(const Duration(seconds: 1));
      app.container.read(statementProvider.notifier).loadMore().ignore();
      time.elapse(const Duration(seconds: 1));
      expect(app.container.read(statementProvider).requireValue.items, hasLength(40));

      newest = 41;
      app.container.read(liveBusProvider).add(const LiveNotice(category: 'payment'));
      time.elapse(const Duration(seconds: 5));
      expect(app.api.sent('GET', _retail), hasLength(3));
      expect(
        [for (final line in app.container.read(statementProvider).requireValue.items) line.id],
        [for (var id = 41; id > 1; id--) id],
      );
    });
  });

  test('the merchant takes the whole statement as a CSV file', () async {
    app.api.reply(
      'GET',
      _merchant,
      'id,amount\n1,5.0000\n',
      headers: {'content-type': 'text/csv', 'content-disposition': 'attachment; filename="account-statement.csv"'},
    );
    await app.signIn(AccountFamily.client);
    app.watch(statementExportProvider);
    final file = await app.container.read(statementExportProvider.notifier).export();
    expect(file!.name, 'account-statement.csv');
    expect(file.bytes, isNotEmpty);
    expect(app.api.sent('GET', _merchant).single.query, {
      'format': ['csv'],
    });
  });

  test('a CSV without a name is statement.csv', () async {
    app.api.reply('GET', _merchant, 'id\n');
    await app.signIn(AccountFamily.client);
    app.watch(statementExportProvider);
    expect((await app.container.read(statementExportProvider.notifier).export())!.name, 'statement.csv');
  });

  test('a retail account gets no CSV and nothing is sent', () async {
    await app.signIn(AccountFamily.store);
    app.watch(statementExportProvider);
    expect(await app.container.read(statementExportProvider.notifier).export(), isNull);
    final failure = app.container.read(statementExportProvider).failure! as ApiFailure;
    expect(failure.code, ApiCodes.rankNotAllowed);
    expect(app.api.sent('GET', _merchant), isEmpty);
    expect(app.container.read(statementExportProvider), isA<ActionFailed<Object?>>());
  });

  test('a sign-out during the download hands no file over', () async {
    final answer = Completer<FakeReply>();
    app.api.on('GET', _merchant, (_) => answer.future);
    await app.signIn(AccountFamily.client);
    app.watch(statementExportProvider);
    final export = app.container.read(statementExportProvider.notifier).export();
    await pumpEventQueue();
    await signOut(app);
    answer.complete(FakeReply(200, 'id\n1\n', {'content-type': 'text/csv'}));
    expect(await export, isNull);
    expect(app.container.read(statementExportProvider), isA<ActionIdle<Object?>>());
  });

  test('nothing of the statement stays after a sign-out', () async {
    app.api.reply('GET', _retail, [_line(1)]);
    await app.signIn(AccountFamily.store);
    app.watch(statementProvider);
    await pumpEventQueue();
    await signOut(app);
    expect(app.container.read(statementProvider).value, isNull);
    expect(app.api.sent('GET', _retail), hasLength(1));
  });
}

void _withoutOrder(Map<String, Object?> line) => line.remove('orderId');
