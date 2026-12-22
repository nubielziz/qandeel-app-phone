import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/catalog/application/merchant_controllers.dart';
import 'package:imei_hub/features/catalog/domain/merchant_price_query.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

const _list = '/client/services';
const _export = '/client/prices/export';

FakeReply _rows(int from, int to, {required int total}) {
  final example = (contractRoute('GET', _list).example! as List).first as Map<String, dynamic>;
  return FakeReply(
    200,
    [
      for (var id = from; id <= to; id++) {...example, 'id': id},
    ],
    {'x-total-count': '$total'},
  );
}

void main() {
  late TestApp app;

  setUp(() => app = TestApp());

  AsyncValue<PagedState<MerchantService>> stateOf(MerchantPriceQuery query) =>
      app.container.read(merchantPriceListProvider(query));

  List<int> idsOf(MerchantPriceQuery query) => [for (final service in stateOf(query).requireValue.items) service.id];

  Future<void> show(MerchantPriceQuery query) async {
    app.watch(merchantPriceListProvider(query));
    await pumpEventQueue();
  }

  group('the price list', () {
    test('asks for 50 rows by category and name', () async {
      app.api.on('GET', _list, (_) => _rows(1, 1, total: 1));
      await app.signIn(AccountFamily.client);
      await show(MerchantPriceQuery());
      expect(app.api.sent('GET', _list).single.query, {
        '_start': ['0'],
        '_end': ['50'],
        '_sort': ['category,name'],
        '_order': ['asc,asc'],
      });
    });

    test('sends its text, type, category and other sorts', () async {
      app.api.on('GET', _list, (_) => _rows(1, 0, total: 0));
      await app.signIn(AccountFamily.client);
      await show(MerchantPriceQuery(search: ' usa ', type: ServiceType.rent, categoryId: 4, sort: PriceListSort.type));
      expect(app.api.sent('GET', _list).last.query, {
        '_start': ['0'],
        '_end': ['50'],
        '_sort': ['type,name'],
        '_order': ['asc,asc'],
        'q': ['usa'],
        'type': ['rent'],
        'categoryId': ['4'],
      });
      await show(MerchantPriceQuery(sort: PriceListSort.name));
      expect(app.api.sent('GET', _list).last.query['_sort'], ['name']);
    });

    test('loads the next page', () async {
      app.api.on('GET', _list, (_) => _rows(1, 50, total: 60));
      app.api.on('GET', _list, (_) => _rows(51, 60, total: 60));
      await app.signIn(AccountFamily.client);
      final query = MerchantPriceQuery();
      await show(query);
      await app.container.read(merchantPriceListProvider(query).notifier).loadMore();
      expect(app.api.sent('GET', _list).last.query['_start'], ['50']);
      expect(idsOf(query), hasLength(60));
      expect(stateOf(query).requireValue.hasMore, isFalse);
    });

    test('a filter changed while a page loads keeps the old answer out of the new list', () async {
      final late = Completer<FakeReply>();
      app.api.on('GET', _list, (request) {
        if (request.query.containsKey('type')) return _rows(100, 100, total: 1);
        return request.query['_start']!.single == '0' ? _rows(1, 50, total: 80) : late.future;
      });
      await app.signIn(AccountFamily.client);
      final all = MerchantPriceQuery();
      final first = app.container.listen(merchantPriceListProvider(all), (_, _) {});
      await pumpEventQueue();
      final more = app.container.read(merchantPriceListProvider(all).notifier).loadMore();
      first.close();
      final files = MerchantPriceQuery(type: ServiceType.file);
      await show(files);
      late.complete(_rows(51, 80, total: 80));
      await more;
      expect(idsOf(files), [100]);
    });

    test('reads every row on screen again after a price event', () {
      fakeAsync((time) {
        app.api.on('GET', _list, (_) => _rows(1, 50, total: 60));
        app.api.on('GET', _list, (_) => _rows(51, 60, total: 60));
        app.api.on('GET', _list, (_) => _rows(101, 160, total: 60));
        app.signIn(AccountFamily.client).ignore();
        time.flushMicrotasks();
        final query = MerchantPriceQuery();
        app.watch(merchantPriceListProvider(query));
        time.elapse(const Duration(seconds: 1));
        app.container.read(merchantPriceListProvider(query).notifier).loadMore().ignore();
        time.elapse(const Duration(seconds: 1));
        expect(idsOf(query), hasLength(60));
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'price'));
        time.elapse(const Duration(seconds: 5));
        expect(app.api.sent('GET', _list).last.query, containsPair('_end', ['60']));
        expect(idsOf(query), [for (var id = 101; id <= 160; id++) id]);
      });
    });

    test('is for merchant accounts only, and is gone with the session', () async {
      app.api.on('GET', _list, (_) => _rows(1, 1, total: 1));
      app.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
      final query = MerchantPriceQuery();
      await app.signIn(AccountFamily.store);
      await show(query);
      expect(stateOf(query).error, isA<ApiFailure>().having((failure) => failure.status, 'status', 403));
      expect(app.api.sent('GET', _list), isEmpty);

      await app.signIn(AccountFamily.client);
      await pumpEventQueue();
      expect(idsOf(query), [1]);
      await app.container.read(sessionControllerProvider.notifier).signOut();
      await pumpEventQueue();
      expect(stateOf(query).value, isNull);
    });
  });

  group('the categories', () {
    /// A list of 1200 rows: 700 in one category, 499 in the next and one in the last.
    FakeReply page(SentRequest request) {
      final example = (contractRoute('GET', _list).example! as List).first as Map<String, dynamic>;
      int at(String key) => int.parse(request.query[key]!.single);
      return FakeReply(
        200,
        [
          for (var row = at('_start'); row < at('_end') && row < 1200; row++)
            {
              ...example,
              'id': row + 1,
              'type': row < 700 ? 'imei' : 'file',
              'category': switch (row) {
                < 700 => {'id': 9, 'name': 'Zebra'},
                < 1199 => {'id': 4, 'name': 'Files'},
                _ => {'id': 6, 'name': 'Licenses'},
              },
            },
        ],
        {'x-total-count': '1200'},
      );
    }

    test('are those of all rows of the own list, in its order', () async {
      app.api.on('GET', _list, page);
      await app.signIn(AccountFamily.client);
      app.watch(merchantCategoriesProvider);
      await pumpEventQueue();
      final categories = app.container.read(merchantCategoriesProvider).requireValue;
      expect(
        [for (final category in categories) (category.id, category.name, category.type, category.serviceCount)],
        [
          (9, 'Zebra', ServiceType.imei, 700),
          (4, 'Files', ServiceType.file, 499),
          (6, 'Licenses', ServiceType.file, 1),
        ],
      );
      expect([for (final request in app.api.sent('GET', _list)) request.query['_start']!.single], ['0', '1000']);
    });

    test('are gone with the session', () async {
      app.api.on('GET', _list, page);
      await app.signIn(AccountFamily.client);
      app.watch(merchantCategoriesProvider);
      await pumpEventQueue();
      app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
      await pumpEventQueue();
      expect(app.container.read(merchantCategoriesProvider).hasValue, isFalse);
    });
  });

  group('the export', () {
    ActionState<Object> state() => app.container.read(priceExportProvider);

    test('takes only the type and the category of the list', () async {
      app.api.on('GET', _export, (_) {
        return FakeReply(200, 'id,price\n1,2.0000\n', {'content-type': 'text/csv'});
      });
      await app.signIn(AccountFamily.client);
      app.watch(priceExportProvider);
      final file = await app.container
          .read(priceExportProvider.notifier)
          .export(MerchantPriceQuery(search: 'usa', type: ServiceType.imei, categoryId: 4, sort: PriceListSort.name));
      expect(app.api.sent('GET', _export).single.query, {
        'type': ['imei'],
        'categoryId': ['4'],
      });
      expect(file!.name, 'prices.csv');
      expect(state(), isA<ActionDone<Object>>());
    });

    test('sends nothing for an account of the other kind', () async {
      await app.signIn(AccountFamily.store);
      app.watch(priceExportProvider);
      final file = await app.container.read(priceExportProvider.notifier).export(MerchantPriceQuery());
      expect(file, isNull);
      expect(state().failure?.code, ApiCodes.rankNotAllowed);
      expect(app.api.sent('GET', _export), isEmpty);
    });

    test('that ends after a sign-out shows nothing to the next visitor', () async {
      final late = Completer<FakeReply>();
      app.api.on('GET', _export, (_) => late.future);
      app.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
      await app.signIn(AccountFamily.client);
      app.watch(priceExportProvider);
      final export = app.container.read(priceExportProvider.notifier).export(MerchantPriceQuery());
      await pumpEventQueue();
      await app.container.read(sessionControllerProvider.notifier).signOut();
      await pumpEventQueue();
      late.complete(FakeReply(200, 'id,price\n', {'content-type': 'text/csv'}));
      expect(await export, isNull);
      expect(state(), isA<ActionIdle<Object>>());
    });
  });
}
