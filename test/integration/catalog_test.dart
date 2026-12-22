import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/media_path.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/application/home_controllers.dart';
import 'package:imei_hub/features/catalog/application/merchant_controllers.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/application/search_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_category.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/category_groups.dart';
import 'package:imei_hub/features/catalog/domain/delivery.dart';
import 'package:imei_hub/features/catalog/domain/home.dart';
import 'package:imei_hub/features/catalog/domain/merchant_price_query.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/catalog/domain/own_price.dart';
import 'package:imei_hub/features/catalog/domain/search_result.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/content/application/content_controllers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

import 'support/local_backend.dart';
import 'support/real_app.dart';

const _imei = '490154203237518';

enum _Who { visitor, customer, merchant }

/// As `LocalBackend.newAccount`, but the password is set from an address of its own: that one sends from this machine, which
/// every test run shares and the API limits.
Future<TestAccount> _newAccount({bool isMerchant = false}) async {
  final backend = LocalBackend.instance;
  final email = LocalBackend.freshEmail(isMerchant ? 'merchant' : 'retail');
  final id = await backend.staff('createAccount', [
    {'email': email, 'rank': isMerchant ? 'merchant' : 'retail'},
  ]);
  final link = await backend.mailedLink(email, path: '/set-password');
  const password = 'Integration-Test-4821';
  final http = Dio(BaseOptions(headers: {'Origin': backend.environment.shopOrigin}))
    ..httpClientAdapter = PhoneNetwork();
  final answer = await http.postUri<void>(
    backend.environment.apiBaseUrl.resolve('/client/auth/password/reset'),
    data: {'token': Uri.parse(link).queryParameters['token'], 'password': password},
  );
  expect(answer.statusCode, 204);
  return (id: id! as int, email: email, password: password, isMerchant: isMerchant);
}

/// A phone of that kind of person, with its session settled.
Future<RealApp> _phone(_Who who) async {
  final app = RealApp();
  if (who == _Who.visitor) {
    await app.waitFor(sessionControllerProvider, (state) => state is SignedOut);
  } else {
    await app.signIn(await _newAccount(isMerchant: who == _Who.merchant));
  }
  return app;
}

/// Every row of one list, loaded page by page as a scrolling screen does.
Future<PagedState<Service>> _list(RealApp app, CatalogQuery query) async {
  final provider = catalogListProvider(query);
  app.watch(provider);
  var value = await app.waitFor(provider, (value) => !value.isLoading);
  if (value.error case final Failure failure) throw failure;
  while (value.requireValue.hasMore) {
    await app.container.read(provider.notifier).loadMore();
    value = app.container.read(provider);
    expect(value.requireValue.loadMoreFailure, isNull);
  }
  return value.requireValue;
}

/// The same list read through the app's repository in pages of [size]: the demo catalog is smaller than one page of the
/// controller, and the offsets and orders of the server are what can go wrong between two pages.
Future<(List<int>, int)> _pagesOf(RealApp app, CatalogQuery query, {int size = 3}) async {
  final repository = app.container.read(catalogRepositoryProvider);
  final currency = (await app.loaded(currencyProvider)).code;
  final ids = <int>[];
  var total = 0;
  for (var start = 0; ; start += size) {
    final page = await repository.services(query, currency: currency, start: start, limit: size);
    total = page.total;
    ids.addAll(page.items.map((service) => service.id));
    if (page.items.isEmpty || start + size >= total) return (ids, total);
  }
}

/// The merchant's price list, every page.
Future<List<MerchantService>> _priceList(RealApp app, MerchantPriceQuery query) async {
  final provider = merchantPriceListProvider(query);
  app.watch(provider);
  var value = await app.waitFor(provider, (value) => !value.isLoading);
  if (value.error case final Failure failure) throw failure;
  while (value.requireValue.hasMore) {
    await app.container.read(provider.notifier).loadMore();
    value = app.container.read(provider);
    expect(value.requireValue.loadMoreFailure, isNull);
  }
  expect(value.requireValue.total, value.requireValue.items.length);
  return value.requireValue.items;
}

