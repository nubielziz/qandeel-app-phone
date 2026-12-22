import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/navigation/shell.dart';
import 'package:imei_hub/app/ui/parts/cards.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/catalog/presentation/price_list_page.dart';
import 'package:imei_hub/features/catalog/presentation/services_page.dart';
import 'package:imei_hub/features/catalog/presentation/services_parts.dart';

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'services_answers.dart';

/// Reads the list again, as a pull does.
Future<void> pull(LiveScreen screen) async {
  await screen.tester.drag(find.byType(PullToRefresh), const Offset(0, 260));
  await screen.settle();
}

/// A shop that does not answer.
Future<FakeReply> never(SentRequest _) => Completer<FakeReply>().future;

void main() {
  setUpAll(loadAppFont);

  group('pictures', () {
    screenPictures(
      'services_tab',
      prepare: (screen) async {
        openShop(screen);
        await screen.signIn(AccountFamily.store);
      },
      page: servicesTab,
    );

    screenPictures(
      'services_loading',
      prepare: (screen) async {
        openShop(screen, services: never, categories: never);
        await screen.signIn(AccountFamily.store);
      },
      page: servicesTab,
    );

    screenPictures(
      'services_offline',
      prepare: (screen) async {
        openShop(screen);
        await screen.signIn(AccountFamily.store);
      },
      page: servicesTab,
      after: (screen) async {
        await screen.tap(find.text('Server'));
        await screen.settle();
        screen.api.on('GET', servicesRoute, (_) => FakeReply.unreachable());
        await pull(screen);
      },
    );

    screenPictures(
      'services_filtered',
      prepare: (screen) async => openShop(screen),
      page: () => const ServicesPage(
        start: ServicesDestination(types: ['imei'], brands: ['Apple'], inStockOnly: true, minPrice: 1, maxPrice: 25),
      ),
    );

    screenPictures(
      'services_nothing',
      prepare: (screen) async {
        openShop(screen);
        screen.api
          ..reply('GET', searchRoute, found(const [], patch: const {'q': 'grifin', 'didYouMean': 'griffin'}))
          ..on('GET', suggestRoute, (_) => suggested(const ['samsung frp', 'icloud check', 'unlocktool']));
      },
      page: () => const ServicesPage(
        start: ServicesDestination(search: 'grifin', brands: ['Griffin']),
      ),
    );

    screenPictures(
      'services_filter_sheet',
      prepare: (screen) async => openShop(screen),
      page: servicesTab,
      after: (screen) => screen.tap(find.bySemanticsLabel('Filters')),
    );

    screenPictures(
      'services_categories',
      prepare: (screen) async => openShop(screen),
      page: servicesTab,
      after: (screen) => screen.tap(find.text('Change')),
    );

    screenPictures(
      'services_price_list',
      prepare: (screen) async {
        openShop(screen);
        screen.api.on('GET', merchantRoute, (_) => rows(merchantServices));
        await screen.signIn(AccountFamily.client);
      },
      page: () => const PriceListPage(),
    );
  });

  Map<String, List<String>> lastList(LiveScreen screen) => screen.api.sent('GET', servicesRoute).last.query;

  group('the tab', () {
    testScreen('opens with the best sellers of the first type and reads the type that is tapped', (screen) async {
      openShop(screen, types: ['server', 'remote']);
      await screen.show(servicesTab());
      expect(lastList(screen), containsPair('type', ['server']));
      expect(lastList(screen), containsPair('_sort', ['popular']));
      expect(find.text('Server categories'), findsOneWidget);

      await screen.tap(find.text('Remote'));
      expect(lastList(screen), containsPair('type', ['remote']));
      expect(find.text('Remote categories'), findsOneWidget);
      expect(find.textContaining('Griffin-Unlocker'), findsNothing);
    });

    testScreen('leads to the search and a service', (screen) async {
      openShop(screen);
      await screen.show(servicesTab());
      await screen.tap(find.text('Search or enter an IMEI'));
      await screen.tap(find.textContaining('Apple All iPhone'));
      expect(screen.routes.searches, ['']);
      expect(screen.routes.services.single.service.id, 11);
      expect(screen.routes.services.single.imei, isNull);
      expect(screen.routes.services.single.heroTag, isNotNull);
    });

    testScreen('says that nothing is listed when a type has no service', (screen) async {
      openShop(screen);
      await screen.show(servicesTab());
      await screen.tap(find.text('Remote'));
      await screen.settle();
      expect(find.text('No services are listed yet'), findsOneWidget);
      expect(find.text('Clear filters'), findsNothing);
    });

    testScreen('loads the next page before its end', (screen) async {
      openShop(
        screen,
        services: (request) {
          final start = int.parse(request.query['_start']!.single);
          return rows([
            for (var id = start + 1; id <= (start + 24).clamp(0, 30); id++)
              serviceJson(id, 'Service $id', '1.0000', minutes: 5),
          ], total: 30);
        },
      );
      await screen.show(servicesTab());
      expect(screen.api.sent('GET', servicesRoute), hasLength(1));
      await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, -2600));
      await screen.settle();
      expect(lastList(screen), containsPair('_start', ['24']));
      await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, -2600));
      await screen.settle();
      expect(find.text('Service 30'), findsOneWidget);
    });

    testScreen('stands in the shell without a page of its own', (screen) async {
      openShop(screen);
      const start = ServicesDestination(types: ['server']);
      await screen.show(
        Shell(pageOf: (tab) => tab == AppTab.services ? const ServicesPage(start: start) : const SizedBox()),
      );
      await screen.tap(find.text('Services'));
      await screen.settle();
      expect(find.textContaining('Griffin-Unlocker'), findsOneWidget);
      expect(find.byType(AppPage), findsOneWidget);
      expect(find.byType(TabHeader), findsOneWidget);

      await screen.show(const ServicesPage(start: start));
      expect(find.byType(TabHeader), findsNothing);
      expect(find.byType(TopBar), findsOneWidget);
    });

    testScreen('over the tab says what it shows, since the tab has the same title', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      openShop(screen);
      for (final (start, name) in const [
        (ServicesDestination(types: ['server']), 'Services, Server'),
        (ServicesDestination(categories: ['3-samsung']), 'Services, Samsung Frp BY IMEI'),
        (ServicesDestination(search: 'griffin'), 'Selected services'),
      ]) {
        await screen.show(ServicesPage(key: ValueKey(name), start: start));
        final title = find.semantics.byPredicate((node) => node.getSemanticsData().flagsCollection.namesRoute);
        expect(title.evaluate().map((node) => node.label), [name]);
        expect(find.text('Services'), findsOneWidget);
      }
      semantics.dispose();
    });

    testScreen("shows a merchant's new price after a pull", (screen) async {
      var price = '0.4200';
      openShop(screen);
      screen.api.on('GET', merchantRoute, (_) => rows([merchantJson(11, 'GSX Check', price)]));
      await screen.signIn(AccountFamily.client);
      await screen.show(servicesTab());
      expect(find.textContaining(r'$0.42'), findsOneWidget);

      price = '0.3700';
      await pull(screen);
      expect(find.textContaining(r'$0.37'), findsOneWidget);
      expect(find.textContaining(r'$0.42'), findsNothing);
    });

    testScreen('has the price list for a merchant only', (screen) async {
      openShop(screen);
      screen.api.on('GET', merchantRoute, (_) => rows(merchantServices));
      await screen.show(servicesTab());
      expect(find.bySemanticsLabel('Price list'), findsNothing);

      await screen.signIn(AccountFamily.client);
      await screen.settle();
      expect(find.text(r'$0.42'), findsOneWidget);
      await screen.tap(find.bySemanticsLabel('Price list'));
      await screen.settle();
      expect(find.byType(PriceListPage), findsOneWidget);
    });
  });

  group('a category', () {
    testScreen('narrows the list, and its mark takes it away again', (screen) async {
      openShop(screen);
      await screen.show(servicesTab());
      await screen.tap(find.text('Change'));
      await screen.settle();
      await screen.tap(find.text('OumseGsmToolPro'));
      await screen.settle();
      expect(lastList(screen), containsPair('categoryId', ['5']));
      expect(lastList(screen), containsPair('type', ['server']));
      expect(find.text('8 services'), findsOneWidget);

      await screen.tap(find.bySemanticsLabel('Remove filter: OumseGsmToolPro'));
      await screen.settle();
      expect(lastList(screen), isNot(contains('categoryId')));
      expect(lastList(screen), containsPair('type', ['server']));
    });

    testScreen('goes when another type is chosen', (screen) async {
      openShop(screen);
      await screen.show(servicesTab());
      await screen.tap(find.text('Change'));
      await screen.settle();
      await screen.tap(find.text('Samsung Frp BY IMEI'));
      await screen.settle();
      await screen.tap(find.text('Server'));
      expect(lastList(screen), isNot(contains('categoryId')));
    });

    testScreen('can be found by its name, and all of them can be taken', (screen) async {
      openShop(screen);
      await screen.show(servicesTab());
      await screen.tap(find.text('Change'));
      await screen.settle();
      expect(find.text('All categories'), findsNothing);
      await screen.type(find.byType(EditableText), 'griff');
      expect(find.text('Griffin-Unlocker'), findsOneWidget);
      expect(find.text('Top categories'), findsNothing);
      await screen.type(find.byType(EditableText), 'griffff');
      expect(find.text('No category matches. Check the spelling or try fewer letters.'), findsOneWidget);
      await screen.type(find.byType(EditableText), 'griff');
      await screen.tap(find.text('Griffin-Unlocker'));
      await screen.settle();

      await screen.tap(find.text('Change'));
      await screen.settle();
      await screen.tap(find.text('All categories'));
      await screen.settle();
      expect(lastList(screen), isNot(contains('categoryId')));
    });

    testScreen('list that cannot be read is tried again', (screen) async {
      var fails = true;
      openShop(
        screen,
        categories: (_) => fails ? FakeReply.unreachable() : FakeReply(200, {'categories': categoryRows}),
      );
      await screen.show(const ServicesPage(start: ServicesDestination(categories: ['3-samsung'])));
      expect(find.text('You are offline'), findsOneWidget);
      expect(screen.api.sent('GET', servicesRoute), isEmpty);
      fails = false;
      await screen.tap(find.text('Try again'));
      await screen.settle();
      expect(lastList(screen), containsPair('categoryId', ['3']));
      expect(find.text('Samsung Frp BY IMEI'), findsWidgets);
    });

    testScreen('stands under its letter, whatever staff typed before it', (screen) async {
      openShop(
        screen,
        categories: (_) => FakeReply(200, {
          'categories': [
            ...categoryRows,
            for (final (id, name) in [(17, ' Zeta Tool'), (18, '')])
              {'id': id, 'slug': '$id-category', 'name': name, 'type': 'server', 'serviceCount': 1},
          ],
        }),
      );
      await screen.show(servicesTab());
      await screen.tap(find.text('Change'));
      await screen.settle();
      await screen.type(find.byType(EditableText), 'zeta');
      expect(find.text('Z'), findsOneWidget);
      expect(find.text('#'), findsNothing);
    });

    testScreen('list runs along with the handle at its side', (screen) async {
      openShop(screen);
      await screen.show(servicesTab());
      await screen.tap(find.text('Change'));
      await screen.settle();
      final list = screen.tester.state<ScrollableState>(
        find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)),
      );
      await screen.tester.dragFrom(const Offset(400, 296), const Offset(0, 700));
      await screen.pass();
      expect(list.position.pixels, list.position.maxScrollExtent);
    });
  });

  group('the filters', () {
    testScreen('of the sheet reach the shop', (screen) async {
      openShop(screen);
      await screen.show(servicesTab());
      await screen.tap(find.bySemanticsLabel('Filters'));
      await screen.settle();
      await screen.tap(find.bySemanticsLabel(RegExp('^Sort by, ')));
      await screen.settle();
      await screen.tap(find.text('Price: high to low'));
      await screen.settle();
      await screen.type(find.byType(EditableText).first, '30');
      await screen.type(find.byType(EditableText).last, '١٠');
      await screen.tap(find.bySemanticsLabel(RegExp('^Brand, ')));
      await screen.settle();
      expect(find.text('3 services'), findsOneWidget);
      await screen.tap(find.text('Samsung').last);
      await screen.tap(find.text('Apple').last);
      await screen.tap(find.bySemanticsLabel('Close').last);
      await screen.settle();
      expect(find.text('Samsung, Apple'), findsNothing, reason: 'the shop sorts them');
      expect(find.text('Apple, Samsung'), findsOneWidget);
      await screen.tap(find.text('In stock only'));
      await screen.tap(find.text('Show services'));
      await screen.settle();
      expect(lastList(screen), {
        ...lastList(screen),
        '_sort': ['price'],
        '_order': ['desc'],
        'brand': ['Apple', 'Samsung'],
        'availability': ['in_stock'],
        // The lower one comes first, whatever was typed.
        'minPrice': ['10'],
        'maxPrice': ['30'],
        'type': ['imei'],
      });
      expect(find.text(r'Price: $10 to $30'), findsOneWidget);
      expect(find.text('Sorted by: Price: high to low'), findsOneWidget);
      expect(find.bySemanticsLabel('Filters, 5 set'), findsOneWidget);

      await screen.tap(find.text('Clear all'));
      await screen.settle();
      expect(lastList(screen).keys, unorderedEquals(['_start', '_end', '_sort', '_order', 'type', 'currency']));
    });

    testScreen('take countries by their name', (screen) async {
      openShop(screen);
      await screen.show(servicesTab());
      await screen.tap(find.bySemanticsLabel('Filters'));
      await screen.settle();
      await screen.tap(find.bySemanticsLabel(RegExp('^Country, ')));
      await screen.settle();
      await screen.type(find.byType(EditableText).last, 'jordan');
      await screen.tap(find.text('Jordan'));
      await screen.tap(find.bySemanticsLabel('Close').last);
      await screen.settle();
      await screen.tap(find.text('Show services'));
      await screen.settle();
      expect(lastList(screen), containsPair('country', ['JO']));
      expect(find.bySemanticsLabel('Remove filter: Jordan'), findsOneWidget);
    });

    testScreen('take no more values than the shop does', (screen) async {
      openShop(screen);
      final chosen = [for (final country in countries.where((country) => country.code != 'JO').take(20)) country.code];
      await screen.show(ServicesPage(start: ServicesDestination(countries: chosen)));
      await screen.tap(find.bySemanticsLabel('Filters, 20 set'));
      await screen.settle();
      await screen.tap(find.bySemanticsLabel(RegExp('^Country, ')));
      await screen.settle();
      expect(find.text('Choose 20 at most.'), findsOneWidget);
      Finder checked() => find.byWidgetPredicate((widget) => widget is CheckPicture && widget.on);
      await screen.type(find.byType(EditableText).last, 'jordan');
      await screen.tap(find.text('Jordan'));
      expect(checked(), findsNothing);

      await screen.type(find.byType(EditableText).last, countryName(chosen.first));
      await screen.tap(checked().first);
      expect(find.text('Choose 20 at most.'), findsNothing);
      await screen.type(find.byType(EditableText).last, 'jordan');
      await screen.tap(find.text('Jordan'));
      expect(checked(), findsOneWidget);
    });

    testScreen('offer a merchant no prices, which are not the own ones', (screen) async {
      openShop(screen);
      screen.api.on('GET', merchantRoute, (_) => rows(merchantServices));
      await screen.signIn(AccountFamily.client);
      await screen.show(servicesTab());
      await screen.tap(find.bySemanticsLabel('Filters'));
      await screen.settle();
      expect(find.textContaining('Price from'), findsNothing);
      await screen.tap(find.bySemanticsLabel(RegExp('^Sort by, ')));
      await screen.settle();
      expect(find.text('New arrivals'), findsOneWidget);
      expect(find.text('Price: low to high'), findsNothing);
    });

    testScreen('that leave nothing can be cleared', (screen) async {
      openShop(screen, services: (request) => request.query['brand'] == null ? rows(imeiServices) : rows(const []));
      await screen.show(
        const ServicesPage(
          start: ServicesDestination(types: ['imei'], brands: ['Nokia']),
        ),
      );
      expect(find.text('No services match your filters'), findsOneWidget);
      await screen.tap(find.text('Clear filters'));
      await screen.settle();
      expect(find.textContaining('Apple All iPhone'), findsOneWidget);
      expect(lastList(screen), containsPair('type', ['imei']));
    });
  });

  group('a list that cannot be read', () {
    bool allBuy(LiveScreen screen, {required bool can}) =>
        screen.tester.widgetList<ServiceCard>(find.byType(ServiceCard)).every((card) => (card.obstacle == null) == can);

    testScreen('at first is tried again, and brings its categories along', (screen) async {
      var fails = true;
      openShop(
        screen,
        services: (request) => fails ? FakeReply.unreachable() : servicesOfBoards(request),
        categories: (_) => fails ? FakeReply.unreachable() : FakeReply(200, {'categories': categoryRows}),
      );
      await screen.show(servicesTab());
      expect(find.text('You are offline'), findsOneWidget);
      expect(find.byType(OfflineBanner), findsNothing);
      expect(find.byType(CategoryCard), findsNothing);
      await screen.tester.drag(find.byType(PullToRefresh), const Offset(0, 260));
      await screen.pass(1000);
      expect(find.text(failureText(const NetworkFailure())), findsNWidgets(2), reason: 'no banner says it');

      fails = false;
      await screen.tap(find.text('Try again'));
      await screen.settle();
      expect(find.byType(OfflineBanner), findsNothing);
      expect(find.byType(ServiceTile), findsWidgets);
      expect(allBuy(screen, can: true), isTrue);
      expect(find.text('IMEI categories'), findsOneWidget);
    });

    testScreen('again keeps its services with grey carts, and says how old they are', (screen) async {
      var fails = false;
      openShop(screen, services: (request) => fails ? FakeReply.unreachable() : servicesOfBoards(request));
      await screen.show(servicesTab());
      fails = true;
      await pull(screen);
      expect(find.byType(OfflineBanner), findsOneWidget);
      expect(find.text('Prices from 17:45 UTC'), findsOneWidget);
      expect(find.text('Search or enter an IMEI'), findsNothing);
      expect(allBuy(screen, can: false), isTrue);
      expect(find.bySemanticsLabel(RegExp('The shop is out of reach')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('Not available')), findsNothing);

      await screen.tap(find.text('Try again'));
      expect(find.byType(OfflineBanner), findsOneWidget);
      expect(find.text(failureText(const NetworkFailure())), findsOneWidget);

      fails = false;
      await screen.tap(find.text('Try again'));
      await screen.settle();
      expect(find.byType(OfflineBanner), findsNothing);
      expect(allBuy(screen, can: true), isTrue);
    });

    {
      var now = testNow;
      testScreen('again is within reach when the next page comes, and its first rows stay as old as they are', (
        screen,
      ) async {
        var fails = false;
        openShop(
          screen,
          services: (request) {
            final start = int.parse(request.query['_start']!.single);
            return fails
                ? FakeReply.unreachable()
                : rows([
                    for (var id = start + 1; id <= (start + 24).clamp(0, 60); id++)
                      serviceJson(id, 'Service $id', '1.0000', minutes: 5),
                  ], total: 60);
          },
        );
        await screen.show(servicesTab());
        fails = true;
        await pull(screen);
        expect(find.byType(OfflineBanner), findsOneWidget);

        fails = false;
        now = now.add(const Duration(minutes: 5));
        final list = screen.tester.state<ScrollableState>(find.byType(Scrollable).first).position;
        await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, -2600));
        await screen.settle();
        expect(lastList(screen), containsPair('_start', ['24']));
        expect(allBuy(screen, can: true), isTrue);

        fails = true;
        list.jumpTo(0);
        await pull(screen);
        expect(find.text('Prices from 17:45 UTC'), findsOneWidget);

        now = now.add(const Duration(minutes: 5));
        final asked = screen.api.sent('GET', categoriesRoute).length;
        await screen.tap(find.text('Try again'));
        expect(screen.api.sent('GET', categoriesRoute), hasLength(asked + 1));
      }, clock: () => now);
    }

    testScreen('because the shop refuses tells it and stays as it is', (screen) async {
      var fails = false;
      openShop(screen, services: (request) => fails ? problemReply(500, 'INTERNAL_ERROR') : servicesOfBoards(request));
      await screen.show(servicesTab());
      fails = true;
      await screen.tester.drag(find.byType(PullToRefresh), const Offset(0, 260));
      await screen.pass(1000);
      expect(find.text('Something went wrong on our side. Try again in a moment.'), findsOneWidget);
      expect(find.byType(OfflineBanner), findsNothing);
      expect(find.byType(ServiceTile), findsWidgets);
      expect(find.bySemanticsLabel('Filters'), findsOneWidget);
    });
  });

  group('a link', () {
    testScreen('shows its list by category, and another one takes its place', (screen) async {
      openShop(screen);
      await screen.show(servicesTab(start: const ServicesDestination(types: ['imei'])));
      expect(lastList(screen), containsPair('_sort', ['group']));
      expect(find.text('Apple GSX Services'), findsOneWidget);
      await screen.tap(find.text('Server'));

      await screen.show(
        servicesTab(
          start: const ServicesDestination(types: ['imei'], sort: 'newest'),
        ),
      );
      expect(lastList(screen), containsPair('type', ['imei']));
      expect(lastList(screen), containsPair('_sort', ['listedAt']));
      expect(find.bySemanticsLabel('Remove filter: Sorted by: New arrivals'), findsOneWidget);
    });
  });

  group('a search', () {
    testScreen('can be corrected, changed and left', (screen) async {
      openShop(screen);
      screen.api
        ..on(
          'GET',
          searchRoute,
          (request) => FakeReply(
            200,
            request.query['q']!.single == 'griffin'
                ? found(serverServices, total: 40)
                : found(const [], patch: const {'didYouMean': 'griffin'}),
          ),
        )
        ..on('GET', suggestRoute, (_) => suggested(const ['icloud check']));
      await screen.show(const ServicesPage(start: ServicesDestination(search: 'grifin')));
      expect(find.text('No services match “grifin”'), findsOneWidget);
      await screen.tap(find.text('Did you mean griffin?'));
      await screen.settle();
      expect(find.text('40 services'), findsOneWidget);

      await screen.tap(find.text('griffin'));
      expect(screen.routes.searches, ['griffin']);
      await screen.tap(find.bySemanticsLabel('Clear the search'));
      await screen.settle();
      expect(lastList(screen), isNot(contains('type')));
      expect(find.text('Search or enter an IMEI'), findsOneWidget);
    });

    testScreen('without a result starts from a popular one', (screen) async {
      openShop(screen);
      screen.api
        ..reply('GET', searchRoute, found(const []))
        ..on('GET', suggestRoute, (_) => suggested(const ['icloud check']));
      await screen.show(const ServicesPage(start: ServicesDestination(search: 'xyz')));
      await screen.tap(find.text('icloud check'));
      await screen.settle();
      expect(screen.api.sent('GET', searchRoute).last.query['q'], ['icloud check']);
    });

    testScreen('says how exact it is', (screen) async {
      openShop(screen);
      screen.api.reply(
        'GET',
        searchRoute,
        found(serverServices, patch: const {'engine': 'fallback', 'truncated': true}),
      );
      await screen.show(
        const ServicesPage(
          start: ServicesDestination(search: 'tool', sort: 'price_asc'),
        ),
      );
      expect(find.text('Simple search is in use right now.'), findsOneWidget);
      expect(find.text('Sorted by price among the best 1000 matches.'), findsOneWidget);
    });

    testScreen('counts its matches in the categories', (screen) async {
      openShop(screen);
      final facets = (found(const [])['facets']! as Map<String, Object?>);
      screen.api.reply(
        'GET',
        searchRoute,
        found(
          serverServices,
          patch: {
            'facets': {
              ...facets,
              'category': [
                {'id': 14, 'name': 'Griffin-Unlocker', 'count': 3},
              ],
            },
          },
        ),
      );
      await screen.show(const ServicesPage(start: ServicesDestination(search: 'griffin')));
      await screen.tap(find.text('Change'));
      await screen.settle();
      expect(find.text('Griffin-Unlocker'), findsOneWidget);
      expect(find.text('3 services'), findsOneWidget);
      expect(find.text('Alien Tool'), findsNothing);
    });

    testScreen('for the number of a phone offers what can be done with it', (screen) async {
      const imei = '356938035643809';
      openShop(screen);
      screen.api.reply('GET', searchRoute, found(const [], patch: const {'q': imei, 'intent': 'imei'}));
      await screen.show(const ServicesPage(start: ServicesDestination(search: imei)));
      await screen.settle();
      expect(find.text('This looks like an IMEI'), findsOneWidget);
      expect(find.text('Choose a service for it'), findsOneWidget);
      expect(lastList(screen), containsPair('type', ['imei']));
      await screen.tap(find.text('Change'));
      await screen.settle();
      expect(find.text('OumseGsmToolPro'), findsNothing);
      await screen.tap(find.text('Samsung Frp BY IMEI'));
      await screen.settle();
      expect(lastList(screen), containsPair('categoryId', ['3']));
      expect(find.bySemanticsLabel(RegExp('^Remove filter: ')), findsOneWidget, reason: 'its type is no choice');
      expect(find.text('This looks like an IMEI'), findsOneWidget);
      await screen.tap(find.textContaining('Apple All iPhone'));
      expect(screen.routes.services.single.imei, imei);
    });
  });

  testScreen('a search for the number of a phone says that nothing is listed for it', (screen) async {
    const imei = '356938035643809';
    openShop(screen, services: (_) => rows(const []));
    screen.api.reply('GET', searchRoute, found(const [], patch: const {'q': imei, 'intent': 'imei'}));
    await screen.show(const ServicesPage(start: ServicesDestination(search: imei)));
    await screen.settle();
    expect(find.text('This looks like an IMEI'), findsOneWidget);
    expect(find.text('No services are listed yet'), findsOneWidget);
    expect(find.textContaining('spelling'), findsNothing);
  });

  group('the price list', () {
    Map<String, List<String>> lastPrices(LiveScreen screen) => screen.api.sent('GET', merchantRoute).last.query;

    Future<void> open(LiveScreen screen) async {
      openShop(screen);
      screen.api.on('GET', merchantRoute, (request) => rows(request.query['q'] == null ? merchantServices : const []));
      await screen.signIn(AccountFamily.client);
      await screen.show(const PriceListPage());
    }

    testScreen('is searched when the typing stops, and cleared again', (screen) async {
      await open(screen);
      final before = screen.api.sent('GET', merchantRoute).length;
      await screen.type(find.byType(EditableText), 'no');
      await screen.tester.pump(const Duration(milliseconds: 200));
      await screen.type(find.byType(EditableText), 'nokia');
      await screen.pass();
      expect(screen.api.sent('GET', merchantRoute), hasLength(before + 1));
      expect(lastPrices(screen), containsPair('q', ['nokia']));
      await screen.settle();
      expect(find.text('No services match your filters'), findsOneWidget);
      expect(find.textContaining('The file holds the chosen type and category'), findsOneWidget);
      await screen.tap(find.text('Clear filters'));
      await screen.settle();
      expect(lastPrices(screen), isNot(contains('q')));
      expect(find.text(r'$0.42'), findsOneWidget);
    });

    testScreen('leaves its rows alone while the keyboard slides, and gives them the room of the button', (
      screen,
    ) async {
      await open(screen);
      var rows = 0;
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget is Plate) rows++;
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      for (var height = 40.0; height <= 280; height += 40) {
        screen.tester.view.viewInsets = FakeViewPadding(bottom: height);
        await screen.tester.pump(const Duration(milliseconds: 16));
        expect(find.text('Export CSV'), findsNothing);
      }
      screen.tester.view.viewInsets = FakeViewPadding.zero;
      await screen.tester.pump();
      expect(find.text('Export CSV'), findsOneWidget);
      debugOnRebuildDirtyWidget = null;
      expect(rows, 0);
    });

    testScreen('is narrowed and ordered, and exported the same way', (screen) async {
      await open(screen);
      screen.api.on('GET', exportRoute, (_) => FakeReply(200, 'id,price\n1,2.0000\n', {'content-type': 'text/csv'}));
      await screen.tap(find.bySemanticsLabel('Sort'));
      await screen.settle();
      await screen.tap(find.text('Name (A to Z)'));
      await screen.settle();
      expect(lastPrices(screen), containsPair('_sort', ['name']));
      expect(find.text('Griffin-Unlocker'), findsNothing);

      await screen.tap(find.bySemanticsLabel(RegExp('^Category, ')));
      await screen.settle();
      await screen.tap(find.descendant(of: find.byType(ListSheet), matching: find.text('Griffin-Unlocker')));
      await screen.settle();
      await screen.tap(find.bySemanticsLabel(RegExp('^Type, ')));
      await screen.settle();
      await screen.tap(find.text('IMEI'));
      await screen.settle();
      expect(lastPrices(screen), containsPair('type', ['imei']));
      expect(lastPrices(screen), isNot(contains('categoryId')), reason: 'it is of another type');
      await screen.tap(find.bySemanticsLabel(RegExp('^Category, ')));
      await screen.settle();
      await screen.tap(find.descendant(of: find.byType(ListSheet), matching: find.text('Samsung Frp BY IMEI')));
      await screen.settle();

      await screen.tap(find.text('Export CSV'));
      await screen.settle();
      expect(screen.api.sent('GET', exportRoute).single.query, {
        'type': ['imei'],
        'categoryId': ['3'],
      });
      expect(screen.phone.saved.single.name, 'prices.csv');
      expect(find.text('File saved'), findsOneWidget);
    });

    testScreen('is narrowed to its own categories, also to one the shop does not show', (screen) async {
      openShop(screen);
      final licence = {
        ...merchantServices.first,
        'id': 900,
        'name': 'Yearly licence',
        'type': 'server',
        'category': {'id': 77, 'name': 'Licenses'},
      };
      screen.api.on('GET', merchantRoute, (_) => rows([...merchantServices, licence]));
      await screen.signIn(AccountFamily.client);
      await screen.show(const PriceListPage());
      await screen.tap(find.bySemanticsLabel(RegExp('^Category, ')));
      await screen.settle();
      expect(find.descendant(of: find.byType(ListSheet), matching: find.text('Licenses')), findsOneWidget);
      // The shop has it, the merchant's list does not.
      expect(find.text('Chimera Tool Activation & Credits'), findsNothing);
      final reads = screen.api.sent('GET', merchantRoute).length;
      await screen.tap(find.descendant(of: find.byType(ListSheet), matching: find.text('Licenses')));
      await screen.settle();
      expect(lastPrices(screen), containsPair('categoryId', ['77']));

      // The second look reads nothing but the list itself.
      await screen.tap(find.bySemanticsLabel(RegExp('^Category, ')));
      await screen.settle();
      expect(find.descendant(of: find.byType(ListSheet), matching: find.text('Licenses')), findsOneWidget);
      expect(screen.api.sent('GET', merchantRoute), hasLength(reads + 1));
    });

    testScreen('stays when its export fails', (screen) async {
      await open(screen);
      screen.api.on('GET', exportRoute, (_) => FakeReply.unreachable());
      await screen.tap(find.text('Export CSV'));
      expect(find.text(failureText(const NetworkFailure())), findsOneWidget);
      expect(screen.phone.saved, isEmpty);
      expect(find.text(r'$0.42'), findsOneWidget);
    });

    testScreen('opens the order form of a service', (screen) async {
      await open(screen);
      await screen.tap(find.textContaining('FMI Status'));
      expect(screen.routes.ordersAgain.single.serviceId, 15);
    });

    testScreen('goes from the screen with the session', (screen) async {
      await open(screen);
      screen.api.problem('GET', merchantRoute, 401, 'UNAUTHORIZED');
      await screen.tester.drag(find.byType(PullToRefresh), const Offset(0, 260));
      await screen.settle();
      expect(find.text(r'$0.42'), findsNothing);
      expect(find.text('Export CSV'), findsNothing);
      expect(find.text('For merchants'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
    });

    testScreen('is for merchants', (screen) async {
      openShop(screen);
      await screen.show(const PriceListPage());
      await screen.tap(find.text('Sign in'));
      expect(screen.routes.visited, [const AppDestination.signIn()]);

      await screen.signIn(AccountFamily.store);
      await screen.settle();
      expect(find.text('For merchants'), findsOneWidget);
      expect(find.text('Sign in'), findsNothing);
      expect(screen.api.sent('GET', merchantRoute), isEmpty);
    });
  });
}
