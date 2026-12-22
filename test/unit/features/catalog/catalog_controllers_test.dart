import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/search_result.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'catalog_fixtures.dart';

const _list = '/store/v1/services';
const _search = '/store/v1/search';
const _page = '/store/v1/services/{slug}';

/// A search answer of the engine with these ids.
Map<String, dynamic> _hits(List<int> ids, {int? total, int page = 1, Map<String, Object?> patch = const {}}) => {
  ...contractRoute('GET', _search).example! as Map<String, dynamic>,
  'total': total ?? ids.length,
  'page': page,
  'perPage': 24,
  'hits': [for (final id in ids) cardJson(id)],
  ...patch,
};

void main() {
  late TestApp app;

  setUp(() => app = catalogApp());

  PagedState<Service> listOf(CatalogQuery query) => app.container.read(catalogListProvider(query)).requireValue;

  List<int> idsOf(CatalogQuery query) => [for (final service in listOf(query).items) service.id];

  Future<void> show(CatalogQuery query) async {
    app.watch(catalogListProvider(query));
    await pumpEventQueue();
  }

  Future<Map<String, List<String>>> queryOfList(CatalogQuery query) async {
    await show(query);
    return app.api.sent('GET', _list).last.query;
  }

  test('the slug of a service is looked for page by page, until it is found or the list ends', () async {
    app.api.on('GET', _list, (request) {
      final start = int.parse(request.query['_start']!.single);
      return pageOfCards(start + 1, start == 200 ? 210 : start + 100, total: 210);
    });
    final catalog = app.container.read(catalogRepositoryProvider);
    expect(await catalog.slugOfService(150), 'service-150');
    expect(app.api.sent('GET', _list), hasLength(2));
    expect(await catalog.slugOfService(999), isNull);
    expect(app.api.sent('GET', _list), hasLength(5));
  });

  group('the plain list', () {
    setUp(() => app.api.on('GET', _list, (_) => pageOfCards(1, 0, total: 0)));

    test('asks for 24 rows in the base currency and the group order', () async {
      expect(await queryOfList(CatalogQuery()), {
        '_start': ['0'],
        '_end': ['24'],
        '_sort': ['group'],
        '_order': ['asc'],
        'currency': ['USD'],
      });
    });

    test('sends the pair of every sort', () async {
      const pairs = {
        ServiceSort.popular: ('popular', 'desc'),
        ServiceSort.newest: ('listedAt', 'desc'),
        ServiceSort.priceAsc: ('price', 'asc'),
        ServiceSort.priceDesc: ('price', 'desc'),
        ServiceSort.title: ('title', 'asc'),
      };
      for (final MapEntry(key: sort, value: (field, order)) in pairs.entries) {
        final query = await queryOfList(CatalogQuery(sort: sort));
        expect(query['_sort'], [field], reason: '$sort');
        expect(query['_order'], [order], reason: '$sort');
      }
    });

    test('sends every filter, sorted, and no empty one', () async {
      final query = await queryOfList(
        CatalogQuery(
          types: [ServiceType.server, ServiceType.imei],
          brands: ['Samsung', 'Apple'],
          networks: ['O2'],
          countries: ['GB', 'DE'],
          categories: [(id: 4, name: 'Carrier'), (id: 1, name: 'Apple'), (id: null, name: 'old')],
          inStockOnly: true,
          minPrice: 5,
          maxPrice: 20,
        ),
      );
      expect(query, {
        '_start': ['0'],
        '_end': ['24'],
        '_sort': ['group'],
        '_order': ['asc'],
        'currency': ['USD'],
        'type': ['imei', 'server'],
        'brand': ['Apple', 'Samsung'],
        'network': ['O2'],
        'country': ['DE', 'GB'],
        'categoryId': ['1', '4'],
        'availability': ['in_stock'],
        'minPrice': ['5'],
        'maxPrice': ['20'],
      });
    });

    test('has nothing that only a search knows', () async {
      final query = CatalogQuery(search: '&');
      await show(query);
      expect(app.api.sent('GET', _search), isEmpty);
      expect(app.container.read(catalogSearchInfoProvider(query)), isNull);
    });
  });

  test('loads the next page of the list', () async {
    app.api.on('GET', _list, (_) => pageOfCards(1, 24, total: 30));
    app.api.on('GET', _list, (_) => pageOfCards(24, 30, total: 30));
    final query = CatalogQuery();
    await show(query);
    await app.container.read(catalogListProvider(query).notifier).loadMore();
    expect(app.api.sent('GET', _list).last.query['_start'], ['24']);
    expect(app.api.sent('GET', _list).last.query['_end'], ['48']);
    expect(idsOf(query), [for (var id = 1; id <= 30; id++) id]);
    expect(listOf(query).hasMore, isFalse);
  });

  test('a filter changed while a page loads keeps the old answer out of the new list', () async {
    final late = Completer<FakeReply>();
    app.api.on('GET', _list, (request) {
      if (request.query.containsKey('brand')) return pageOfCards(100, 101, total: 2);
      return request.query['_start']!.single == '0' ? pageOfCards(1, 24, total: 48) : late.future;
    });
    final all = CatalogQuery();
    final first = app.container.listen(catalogListProvider(all), (_, _) {});
    await pumpEventQueue();
    final more = app.container.read(catalogListProvider(all).notifier).loadMore();

    first.close();
    final apple = CatalogQuery(brands: ['Apple']);
    await show(apple);
    late.complete(pageOfCards(25, 48, total: 48));
    await more;
    expect(idsOf(apple), [100, 101]);
    expect(listOf(apple).isLoadingMore, isFalse);
  });

  test('another currency starts the list again, and a page of the old one never lands on it', () async {
    final late = Completer<FakeReply>();
    app.api.on('GET', _list, (request) {
      if (request.query['currency']!.single == 'GBP') return pageOfCards(1, 24, total: 48, gross: '8.0000');
      return request.query['_start']!.single == '0' ? pageOfCards(1, 24, total: 48) : late.future;
    });
    final query = CatalogQuery();
    await show(query);
    final more = app.container.read(catalogListProvider(query).notifier).loadMore();
    await app.container.read(currencyProvider.notifier).follow('GBP');
    await pumpEventQueue();
    late.complete(pageOfCards(25, 48, total: 48));
    await more;
    expect(listOf(query).items, hasLength(24));
    expect(listOf(query).items.first.price.gross.amount, '8.0000');
  });

  group('a text search', () {
    final query = CatalogQuery(search: ' Samsung FRP ', brands: ['Samsung'], sort: ServiceSort.priceDesc);

    test('asks the search route, page by page', () async {
      app.api.reply('GET', _search, _hits([for (var id = 1; id <= 23; id++) id], total: 40));
      app.api.reply('GET', _search, _hits([for (var id = 25; id <= 40; id++) id], total: 40, page: 2));
      await show(query);
      expect(app.api.sent('GET', _search).single.query, {
        'q': ['Samsung FRP'],
        'page': ['1'],
        'perPage': ['24'],
        'currency': ['USD'],
        'brand': ['Samsung'],
        'sort': ['price'],
        'order': ['desc'],
      });
      // A page can hold fewer hits than asked for: the next one still starts at page 2.
      expect(listOf(query).nextStart, 24);
      await app.container.read(catalogListProvider(query).notifier).loadMore();
      expect(app.api.sent('GET', _search).last.query['page'], ['2']);
      expect(listOf(query).items, hasLength(39));
      expect(listOf(query).hasMore, isFalse);
      expect(app.api.sent('GET', _list), isEmpty);
    });

    test('sends the sort and order of the search route', () async {
      app.api.reply('GET', _search, _hits([1]));
      const pairs = {
        ServiceSort.newest: ('listedAt', 'desc'),
        ServiceSort.priceAsc: ('price', 'asc'),
        ServiceSort.title: ('title', 'asc'),
      };
      for (final MapEntry(key: sort, value: (field, order)) in pairs.entries) {
        await show(CatalogQuery(search: 'frp', sort: sort));
        final sent = app.api.sent('GET', _search).last.query;
        expect(sent['sort'], [field], reason: '$sort');
        expect(sent['order'], [order], reason: '$sort');
      }
    });

    test('stops after page 50', () async {
      app.api.reply('GET', _search, _hits([1], total: 5000, page: 50));
      await show(query);
      expect(listOf(query).hasMore, isFalse);
    });

    test('takes no order for the best match and the best sellers', () async {
      app.api.reply('GET', _search, _hits([1]));
      await show(CatalogQuery(search: 'frp'));
      expect(app.api.sent('GET', _search).last.query, isNot(contains('sort')));
      await show(CatalogQuery(search: 'frp', sort: ServiceSort.popular));
      expect(app.api.sent('GET', _search).last.query['sort'], ['popular']);
      expect(app.api.sent('GET', _search).last.query, isNot(contains('order')));
    });

    test('tells what only a search knows, without a second request', () async {
      app.api.reply(
        'GET',
        _search,
        _hits(
          [1],
          patch: {'truncated': true, 'didYouMean': ' samsung frp ', 'intent': 'imei', 'q': '4901 5420 3237 518'},
        ),
      );
      final imei = CatalogQuery(search: '4901 5420 3237 518');
      app.watch(catalogSearchInfoProvider(imei));
      await pumpEventQueue();
      final info = app.container.read(catalogSearchInfoProvider(imei))!;
      expect(info.engine, SearchEngine.typesense);
      expect(info.didYouMean, 'samsung frp');
      expect(info.truncated, isTrue);
      expect(info.imei, '490154203237518');
      expect(info.categoryMatches, {1: 3});
      expect(app.api.sent('GET', _search), hasLength(1));
    });

    test('has no counts when the engine is off', () async {
      app.api.reply('GET', _search, _hits([1], patch: {'engine': 'fallback', 'facets': null, 'didYouMean': '  '}));
      app.watch(catalogSearchInfoProvider(query));
      await pumpEventQueue();
      final info = app.container.read(catalogSearchInfoProvider(query))!;
      expect((info.categoryMatches, info.didYouMean, info.imei), (null, null, null));
    });
  });

  group('the Categories menu', () {
    setUp(() {
      app.api.reply('GET', '/store/v1/categories', {
        'categories': [
          {'id': 1, 'slug': '1-apple', 'name': 'Apple', 'type': 'imei', 'serviceCount': 12},
          {'id': 2, 'slug': '2-server', 'name': 'Server', 'type': 'server', 'serviceCount': 4},
        ],
      });
    });

    test('has the listed categories of the chosen types', () async {
      final query = CatalogQuery(types: [ServiceType.server]);
      app.watch(categoryMenuProvider(query));
      await pumpEventQueue();
      final rows = app.container.read(categoryMenuProvider(query)).requireValue;
      expect([for (final row in rows) (row.category.id, row.count)].toString(), '[(2, 4)]');
    });

    test('shows the matches of a search, and a chosen category with none', () async {
      app.api.reply('GET', _search, _hits([1]));
      for (final (chosen, rowsShown) in [
        (<CategoryFilter>[], '[(1, 3)]'),
        ([(id: 2, name: 'Server')], '[(1, 3), (2, 0)]'),
      ]) {
        final query = CatalogQuery(search: 'frp', categories: chosen);
        app.watch(catalogListProvider(query));
        app.watch(categoryMenuProvider(query));
        await pumpEventQueue();
        final rows = app.container.read(categoryMenuProvider(query)).requireValue;
        expect([for (final row in rows) (row.category.id, row.count)].toString(), rowsShown);
      }
    });

    test('is kept on disk for the next start', () async {
      app.watch(catalogCategoriesProvider);
      await pumpEventQueue();
      expect(app.jsonStore.read('catalog.categories'), completion(isNotNull));
    });
  });

  group('the query of a link', () {
    const link = ServicesDestination(categories: ['1-old-name'], sort: 'newest');

    test('without a category asks for nothing', () async {
      const link = ServicesDestination(search: 'frp', sort: 'popular');
      expect(
        await app.container.read(linkedQueryProvider(link).future),
        CatalogQuery(search: 'frp', sort: ServiceSort.popular),
      );
      expect(app.api.requests, isEmpty);
    });

    test('names its categories by the listed ones', () async {
      app.api.reply('GET', '/store/v1/categories', {
        'categories': [
          {'id': 1, 'slug': '1-apple', 'name': 'Apple', 'type': 'imei', 'serviceCount': 12},
        ],
      });
      expect(
        await app.container.read(linkedQueryProvider(link).future),
        CatalogQuery(categories: [(id: 1, name: 'Apple')], sort: ServiceSort.newest),
      );
    });

    test('is no list of everything when the categories cannot be read, and is right once they can', () async {
      app.api
        ..problem('GET', '/store/v1/categories', 500, 'INTERNAL_ERROR')
        ..reply('GET', '/store/v1/categories', {
          'categories': [
            {'id': 1, 'slug': '1-apple', 'name': 'Apple', 'type': 'imei', 'serviceCount': 12},
          ],
        });
      app.watch(linkedQueryProvider(link));
      await pumpEventQueue();
      expect(app.container.read(linkedQueryProvider(link)).error, isA<ApiFailure>());
      await app.container.read(catalogCategoriesProvider.notifier).refresh();
      await pumpEventQueue();
      expect(app.container.read(linkedQueryProvider(link)).requireValue.categories.single.name, 'Apple');
    });
  });

  group('a service page', () {
    const key = (slug: 'unlock', buyerCountry: null, region: null);

    Future<void> open(ServicePageKey key) async {
      app.watch(servicePageProvider(key));
      await pumpEventQueue();
    }

    test('reads in the chosen currency, with the buyer\'s place when known', () async {
      app.api.example('GET', _page);
      await open(key);
      expect(app.api.sent('GET', _page).single.query, {
        'currency': ['USD'],
      });
      await open((slug: 'unlock', buyerCountry: 'US', region: 'CA'));
      expect(app.api.sent('GET', _page).last.query, {
        'currency': ['USD'],
        'buyerCountry': ['US'],
        'region': ['CA'],
      });
      expect(app.container.read(servicePageProvider(key)).requireValue, isNotNull);
    });

    test('follows the currency', () async {
      app.api.example('GET', _page);
      await open(key);
      await app.container.read(currencyProvider.notifier).follow('GBP');
      await pumpEventQueue();
      expect([for (final read in app.api.sent('GET', _page)) read.query['currency']!.single], ['USD', 'GBP']);
    });

    test('says that a service is not on sale', () async {
      app.api.problem('GET', _page, 404, 'NOT_FOUND');
      await open(key);
      expect(app.container.read(servicePageProvider(key)).requireValue, isNull);
      expect(app.container.read(servicePageProvider(key)).hasError, isFalse);
    });

    test('keeps another failure a failure', () async {
      app.api.problem('GET', _page, 500, 'INTERNAL_ERROR');
      await open(key);
      expect(app.container.read(servicePageProvider(key)).hasError, isTrue);
    });
  });

  test('no price is asked before the shop settings, and trying again reads them first', () async {
    app = TestApp();
    app.api
      ..problem('GET', '/store/v1/config', 500, 'INTERNAL_ERROR')
      ..example('GET', '/store/v1/config')
      ..on('GET', _list, (_) => pageOfCards(1, 2, total: 2));
    final query = CatalogQuery();
    await show(query);
    expect(app.api.sent('GET', _list), isEmpty);
    expect(app.container.read(catalogListProvider(query)).hasError, isTrue);
    await app.container.read(catalogListProvider(query).notifier).refresh();
    await pumpEventQueue();
    expect(idsOf(query), [1, 2]);
  });

  group('closed while the shop settings are read again', () {
    late Completer<FakeReply> settings;

    setUp(() async {
      settings = Completer<FakeReply>();
      app = TestApp();
      app.api
        ..problem('GET', '/store/v1/config', 500, 'INTERNAL_ERROR')
        ..on('GET', '/store/v1/config', (_) => settings.future);
      app.watch(currencyProvider);
      await pumpEventQueue();
      expect(app.container.read(currencyProvider).hasError, isTrue);
    });

    /// Lets the screen go, then lets the settings answer. An error nobody catches fails the test.
    Future<void> closeThenAnswer(ProviderSubscription<Object?> screen) async {
      screen.close();
      await pumpEventQueue();
      settings.complete(FakeReply(200, contractRoute('GET', '/store/v1/config').example));
      await pumpEventQueue();
    }

    test('a list ends quietly and asks for no rows', () async {
      final query = CatalogQuery();
      final screen = app.container.listen(catalogListProvider(query), (_, _) {});
      await pumpEventQueue();
      final again = app.container.read(catalogListProvider(query).notifier).refresh();
      await closeThenAnswer(screen);
      expect(await again, isNull);
      expect(app.api.sent('GET', _list), isEmpty);
    });

    test('a service page ends quietly and asks for nothing', () async {
      const key = (slug: 'unlock', buyerCountry: null, region: null);
      final screen = app.container.listen(servicePageProvider(key), (_, _) {});
      await pumpEventQueue();
      final again = app.container.read(servicePageProvider(key).notifier).refresh();
      await closeThenAnswer(screen);
      expect(await again, isNull);
      expect(app.api.sent('GET', _page), isEmpty);
    });
  });

  group('a currency the shop stops offering', () {
    final config = contractRoute('GET', '/store/v1/config').example! as Map<String, dynamic>;
    const service = (slug: 'service-1', buyerCountry: null, region: null);
    var now = DateTime.utc(2026);

    /// The currencies the settings name, and the ones prices are given in.
    late Set<String> named;
    late Set<String> priced;

    setUp(() async {
      now = DateTime.utc(2026);
      named = priced = {'USD', 'GBP'};
      app = TestApp(clock: () => now);
      FakeReply pricesOf(SentRequest request, FakeReply Function() answer) =>
          priced.contains(request.query['currency']!.single)
          ? answer()
          : problemReply(422, ApiCodes.validationFailed, errors: [(field: 'currency', code: 'not_offered')]);
      app.api
        ..on(
          'GET',
          '/store/v1/config',
          (_) => FakeReply(200, {
            ...config,
            'currencies': [
              for (final currency in (config['currencies'] as List).cast<Map<String, dynamic>>())
                if (named.contains(currency['code'])) currency,
            ],
          }),
        )
        ..on('GET', _list, (request) => pricesOf(request, () => pageOfCards(1, 3, total: 3)))
        ..on('GET', _page, (request) => pricesOf(request, () => FakeReply(200, contractRoute('GET', _page).example)));
      await app.container.read(currencyProvider.notifier).follow('GBP');
      app
        ..watch(catalogListProvider(CatalogQuery()))
        ..watch(servicePageProvider(service));
      await pumpEventQueue();
      expect(app.api.sent('GET', _list).single.query['currency'], ['GBP']);
      named = priced = {'USD'};
    });

    AsyncValue<ServiceDetail?> page() => app.container.read(servicePageProvider(service));

    test('is gone when the person comes back to the app days later', () async {
      app.container.read(appActiveProvider.notifier).report(active: false);
      now = now.add(const Duration(days: 3));
      app.container.read(appActiveProvider.notifier).report(active: true);
      await pumpEventQueue();
      expect(app.container.read(currencyProvider).requireValue.code, 'USD');
      expect(idsOf(CatalogQuery()), [1, 2, 3]);
      expect(page().requireValue, isNotNull);
      expect(app.api.sent('GET', _list).last.query['currency'], ['USD']);
    });

    test('is found out by the first refused price of an app that stayed open', () async {
      expect(await app.container.read(servicePageProvider(service).notifier).refresh(), isA<ApiFailure>());
      await pumpEventQueue();
      expect(app.container.read(currencyProvider).requireValue.code, 'USD');
      expect(idsOf(CatalogQuery()), [1, 2, 3]);
      expect(page().requireValue, isNotNull);
      expect(app.api.sent('GET', '/store/v1/config'), hasLength(2));
      expect(app.api.sent('GET', _list), hasLength(2));
    });

    test('asks for nothing in a circle while the settings still name it', () async {
      named = {'USD', 'GBP'};
      expect(await app.container.read(catalogListProvider(CatalogQuery()).notifier).refresh(), isA<ApiFailure>());
      await pumpEventQueue();
      expect(app.api.sent('GET', '/store/v1/config'), hasLength(2));
      expect(app.api.sent('GET', _list), hasLength(2));
      expect(idsOf(CatalogQuery()), [1, 2, 3], reason: 'the rows stay');
    });
  });
}