List<int> _ids(Iterable<Service> services) => [for (final service in services) service.id];

void _expectOrder<T extends Comparable<Object?>>(List<Service> rows, T Function(Service) key, {bool down = false}) {
  for (var i = 1; i < rows.length; i++) {
    final order = key(rows[i - 1]).compareTo(key(rows[i]));
    expect(down ? order >= 0 : order <= 0, isTrue, reason: '${rows[i - 1].title} before ${rows[i].title}');
  }
}

/// The rows stand in the order the sort names.
void _expectSorted(List<Service> rows, ServiceSort sort, List<CatalogCategory> categories) {
  switch (sort) {
    case ServiceSort.group:
      // Each category once, in the order of the menu.
      final runs = [for (final group in groupByCategory(rows)) group.category.id];
      expect(runs, [
        for (final category in categories)
          if (rows.any((row) => row.category.id == category.id)) category.id,
      ]);
    case ServiceSort.newest:
      _expectOrder(rows, (row) => row.listedAt!, down: true);
    case ServiceSort.priceAsc:
      _expectOrder(rows, (row) => row.price.gross);
    case ServiceSort.priceDesc:
      _expectOrder(rows, (row) => row.price.gross, down: true);
    case ServiceSort.title:
      // By code units, as the database orders them: capitals before small letters.
      _expectOrder(rows, (row) => row.title);
    // The wire carries no number to check best sellers or best matches by.
    case ServiceSort.popular || ServiceSort.relevance:
      break;
  }
}

/// The public page of one service, or null when it is not on sale.
Future<ServiceDetail?> _page(RealApp app, String slug, {String? buyerCountry}) async {
  final provider = servicePageProvider((slug: slug, buyerCountry: buyerCountry, region: null));
  app.watch(provider);
  final value = await app.waitFor(provider, (value) => !value.isLoading);
  if (value.error case final Failure failure) throw failure;
  return value.requireValue;
}

