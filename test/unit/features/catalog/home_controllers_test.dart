import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/application/home_controllers.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'catalog_fixtures.dart';

const _list = '/store/v1/services';
const _sections = '/store/v1/home-sections';

void main() {
  late TestApp app;
  var now = DateTime.utc(2026);

  setUp(() {
    now = DateTime.utc(2026);
    app = catalogApp(clock: () => now);
  });

  test('reads the banners', () async {
    app.api.example('GET', '/store/v1/home-banners');
    app.watch(homeBannersProvider);
    await pumpEventQueue();
    expect(app.container.read(homeBannersProvider).requireValue, isNotEmpty);
  });

  test('reads what is missing as soon as the settings of the shop can be read', () async {
    app = TestApp();
    const banners = '/store/v1/home-banners';
    const categories = '/store/v1/categories';
    for (final route in ['/store/v1/config', banners, categories]) {
      app.api.problem('GET', route, 500, 'INTERNAL_ERROR');
    }
    app
      ..watch(shopConfigProvider)
      ..watch(homeBannersProvider)
      ..watch(catalogCategoriesProvider);
    await pumpEventQueue();
    expect(app.container.read(homeBannersProvider), isA<AsyncError<Object?>>());

    app.api
      ..example('GET', '/store/v1/config')
      ..example('GET', banners)
      ..example('GET', categories);
    await app.container.read(shopConfigProvider.notifier).refresh();
    await pumpEventQueue();
    expect(app.container.read(homeBannersProvider).requireValue, isNotEmpty);
    expect(app.container.read(catalogCategoriesProvider).requireValue, isNotEmpty);

    // What is there is not read once more.
    final reads = app.api.sent('GET', banners).length;
    await app.container.read(shopConfigProvider.notifier).refresh();
    await pumpEventQueue();
    expect(app.api.sent('GET', banners), hasLength(reads));
  });

  group('the sections', () {
    test('are read in the chosen currency and again in another, each with its own copy', () async {
      app.api.example('GET', _sections);
      app.watch(homeSectionsProvider);
      await pumpEventQueue();
      final read = app.container.read(homeSectionsProvider).requireValue;
      expect(read, isNotEmpty);

      await app.container.read(currencyProvider.notifier).follow('GBP');
      await pumpEventQueue();
      expect([for (final sent in app.api.sent('GET', _sections)) sent.query['currency']!.single], ['USD', 'GBP']);
      expect(await app.jsonStore.read('catalog.home.USD'), isNotNull);
      expect(await app.jsonStore.read('catalog.home.GBP'), isNotNull);
    });

    test('keep the good rows beside one of another shape', () async {
      final example = contractRoute('GET', _sections).example! as Map<String, dynamic>;
      final rows = example['sections'] as List<dynamic>;
      app.api.reply('GET', _sections, {
        'sections': [
          {'id': 'x', 'kind': 'services'},
          ...rows,
        ],
      });
      app.watch(homeSectionsProvider);
      await pumpEventQueue();
      expect(app.container.read(homeSectionsProvider).requireValue, hasLength(rows.length));
    });

    test('are not asked for when the page was left while the shop settings loaded', () async {
      app = TestApp();
      final settings = Completer<FakeReply>();
      app.api.on('GET', '/store/v1/config', (_) => settings.future);
      final page = app.container.listen(homeSectionsProvider, (_, _) {});
      await pumpEventQueue();
      page.close();
      await pumpEventQueue();
      settings.complete(FakeReply(200, contractRoute('GET', '/store/v1/config').example));
      await pumpEventQueue();
      expect(app.api.requests.map((request) => request.path).toSet(), {'/store/v1/config'});
    });

    test('are read once at a start whose settings have another rate than the stored ones', () async {
      final config = contractRoute('GET', '/store/v1/config').example! as Map<String, dynamic>;
      app.api
        ..example('GET', _sections)
        ..on('GET', _list, (_) => pageOfCards(1, 3, total: 3));
      app
        ..watch(homeSectionsProvider)
        ..watch(catalogOverviewProvider);
      await pumpEventQueue();
      final stored = Map.of(app.jsonStore.values);

      now = now.add(const Duration(days: 1));
      app = TestApp(clock: () => now)..jsonStore.values.addAll(stored);
      app.api
        ..reply('GET', '/store/v1/config', {
          ...config,
          'currencies': [
            for (final currency in (config['currencies'] as List).cast<Map<String, dynamic>>())
              {...currency, 'fxRate': '${currency['fxRate']}1'},
          ],
        })
        ..example('GET', _sections)
        ..on('GET', _list, (_) => pageOfCards(1, 3, total: 3));
      app
        ..watch(homeSectionsProvider)
        ..watch(catalogOverviewProvider);
      await pumpEventQueue();
      expect(app.api.sent('GET', '/store/v1/config'), hasLength(1));
      expect(app.api.sent('GET', _sections), hasLength(1));
      expect(app.api.sent('GET', _list), hasLength(1));
    });

    test('are read once the shop settings can be', () async {
      app = TestApp();
      app.api
        ..problem('GET', '/store/v1/config', 500, 'INTERNAL_ERROR')
        ..example('GET', '/store/v1/config')
        ..example('GET', _sections);
      app.watch(homeSectionsProvider);
      await pumpEventQueue();
      expect(app.container.read(homeSectionsProvider).hasError, isTrue);
      expect(await app.container.read(homeSectionsProvider.notifier).refresh(), isNull);
      await pumpEventQueue();
      expect(app.container.read(homeSectionsProvider).requireValue, isNotEmpty);
    });
  });

  group('the categories staff chose', () {
    Map<String, Object> category(int id, String name, int count) => {
      'id': id,
      'slug': '$id-group',
      'name': name,
      'type': 'imei',
      'serviceCount': count,
    };

    setUp(() {
      app.api.reply('GET', '/store/v1/categories', {
        'categories': [category(1, 'Apple', 12), category(4, 'Carrier unlock', 3)],
      });
    });

    Future<(List<int>, List<int>)> rows() async {
      app
        ..watch(topCategoriesProvider)
        ..watch(categoriesChosenFirstProvider);
      await pumpEventQueue();
      final card = app.container.read(topCategoriesProvider).requireValue;
      final menu = app.container.read(categoriesChosenFirstProvider).requireValue;
      return ([for (final row in card) row.category.id], [for (final row in menu) row.category.id]);
    }

    test('make the card and come first in the menu', () async {
      // The contract's example chooses category 4.
      final (card, menu) = await rows();
      expect(card, [4]);
      expect(menu, [4, 1]);
    });

    test('fail with the categories', () async {
      app = catalogApp()..api.problem('GET', '/store/v1/categories', 500, 'INTERNAL_ERROR');
      app.watch(topCategoriesProvider);
      await pumpEventQueue();
      expect(app.container.read(topCategoriesProvider).error, isA<ApiFailure>());
    });

    test('are none while the settings cannot be read: the biggest ones show', () async {
      final offline = TestApp()
        ..api.problem('GET', '/store/v1/config', 500, 'INTERNAL_ERROR')
        ..api.reply('GET', '/store/v1/categories', {
          'categories': [category(4, 'Carrier unlock', 3), category(1, 'Apple', 12)],
        });
      app = offline;
      final (card, menu) = await rows();
      expect(card, [1, 4]);
      expect(menu, [4, 1]);
    });
  });

  group('the overview', () {
    FakeReply page(SentRequest request) {
      final start = int.parse(request.query['_start']!.single);
      return pageOfCards(start + 1, start + 100, total: 1200);
    }

    test('reads at most 1000 rows in pages of 100 and keeps only the numbers', () async {
      app.api.on('GET', _list, page);
      app.watch(catalogOverviewProvider);
      final overview = await app.container.read(catalogOverviewProvider.future);
      expect(overview.serviceCount, 1200);
      expect(overview.brands, [(name: 'Apple', count: 1000)]);
      expect(overview.lowestPrice?.amount, '10.0000');
      final reads = app.api.sent('GET', _list);
      expect(reads, hasLength(10));
      expect(reads.first.query, {
        '_start': ['0'],
        '_end': ['100'],
        'currency': ['USD'],
      });
      final kept = await app.jsonStore.read('catalog.overview.USD') as Map<String, dynamic>;
      expect((kept['data'] as Map<String, dynamic>).keys, ['serviceCount', 'brands', 'networks', 'lowestPrice']);
    });

    test('serves its copy for 10 minutes', () async {
      app.api.on('GET', _list, (_) => pageOfCards(1, 3, total: 3));
      Future<void> visit() async {
        final shown = app.container.listen(catalogOverviewProvider, (_, _) {});
        expect((await app.container.read(catalogOverviewProvider.future)).serviceCount, 3);
        shown.close();
        await pumpEventQueue();
      }

      await visit();
      now = now.add(const Duration(minutes: 9));
      await visit();
      expect(app.api.sent('GET', _list), hasLength(1));
      now = now.add(const Duration(minutes: 2));
      await visit();
      expect(app.api.sent('GET', _list), hasLength(2));
    });
  });
}