/// Splits a CSV text with quoted cells into rows of cells.
List<List<String>> _csv(String text) {
  final rows = <List<String>>[[]];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (quoted) {
      if (char != '"') {
        cell.write(char);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (char == '"') {
      quoted = true;
    } else if (char == ',' || char == '\n') {
      rows.last.add(cell.toString());
      cell.clear();
      if (char == '\n') rows.add([]);
    } else if (char != '\r') {
      cell.write(char);
    }
  }
  if (cell.isNotEmpty || rows.last.isNotEmpty) rows.last.add(cell.toString());
  return [
    for (final row in rows)
      if (row.isNotEmpty) row,
  ];
}

void main() {
  late final backend = LocalBackend.instance;

  group('against the local backend', skip: LocalBackend.skip, () {
    for (final who in _Who.values) {
      test('a ${who.name} sorts, filters and pages through the service list', () async {
        final app = await _phone(who);
        final categories = await app.loaded(catalogCategoriesProvider);

        final all = await _list(app, CatalogQuery());
        expect(all.items.length, all.total);
        expect(_ids(all.items).toSet(), hasLength(all.total));
        for (final category in categories) {
          expect(all.items.where((row) => row.category.id == category.id), hasLength(category.serviceCount));
        }

        for (final sort in ServiceSort.offered(search: false)) {
          final query = CatalogQuery(sort: sort);
          final list = await _list(app, query);
          expect(list.total, all.total, reason: sort.name);
          expect(_ids(list.items).toSet(), _ids(all.items).toSet(), reason: sort.name);
          _expectSorted(list.items, sort, categories);
          final (paged, total) = await _pagesOf(app, query);
          expect(paged, _ids(list.items), reason: 'pages of ${sort.name}');
          expect(total, list.total, reason: 'pages of ${sort.name}');
        }

        final carrier = categories.firstWhere(
          (category) => all.items.any((row) => row.category.id == category.id && row.network.isNotEmpty),
        );
        final inCategory = all.items.where((row) => row.category.id == carrier.id).toList();
        final brand = inCategory.first.brand;
        final networks = inCategory.map((row) => row.network).toSet().take(3).toList();
        final prices = [for (final row in inCategory) row.price.gross.units ~/ Money.scale]..sort();
        final (low, high) = (prices[1], prices[prices.length - 2] + 1);
        bool within(Service row) =>
            row.price.gross.units >= low * Money.scale && row.price.gross.units <= high * Money.scale;

        final filters = <String, (CatalogQuery, bool Function(Service))>{
          'category': (
            CatalogQuery(categories: [(id: carrier.id, name: carrier.name)]),
            (row) => row.category.id == carrier.id,
          ),
          'brand in another case': (CatalogQuery(brands: [brand.toUpperCase()]), (row) => row.brand == brand),
          'networks': (CatalogQuery(networks: networks), (row) => networks.contains(row.network)),
          'country': (CatalogQuery(countries: ['GB', 'US']), (row) => row.country == 'GB' || row.country == 'US'),
          'price': (CatalogQuery(minPrice: low, maxPrice: high), within),
          'in stock': (CatalogQuery(inStockOnly: true), (row) => row.availability == ServiceAvailability.inStock),
          'type': (CatalogQuery(types: [ServiceType.imei]), (row) => row.type == ServiceType.imei),
          'server type': (CatalogQuery(types: [ServiceType.server]), (row) => row.type == ServiceType.server),
          'category, brand, network and price': (
            CatalogQuery(
              categories: [(id: carrier.id, name: carrier.name)],
              brands: [brand],
              networks: networks,
              minPrice: low,
              maxPrice: high,
              sort: ServiceSort.priceDesc,
            ),
            (row) =>
                row.category.id == carrier.id && row.brand == brand && networks.contains(row.network) && within(row),
          ),
        };
        for (final MapEntry(key: name, value: (query, matches)) in filters.entries) {
          final list = await _list(app, query);
          expect(_ids(list.items).toSet(), _ids(all.items.where(matches)).toSet(), reason: name);
          expect(list.total, list.items.length, reason: name);
          // What is listed besides the IMEI services, and what the stock covers, is the state of the demo data.
          if (name != 'in stock' && name != 'server type') expect(list.items, isNotEmpty, reason: name);
          final (paged, total) = await _pagesOf(app, query, size: 2);
          expect(paged, _ids(list.items), reason: 'pages of $name');
          expect(total, list.total, reason: 'pages of $name');
        }

        for (final empty in [
          CatalogQuery(brands: ['No such brand']),
          CatalogQuery(minPrice: 999999, sort: ServiceSort.priceAsc),
        ]) {
          final list = await _list(app, empty);
          expect(list.items, isEmpty);
          expect((list.total, list.hasMore), (0, false));
        }

        final linked = await app.loaded(linkedQueryProvider(ServicesDestination(categories: [carrier.slug])));
        expect(_ids((await _list(app, linked)).items).toSet(), _ids(inCategory).toSet());

        expect(app.container.read(publicPricesShownProvider), who != _Who.merchant);
      });
    }

    test('a visitor searches and gets suggestions while the search engine is off', () async {
      final app = await _phone(_Who.visitor);
      final categories = await app.loaded(catalogCategoriesProvider);
      final all = await _list(app, CatalogQuery());

      bool mentions(Service row, String text) =>
          [row.title, row.summary, row.brand, row.network].any((value) => value.toLowerCase().contains(text));
      final found = all.items.where((row) => mentions(row, 'unlock')).toList();
      for (final sort in ServiceSort.offered(search: true)) {
        final query = CatalogQuery(search: 'unlock', sort: sort);
        final list = await _list(app, query);
        expect(_ids(list.items).toSet(), _ids(found).toSet(), reason: sort.name);
        expect(list.total, found.length, reason: sort.name);
        _expectSorted(list.items, sort, categories);
        final info = app.container.read(catalogSearchInfoProvider(query))!;
        expect(
          (info.engine, info.didYouMean, info.truncated, info.imei, info.categoryMatches),
          (SearchEngine.fallback, null, false, null, null),
        );
      }

      final carrier = found.firstWhere((row) => row.network.isNotEmpty);
      final narrowed = CatalogQuery(
        search: 'unlock',
        categories: [(id: carrier.category.id, name: carrier.category.name)],
        brands: [carrier.brand],
        networks: [carrier.network],
        maxPrice: carrier.price.gross.units ~/ Money.scale + 1,
        sort: ServiceSort.priceAsc,
      );
      expect(_ids((await _list(app, narrowed)).items), [carrier.id]);
      // Without the engine the categories menu has no numbers of matches, and still names every category.
      final menu = categoryMenuProvider(CatalogQuery(search: 'unlock'));
      app.watch(menu);
      final rows = app.container.read(menu).requireValue;
      expect(rows.map((row) => (row.category.id, row.count)), categories.map((category) => (category.id, null)));

      final nothing = await _list(app, CatalogQuery(search: 'zzqqzz'));
      expect(nothing.items, isEmpty);
      expect((nothing.total, nothing.hasMore), (0, false));
      app.watch(popularSearchesProvider);
      final popular = await app.loaded(popularSearchesProvider);
      expect(popular, isNotEmpty);
      // Without the engine some popular searches are category names, which the database search does not look into, so only
      // the ones that name a brand have to find something.
      final brands = popular.where((text) => all.items.any((row) => row.brand == text));
      expect(brands, isNotEmpty);
      for (final text in brands) {
        expect((await _list(app, CatalogQuery(search: text))).items, isNotEmpty, reason: 'popular search "$text"');
      }

      final imeiQuery = CatalogQuery(search: _imei);
      expect((await _list(app, imeiQuery)).items, isEmpty);
      expect(app.container.read(catalogSearchInfoProvider(imeiQuery))!.imei, _imei);

      app.watch(recentSearchesProvider);
      app.watch(searchOptionsProvider);
      final box = app.container.read(suggestionsProvider.notifier);
      app.watch(suggestionsProvider);
      box.open('');
      await app.waitFor(searchOptionsProvider, (options) => options.popular.isNotEmpty);
      box.type('unlo');
      final answered = await app.waitFor(suggestionsProvider, (state) => state.answerFor == 'unlo');
      expect(answered.answer!.engine, SearchEngine.fallback);
      final options = app.container.read(searchOptionsProvider);
      expect([...options.services, ...options.filters], isEmpty);
      expect((options.didYouMean, options.ghost), (null, ''));
      await box.submit('unlock');
      box.open('');
      await app.waitFor(searchOptionsProvider, (options) => options.recent.contains('unlock'));
      box.type(_imei);
      await app.waitFor(suggestionsProvider, (state) => state.answerFor == _imei);
      expect(app.container.read(searchOptionsProvider).completions, isEmpty);
      await box.submit(_imei);
      expect(app.container.read(recentSearchesProvider).requireValue, ['unlock']);
    });

    for (final who in _Who.values) {
      test('a ${who.name} opens the page of every listed service', () async {
        final app = await _phone(who);
        final config = await app.loaded(shopConfigProvider);
        final germany = config.taxRates.firstWhere((rate) => rate.country == 'DE' && rate.region.isEmpty);
        // Only the visitor reads every currency: the public pages are the same for everyone.
        final currencies = who == _Who.visitor
            ? [for (final currency in config.currencies) currency.code]
            : [config.baseCurrency, 'GBP'];

        for (final currency in currencies) {
          app.watch(currencyProvider);
          await app.container.read(currencyProvider.notifier).choose(currency);
          final list = await _list(app, CatalogQuery());
          expect(list.items.map((row) => row.price.gross.currency).toSet(), {currency});
          for (final row in list.items) {
            final detail = (await _page(app, row.slug, buyerCountry: 'DE'))!;
            final price = detail.service.price;
            expect((detail.service.id, detail.service.title), (row.id, row.title));
            // With a tax the API splits the rounded total again, so the net can differ from the card's by a cent.
            expect((price.net - row.price.net).units.abs(), lessThanOrEqualTo(Money.scale ~/ 100), reason: row.slug);
            expect(price.taxRate, germany.percent);
            expect(price.net + price.tax, price.gross, reason: '${row.slug} in $currency');
            expect(price.tax.isPositive, isTrue);
            if (row.type == ServiceType.imei) expect(detail.fields, isNotEmpty, reason: row.slug);
            expect(detail.quantity.min, lessThanOrEqualTo(detail.quantity.max), reason: row.slug);
          }
        }

        final plain = (await _page(app, (await _list(app, CatalogQuery())).items.first.slug))!;
        expect(plain.service.price.taxRate, DecimalValue.parse('0'));
        expect(plain.service.price.gross, plain.service.price.net);
        expect(await _page(app, 'no-such-service'), isNull);
        expect(await _page(app, 'no-such-service', buyerCountry: 'DE'), isNull);
      });
    }

    test('a visitor browses the home page, also a section the staff just made', () async {
      final helpers = Platform.environment['SHOP_E2E']!;
      final pictures = Directory('$helpers/../public/images');
      final picture = File('${pictures.path}/catalog-test.jpg');
      final suffix = LocalBackend.freshEmail('s').split('@').first;
      final made = <Object?>[];
      addTearDown(() async {
        for (final id in made) {
          await backend.staff('deleteHomeSection', [id]);
        }
        if (picture.existsSync()) picture.deleteSync();
      });

      final before = await _phone(_Who.visitor);
      final listed = (await _list(before, CatalogQuery())).items;
      final categories = await before.loaded(catalogCategoriesProvider);
      final samsung = categories.firstWhere((category) => category.name == 'Samsung');
      final single = listed.firstWhere((row) => row.category.id != samsung.id);

      Future<int> section(Map<String, Object?> input) async {
        final row = await backend.staff('createHomeSection', [input]) as Map<String, dynamic>;
        made.add(row['id']);
        return row['id']! as int;
      }

      final picked = await section({
        'title': 'E2E Picks $suffix',
        'kind': 'services',
        'source': 'manual',
        'entries': [
          {'kind': 'service', 'id': single.id},
          {'kind': 'group', 'id': samsung.id},
        ],
      });
      final three = [for (final row in listed.take(3)) row.id];
      final voiced = await section({
        'title': 'E2E Voice $suffix',
        'kind': 'voice_search_bot',
        'voiceSearch': {
          'eyebrow': 'Voice search',
          'body': 'Say what you need.',
          'cta': 'Open the bot',
          'steps': [
            for (final step in ['Record', 'Transcribe', 'Understand', 'Results', 'Open'])
              {'title': step, 'body': '$step it.'},
          ],
          'botName': 'Test Bot',
          'botHandle': '@integration_test_bot',
          'botUrl': 'https://t.me/integration_test_bot',
          'greeting': 'Hello',
          'examples': [
            {
              'transcript': 'I need to unlock my phone',
              'phrases': [
                {'spoken': 'unlock', 'term': 'Carrier unlock', 'label': 'Service'},
              ],
              'understood': 'Carrier unlock',
              'serviceIds': three,
            },
          ],
        },
      });
      final offers = await section({'title': 'E2E Offers $suffix', 'kind': 'images'});
      pictures.createSync(recursive: true);
      final drawn = await Process.run('convert', ['-size', '900x500', 'xc:steelblue', picture.path]);
      expect(drawn.exitCode, 0, reason: '${drawn.stderr}');
      await backend.staff('addSectionPicture', [offers, 'catalog-test.jpg', 'Newest offers', '/services?sort=newest']);
      await backend.staff('addSectionPicture', [offers, 'catalog-test.jpg', 'No link']);

      final app = await _phone(_Who.visitor);
      app.watch(homeSectionsProvider);
      final sections = await app.loaded(homeSectionsProvider);

      // The voice search section stands first, although it was made after the staff's own.
      final voice = sections.first as VoiceSearchSection;
      expect(voice.id, voiced);
      expect(voice.voice.bot.address, Uri.parse('https://t.me/integration_test_bot'));
      expect(voice.voice.steps, hasLength(5));
      expect(_ids(voice.voice.examples.single.results), three);

      final services = sections.whereType<ServicesSection>().firstWhere((one) => one.id == picked);
      final expected = [single.id, ..._ids(listed.where((row) => row.category.id == samsung.id))];
      expect(_ids(services.services).first, single.id);
      expect(_ids(services.services).toSet(), expected.toSet());
      expect(services.viewAll, isNull);

      final images = sections.whereType<ImagesSection>().firstWhere((one) => one.id == offers);
      expect(images.images.map((image) => image.title), ['Newest offers', 'No link']);
      expect(images.images.first.destination, const ServicesDestination(sort: 'newest'));
      expect(images.images.last.destination, isNull);
      final bytes = await Dio(BaseOptions(responseType: ResponseType.bytes))
          .getUri<List<int>>(mediaAddress(backend.environment.apiBaseUrl, images.images.first.picturePath));
      expect(bytes.statusCode, 200);
      expect(bytes.data, isNotEmpty);

      // Every other section leads to a list that holds what it shows.
      for (final one in sections.whereType<ServicesSection>()) {
        final destination = one.viewAll;
        if (destination == null) continue;
        final list = await _list(app, await app.loaded(linkedQueryProvider(destination)));
        expect(_ids(list.items), containsAll(_ids(one.services)), reason: one.title);
      }
      app.watch(homeBannersProvider);
      await app.loaded(homeBannersProvider);
      app.watch(catalogOverviewProvider);
      final overview = await app.loaded(catalogOverviewProvider);
      expect(overview.serviceCount, listed.length);
      expect(overview.lowestPrice, listed.map((row) => row.price.gross).reduce((a, b) => a < b ? a : b));
      expect(overview.brands.fold(0, (sum, brand) => sum + brand.count), listed.where((r) => r.brand != '').length);
      app.watch(topCategoriesProvider);
      app.watch(categoriesChosenFirstProvider);
      expect(await app.loaded(topCategoriesProvider), isNotEmpty);
      expect(
        (await app.loaded(categoriesChosenFirstProvider)).map((entry) => entry.category.id).toSet(),
        categories.map((category) => category.id).toSet(),
      );
      expect(await app.loaded(shopMenuProvider), isNotEmpty);

      for (final id in made) {
        await backend.staff('deleteHomeSection', [id]);
      }
      await app.container.read(homeSectionsProvider.notifier).refresh();
      final after = app.container.read(homeSectionsProvider).requireValue;
      expect(after.map((one) => one.id), isNot(anyElement(anyOf(picked, offers, voiced))));
    });

    test('a merchant sees its own prices, its own catalog and the price list as a file', () async {
      final app = await _phone(_Who.merchant);
      final public = (await _list(app, CatalogQuery())).items;
      final own = await _priceList(app, MerchantPriceQuery());
      final ids = [for (final row in own) row.id];
      expect(ids.toSet(), hasLength(own.length));
      final ownById = {for (final row in own) row.id: row};

      for (final service in public) {
        app.watch(ownPriceProvider(service.id));
      }
      for (final service in public) {
        final price = await app.waitFor(ownPriceProvider(service.id), (price) => price is! PendingPrice);
        expect(
          price,
          ownById[service.id] == null
              ? const OwnPriceState.unavailable()
              : OwnPriceState.own(ownById[service.id]!.price),
          reason: service.slug,
        );
      }
      expect(
        public.where((service) => ownById[service.id] != null && ownById[service.id]!.price != service.price.net),
        isNotEmpty,
        reason: 'a merchant rank that pays the public price everywhere proves nothing',
      );

      final repository = app.container.read(catalogRepositoryProvider);
      for (final sort in PriceListSort.values) {
        final query = MerchantPriceQuery(sort: sort);
        final rows = await _priceList(app, query);
        expect({for (final row in rows) row.id}, ids.toSet(), reason: sort.name);
        final paged = <int>[];
        for (var start = 0; start < rows.length; start += 4) {
          final page = await repository.merchantServices(query, start: start, limit: 4);
          expect(page.total, rows.length);
          paged.addAll(page.items.map((row) => row.id));
        }
        expect(paged, [for (final row in rows) row.id], reason: 'pages of ${sort.name}');
      }

      final types = <int>[];
      for (final type in ServiceType.values.where((type) => type != ServiceType.unknown)) {
        final rows = await _priceList(app, MerchantPriceQuery(type: type));
        expect(rows.every((row) => row.type == type), isTrue);
        types.addAll(rows.map((row) => row.id));
      }
      expect(types, unorderedEquals(ids));
      final categories = <int>[];
      for (final category in {for (final row in own) row.category.id}) {
        final rows = await _priceList(app, MerchantPriceQuery(categoryId: category));
        expect(rows.every((row) => row.category.id == category), isTrue);
        categories.addAll(rows.map((row) => row.id));
      }
      expect(categories, unorderedEquals(ids));
      expect(
        [for (final row in await _priceList(app, MerchantPriceQuery(search: own.first.code))) row.id],
        [own.first.id],
      );
      expect(await _priceList(app, MerchantPriceQuery(search: 'zzqqzz')), isEmpty);

      for (final row in own) {
        final detail = await repository.merchantService(row.id);
        expect((detail.service.id, detail.service.price), (row.id, row.price), reason: row.code);
      }
      await expectLater(
        repository.merchantService(999999999),
        throwsA(isA<ApiFailure>().having((failure) => failure.code, 'code', ApiCodes.notFound)),
      );

      final export = priceExportProvider;
      app.watch(export);
      final one = own.firstWhere((row) => row.type == ServiceType.server);
      for (final query in [
        MerchantPriceQuery(),
        MerchantPriceQuery(type: ServiceType.server),
        MerchantPriceQuery(type: ServiceType.server, categoryId: one.category.id),
      ]) {
        final file = await app.container.read(export.notifier).export(query);
        expect(app.container.read(export), isA<ActionDone<Object?>>());
        expect(file!.name, endsWith('.csv'));
        expect(file.mimeType, startsWith('text/csv'));
        final rows = _csv(utf8.decode(file.bytes));
        final column = {for (final (index, name) in rows.first.indexed) name.trim(): index};
        final shown = await _priceList(app, query);
        expect(
          {
            for (final row in rows.skip(1))
              (int.parse(row[column['serviceId']!]), Money.parse(row[column['price']!], row[column['currency']!])),
          },
          {for (final row in shown) (row.id, row.price)},
        );
      }
    });

    for (final who in _Who.values) {
      test('a ${who.name} chooses a currency, and every price is read again in it', () async {
        final account = who == _Who.visitor ? null : await _newAccount(isMerchant: who == _Who.merchant);
        final app = RealApp();
        if (account == null) {
          await app.waitFor(sessionControllerProvider, (state) => state is SignedOut);
        } else {
          await app.signIn(account);
        }
        final config = await app.loaded(shopConfigProvider);
        app.watch(currencyProvider);
        await app.loaded(currencyProvider);

        final list = catalogListProvider(CatalogQuery(sort: ServiceSort.title));
        final base = (await _list(app, CatalogQuery(sort: ServiceSort.title))).items;
        final slug = base.first.slug;
        final page = servicePageProvider((slug: slug, buyerCountry: null, region: null));
        await _page(app, slug);
        app
          ..watch(homeSectionsProvider)
          ..watch(catalogOverviewProvider);
        await app.loaded(homeSectionsProvider);
        await app.loaded(catalogOverviewProvider);
        final profileBefore = app.container.read(accountProvider)?.currency;

        await app.container.read(currencyProvider.notifier).choose('GBP');
        final converted = await app.waitFor(
          list,
          (value) => !value.isLoading && value.value?.items.firstOrNull?.price.gross.currency == 'GBP',
        );
        final detail = await app.waitFor(
          page,
          (value) => !value.isLoading && value.value?.service.price.gross.currency == 'GBP',
        );
        expect(detail.requireValue!.service.price.gross, converted.requireValue.items.first.price.gross);
        final rate = config.currency('GBP').fxRate;
        expect(rate, isNot(DecimalValue.parse('1')));
        expect(
          converted.requireValue.items.first.price.gross,
          isNot(Money.fromUnits(base.first.price.gross.units, 'GBP')),
        );
        final sections = await app.waitFor(
          homeSectionsProvider,
          (value) =>
              !value.isLoading &&
              value.value?.whereType<ServicesSection>().first.services.first.price.gross.currency == 'GBP',
        );
        expect(sections.requireValue, isNotEmpty);
        final overview = await app.waitFor(
          catalogOverviewProvider,
          (value) => !value.isLoading && value.value?.lowestPrice?.currency == 'GBP',
        );
        expect(overview.requireValue.serviceCount, base.length);

        // The choice stays when the app reads it again.
        app.container.invalidate(currencyProvider);
        expect((await app.loaded(currencyProvider)).code, 'GBP');

        if (who == _Who.customer) {
          expect(app.container.read(accountProvider)!.currency, 'GBP');
          final other = RealApp();
          await other.signIn(account!);
          expect(other.container.read(accountProvider)!.currency, 'GBP');
        } else if (who == _Who.merchant) {
          expect(app.container.read(accountProvider)!.currency, profileBefore);
          final price = ownPriceProvider(base.first.id);
          app.watch(price);
          final own = await app.waitFor(price, (price) => price is! PendingPrice);
          expect(own, isA<OwnPrice>().having((own) => own.price.currency, 'currency', 'USD'));
        }
      });
    }

    for (final who in _Who.values) {
      test('a ${who.name} reads the content pages and the help centre', () async {
        final app = await _phone(who);
        final config = await app.loaded(shopConfigProvider);
        app.watch(sitePagesProvider);
        final pages = await app.loaded(sitePagesProvider);
        expect(pages, isNotEmpty);
        for (final link in pages) {
          final provider = sitePageProvider(link.slug);
          app.watch(provider);
          final page = (await app.loaded(provider))!;
          expect((page.title, page.legal), (link.title, null));
          expect(page.body, isNotEmpty, reason: link.slug);
        }
        for (final document in config.legalDocuments) {
          final provider = sitePageProvider(document.type.wire);
          app.watch(provider);
          final page = (await app.loaded(provider))!;
          expect(page.legal?.version, document.version, reason: document.type.wire);
          expect(page.body, isNotEmpty, reason: document.type.wire);
        }
        app.watch(sitePageProvider('no-such-page'));
        expect(await app.loaded(sitePageProvider('no-such-page')), isNull);

        app
          ..watch(helpFilterProvider)
          ..watch(helpCenterProvider);
        final centre = (await app.loaded(helpCenterProvider) as HelpOn<HelpCenter>).value;
        expect(centre.articles, hasLength(centre.all.length));
        expect(centre.categories.length, greaterThan(1));

        final filter = app.container.read(helpFilterProvider.notifier);
        Future<HelpCenter> shown() async => (await app.loaded(helpCenterProvider) as HelpOn<HelpCenter>).value;
        for (final category in centre.categories) {
          filter.choose(category);
          final rows = (await shown()).articles;
          expect(rows, isNotEmpty);
          expect(rows.every((row) => row.category == category), isTrue);
        }
        filter
          ..choose(null)
          ..search('  locked ');
        final found = (await shown()).articles;
        expect(found, isNotEmpty);
        expect(found.length, lessThan(centre.all.length));
        expect(found.every((row) => '${row.question} ${row.answer}'.toLowerCase().contains('locked')), isTrue);
        filter.search('zzqqzz');
        expect((await shown()).articles, isEmpty);
        expect((await shown()).all, hasLength(centre.all.length));

        for (final article in centre.all) {
          final provider = helpArticleProvider(article.slug);
          app.watch(provider);
          final read = (await app.loaded(provider) as HelpOn).value;
          expect(read, article);
        }
        final missing = helpArticleProvider('999999999-no-such-question');
        app.watch(missing);
        expect((await app.loaded(missing) as HelpOn).value, isNull);

        final article = centre.all.first;
        final vote = helpVoteProvider(article.id);
        app.watch(vote);
        await app.container.read(vote.notifier).vote(article.slug, helpful: true);
        expect(app.container.read(vote), isA<ActionDone<void>>());
      });
    }
  });
}
