import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/parts/imei_boxes.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/catalog/application/search_controllers.dart';
import 'package:imei_hub/features/catalog/presentation/search_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'search_answers.dart';

const _recent = ['griffin', 'gsx check', 'samsung frp'];
final Finder _field = find.byType(TextField);

String _fieldText(LiveScreen screen) => screen.tester.widget<TextField>(_field).controller!.text;

bool _isFocused(LiveScreen screen) => screen.tester.widget<TextField>(_field).focusNode!.hasFocus;

/// Types [text] and searches for it with the button of the keyboard.
Future<void> _search(LiveScreen screen, String text) async {
  await screen.type(_field, text);
  await screen.tester.testTextInput.receiveAction(TextInputAction.search);
  await screen.pass();
}

List<String> _searched(LiveScreen screen) => [
  for (final sent in screen.api.sent('GET', searchRoute)) sent.query['q']!.single,
];

List<String> _asked(LiveScreen screen) => [
  for (final sent in screen.api.sent('GET', suggestRoute)) sent.query['q']!.single,
];

void main() {
  setUpAll(loadAppFont);

  group('pictures', () {
    screenPictures(
      'search_found',
      prepare: (screen) async {
        await openShop(screen);
        screen.api.reply('GET', searchRoute, found(griffins));
      },
      page: () => const SearchPage(),
      after: (screen) => _search(screen, 'griffin'),
    );

    screenPictures(
      'search_start',
      prepare: (screen) => openShop(screen, recent: _recent),
      page: () => const SearchPage(),
    );

    screenPictures(
      'search_typing',
      prepare: openShop,
      page: () => const SearchPage(text: 'samsung fr'),
    );

    screenPictures(
      'search_imei_typed',
      prepare: openShop,
      page: () => const SearchPage(text: typedImei),
    );

    screenPictures(
      'search_imei',
      prepare: (screen) async {
        await openShop(screen);
        screen.api
          ..reply('GET', searchRoute, found([], patch: {'q': typedImei, 'intent': 'imei'}))
          ..reply('GET', listRoute, imeiServices, headers: {'x-total-count': '3'});
      },
      page: () => const SearchPage(text: typedImei),
      after: (screen) => screen.tap(find.text('Choose a service for it')),
    );

    screenPictures(
      'search_nothing',
      prepare: (screen) async {
        await openShop(screen);
        screen.api.reply('GET', searchRoute, found([], patch: {'didYouMean': 'griffin'}));
      },
      page: () => const SearchPage(),
      after: (screen) => _search(screen, 'grifin'),
    );

    screenPictures(
      'search_offline',
      prepare: (screen) async {
        await openShop(screen);
        screen.api.on('GET', searchRoute, (_) => FakeReply.unreachable());
      },
      page: () => const SearchPage(),
      after: (screen) => _search(screen, 'griffin'),
    );
  });

  group('before a search', () {
    testScreen('starts in the field, with the camera, the recent and the popular searches', (screen) async {
      await openShop(screen, recent: _recent);
      await screen.show(const SearchPage());
      expect(_isFocused(screen), isTrue);
      expect(_asked(screen), ['']);
      for (final text in ['Recent searches', ..._recent, 'Popular searches', 'icloud', 'alien tool']) {
        expect(find.text(text), findsOneWidget);
      }
      await screen.tap(find.text('Scan an IMEI'));
      await screen.tap(find.bySemanticsLabel('Scan an IMEI').first);
      expect(screen.routes.scans, 2);
    });

    testScreen('a recent search is made again, or put in the field for another word', (screen) async {
      await openShop(screen, recent: _recent);
      screen.api.reply('GET', searchRoute, found(griffins));
      await screen.show(const SearchPage());
      screen.tester.testTextInput.hide();
      await screen.tap(find.bySemanticsLabel('Fill in gsx check'));
      expect(screen.tester.testTextInput.isVisible, isTrue);
      expect(_fieldText(screen), 'gsx check ');
      expect(_asked(screen), ['', 'gsx check ']);
      expect(_searched(screen), isEmpty);

      await screen.tap(find.bySemanticsLabel('Clear the search'));
      expect(_fieldText(screen), isEmpty);
      await screen.tap(find.text('gsx check'));
      expect(_searched(screen), ['gsx check']);
      expect(screen.container.read(recentSearchesProvider).value, ['gsx check', 'griffin', 'samsung frp']);
    });

    testScreen('the recent searches can be forgotten', (screen) async {
      await openShop(screen, recent: ['icloud']);
      await screen.show(const SearchPage());
      expect(find.text('icloud'), findsOneWidget);
      await screen.tap(find.text('Clear'));
      expect(find.text('Recent searches'), findsNothing);
      // It is popular too, and now shown there.
      expect(find.text('icloud'), findsOneWidget);
      expect(await screen.app.jsonStore.read('preference.recentSearches'), isNull);
    });

    testScreen('without an answer there are still the camera and the recent searches', (screen) async {
      screen.api
        ..example('GET', '/store/v1/config')
        ..on('GET', suggestRoute, (_) => FakeReply.unreachable());
      await screen.app.jsonStore.write('preference.recentSearches', _recent);
      await screen.show(const SearchPage());
      expect(find.text('griffin'), findsOneWidget);
      expect(find.text('Popular searches'), findsNothing);
      await screen.type(_field, 'frp');
      await screen.pass();
      screen.api.reply('GET', searchRoute, found(griffins));
      await screen.tap(find.text('Search for “frp”'));
      expect(_searched(screen), ['frp']);
      expect(find.byType(ServiceTile), findsNWidgets(4));
    });

    testScreen('going back into the field asks again after answers that failed', (screen) async {
      var online = false;
      screen.api
        ..example('GET', '/store/v1/config')
        ..on('GET', suggestRoute, (sent) => online ? suggestions(sent) : problemReply(500, 'INTERNAL_ERROR'));
      await screen.show(const SearchPage());
      await screen.type(_field, 'samsung f');
      await screen.pass();
      online = true;
      await screen.type(_field, 'samsung fr');
      await screen.pass();
      // Two failures in a row: the box waits until it is opened again.
      expect(_asked(screen), ['', 'samsung f']);

      FocusManager.instance.primaryFocus!.unfocus();
      await screen.pass();
      await screen.tap(_field);
      expect(_asked(screen), ['', 'samsung f', 'samsung fr']);
      expect(find.text('Samsung FRP Bypass'), findsOneWidget);
    });
  });

  group('while typing', () {
    testScreen('offers phrases, services and filters', (screen) async {
      await openShop(screen);
      await screen.show(const SearchPage());
      await screen.type(_field, 'samsung fr');
      await screen.pass();
      expect(_asked(screen), ['', 'samsung fr']);
      expect(find.text('Popular searches'), findsNothing);
      expect(find.text('Search for “samsung fr”'), findsOneWidget);
      expect(find.text('Did you mean samsung frame?'), findsOneWidget);
      expect(find.text(r'$20.55'), findsOneWidget);
      expect(find.text('Samsung · On request'), findsOneWidget);
      expect(find.text('In stock'), findsOneWidget);
      expect(find.text('Category: Samsung Services (3)'), findsOneWidget);

      // What is typed already is plain, the rest is bold.
      final phrase = screen.tester.widget<RichText>(find.text('samsung frp', findRichText: true).first);
      final weights = <String, FontWeight?>{};
      phrase.text.visitChildren((span) {
        if (span case TextSpan(:final text?, :final style)) weights[text] = style?.fontWeight;
        return true;
      });
      expect(weights, {'samsung fr': null, 'p': FontWeight.w700});
    });

    testScreen('a phrase searches', (screen) async {
      await openShop(screen);
      screen.api.reply('GET', searchRoute, found(griffins));
      await screen.show(const SearchPage(text: 'samsung fr'));
      await screen.tap(find.text('samsung frp bypass'));
      expect(_searched(screen), ['samsung frp bypass']);
      expect(_fieldText(screen), 'samsung frp bypass');
      expect(find.byType(ServiceTile), findsNWidgets(4));
      expect(screen.container.read(recentSearchesProvider).value, ['samsung frp bypass']);
    });

    testScreen('a service opens its page', (screen) async {
      await openShop(screen);
      await screen.show(const SearchPage(text: 'samsung fr'));
      await screen.tap(find.text('Samsung FRP Bypass'));
      expect(screen.routes.visited, [const AppDestination.service('service-22')]);
      expect(_searched(screen), isEmpty);
      expect(screen.container.read(recentSearchesProvider).value, ['samsung fr']);
    });

    testScreen('a filter opens the list with the words it does not stand for', (screen) async {
      await openShop(screen);
      await screen.show(const SearchPage(text: 'samsung fr'));
      await screen.tap(find.text('Brand: Samsung (12)'));
      await screen.tap(find.text('Category: Samsung Services (3)'));
      expect(screen.routes.visited, [
        const AppDestination.services(search: 'fr', brands: ['Samsung']),
        const AppDestination.services(search: 'fr', categories: ['7-Samsung Services']),
      ]);
    });

    testScreen('a merchant sees the own price, and never the public one before it', (screen) async {
      await openShop(screen);
      final answer = Completer<void>();
      final example = (contractRoute('GET', '/client/services').example! as List<Object?>).first! as Map;
      screen.api.on('GET', '/client/services', (_) async {
        await answer.future;
        return FakeReply(
          200,
          [
            {...example, 'id': 21, 'currency': 'USD', 'price': '18.0000'},
          ],
          {'x-total-count': '1'},
        );
      });
      await screen.signIn(AccountFamily.client);
      await screen.show(const SearchPage(text: 'samsung fr'));
      expect(find.text('Samsung · On request'), findsOneWidget);
      expect(find.text(r'$20.55'), findsNothing);
      expect(find.byType(Bone), findsNWidgets(2));
      answer.complete();
      await screen.pass();
      expect(find.text(r'$18.00'), findsOneWidget);
      expect(find.text('Not available'), findsOneWidget);
    });

    testScreen('only signs are no search', (screen) async {
      await openShop(screen);
      await screen.show(const SearchPage());
      await _search(screen, '&&');
      expect(_searched(screen), isEmpty);
      expect(find.text('No services match'), findsOneWidget);
      expect(find.text('Popular searches'), findsOneWidget);
    });
  });

  group('results', () {
    testScreen('come once it is searched for, the best match first', (screen) async {
      await openShop(screen);
      screen.api.reply('GET', searchRoute, found(griffins));
      await screen.show(const SearchPage());
      await _search(screen, ' griffin ');
      expect(_searched(screen), ['griffin']);
      expect(_isFocused(screen), isFalse);
      expect(find.bySemanticsLabel('4 services'), findsOneWidget);
      expect(find.text('Best match'), findsOneWidget);
      expect(find.text(r'$43.30'), findsOneWidget);
      final first = screen.tester.getTopLeft(find.byType(ServiceTile).first);
      expect(screen.tester.getTopLeft(find.text('Best match')).dy, greaterThan(first.dy));
      await screen.tap(find.byType(ServiceTile).at(1));
      expect(screen.routes.services.single.service.id, 2);
      expect(screen.routes.services.single.imei, isNull);
      expect(screen.container.read(recentSearchesProvider).value, ['griffin']);
    });

    testScreen('wait with grey shapes', (screen) async {
      await openShop(screen);
      final answer = Completer<FakeReply>();
      screen.api.on('GET', searchRoute, (_) => answer.future);
      await screen.show(const SearchPage());
      await _search(screen, 'griffin');
      expect(find.byType(ServiceCardBones), findsNWidgets(6));
      answer.complete(FakeReply(200, found(griffins)));
      await screen.pass();
      expect(find.byType(ServiceCardBones), findsNothing);
      expect(find.byType(ServiceTile), findsNWidgets(4));
    });

    testScreen('load further pages on the way down', (screen) async {
      await openShop(screen);
      screen.api.on('GET', searchRoute, (request) {
        final page = int.parse(request.query['page']!.single);
        final first = (page - 1) * 24 + 1;
        final hits = [for (var id = first; id < first + 24 && id <= 30; id++) serviceJson(id, 'Service $id', '1.0000')];
        return FakeReply(200, found(hits, total: 30, page: page));
      });
      await screen.show(const SearchPage());
      await _search(screen, 'griffin');
      await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, -2600));
      await screen.pass();
      await screen.tester.drag(find.byType(CustomScrollView), const Offset(0, -2600));
      await screen.pass();
      expect([for (final sent in screen.api.sent('GET', searchRoute)) sent.query['page']!.single], ['1', '2']);
      expect(find.text('Service 30'), findsOneWidget);
      expect(find.text('Best match'), findsNothing);
    });

    testScreen('a correction is searched for with a tap', (screen) async {
      await openShop(screen);
      screen.api
        ..reply('GET', searchRoute, found([], patch: {'didYouMean': 'griffin'}))
        ..reply('GET', searchRoute, found(griffins));
      await screen.show(const SearchPage());
      await _search(screen, 'grifin');
      expect(find.text('No services match'), findsOneWidget);
      await screen.tap(find.text('Did you mean griffin?'));
      expect(_searched(screen), ['grifin', 'griffin']);
      expect(_fieldText(screen), 'griffin');
      expect(find.byType(ServiceTile), findsNWidgets(4));
    });

    testScreen('nothing found leads to a popular search', (screen) async {
      await openShop(screen);
      screen.api
        ..reply('GET', searchRoute, found([]))
        ..reply('GET', searchRoute, found(griffins));
      await screen.show(const SearchPage());
      await _search(screen, 'grifin');
      expect(find.textContaining('start from a popular search'), findsOneWidget);
      await screen.tap(find.text('alien tool'));
      expect(_searched(screen), ['grifin', 'alien tool']);
    });

    testScreen('say when they are only the best matches, or come from the simple search', (screen) async {
      await openShop(screen);
      screen.api.reply(
        'GET',
        searchRoute,
        found(griffins, patch: {'truncated': true, 'engine': 'fallback', 'facets': null}),
      );
      await screen.show(const SearchPage());
      await _search(screen, 'griffin');
      expect(find.text('Showing the best matches'), findsOneWidget);
      expect(find.text('Simple search is in use right now'), findsOneWidget);
      // The database does not know which one fits best.
      expect(find.text('Best match'), findsNothing);
    });

    testScreen('a failure can be tried again, also by searching for the same once more', (screen) async {
      await openShop(screen);
      screen.api
        ..problem('GET', searchRoute, 500, 'INTERNAL_ERROR')
        ..problem('GET', searchRoute, 500, 'INTERNAL_ERROR')
        ..reply('GET', searchRoute, found(griffins));
      await screen.show(const SearchPage());
      await _search(screen, 'griffin');
      expect(find.text('This did not work'), findsOneWidget);
      expect(find.textContaining('req-1'), findsOneWidget);
      await _search(screen, 'griffin');
      expect(_searched(screen), ['griffin', 'griffin']);
      expect(find.text('This did not work'), findsOneWidget);
      await screen.tap(find.text('Try again'));
      expect(find.byType(ServiceTile), findsNWidgets(4));
    });

    testScreen('stay when they cannot be read again', (screen) async {
      await openShop(screen);
      screen.api
        ..reply('GET', searchRoute, found(griffins))
        ..on('GET', searchRoute, (_) => FakeReply.unreachable());
      await screen.show(const SearchPage());
      await _search(screen, 'griffin');
      await screen.tester.fling(find.byType(CustomScrollView), const Offset(0, 400), 800);
      await screen.pass(300);
      // One for the services on screen, and three tries to reach the server again.
      expect(_searched(screen), hasLength(4));
      expect(find.byType(ServiceTile), findsNWidgets(4));
      expect(find.textContaining('connection'), findsOneWidget);
    });

    testScreen('wait behind the suggestions: back returns to them first, and then leaves', (screen) async {
      await openShop(screen);
      screen.api.reply('GET', searchRoute, found(griffins));
      await screen.show(const Placeholder());
      unawaited(
        Navigator.push(
          screen.tester.element(find.byType(Placeholder)),
          MaterialPageRoute<void>(builder: (_) => const SearchPage()),
        ),
      );
      await screen.pass();
      await _search(screen, 'griffin');
      await screen.tap(_field);
      expect(find.byType(ServiceTile), findsNothing);
      expect(find.text('Search for “griffin”'), findsOneWidget);
      await screen.type(_field, 'griffin tool');
      await screen.pass();
      await screen.tester.binding.handlePopRoute();
      await screen.pass();
      expect(_fieldText(screen), 'griffin');
      expect(_isFocused(screen), isFalse);
      expect(find.byType(ServiceTile), findsNWidgets(4));

      // The same search once more keeps the services that are there.
      await _search(screen, 'griffin');
      expect(find.byType(ServiceTile), findsNWidgets(4));
      expect(_searched(screen), ['griffin']);

      await screen.tap(find.bySemanticsLabel('Back'));
      await screen.pass();
      expect(find.byType(SearchPage), findsNothing);
    });

    testScreen('give way to an empty field when it is cleared', (screen) async {
      await openShop(screen);
      screen.api.reply('GET', searchRoute, found(griffins));
      await screen.show(const SearchPage(text: 'griffin'));
      await _search(screen, 'griffin');
      await screen.tap(find.bySemanticsLabel('Clear the search'));
      expect(_isFocused(screen), isTrue);
      expect(find.text('Popular searches'), findsOneWidget);
      expect(find.byType(ServiceTile), findsNothing);
      expect(_asked(screen), ['griffin', '']);
    });
  });

  group('an IMEI', () {
    testScreen('leads to the services that take one and goes along with them', (screen) async {
      await openShop(screen);
      screen.api
        ..reply('GET', searchRoute, found([], patch: {'q': typedImei, 'intent': 'imei'}))
        ..reply('GET', listRoute, imeiServices, headers: {'x-total-count': '3'});
      await screen.show(const SearchPage());
      await screen.type(_field, '35693803 564380 9');
      await screen.pass();
      expect(find.text('This looks like an IMEI'), findsOneWidget);
      expect(find.text(typedImei), findsOneWidget);
      await screen.tap(find.text('Choose a service for it'));
      expect(find.text('Services for this IMEI'), findsOneWidget);
      expect(screen.tester.widget<ImeiBoxes>(find.byType(ImeiBoxes)).imei, typedImei);
      expect(screen.api.sent('GET', listRoute).single.query['type'], ['imei']);
      expect(find.text('Best match'), findsNothing);
      await screen.tap(find.byType(ServiceTile).first);
      expect(screen.routes.services.single.service.id, 11);
      expect(screen.routes.services.single.imei, typedImei);
      expect(screen.container.read(recentSearchesProvider).value, isEmpty);
    });

    testScreen('shows the services the search itself gives for it', (screen) async {
      await openShop(screen);
      screen.api.reply('GET', searchRoute, found(imeiServices, patch: {'q': typedImei, 'intent': 'imei'}));
      await screen.show(const SearchPage());
      await _search(screen, typedImei);
      expect(find.byType(ServiceTile), findsNWidgets(3));
      expect(find.text('Best match'), findsNothing);
      expect(screen.api.sent('GET', listRoute), isEmpty);
    });

    testScreen('without a service for it says so', (screen) async {
      await openShop(screen);
      screen.api
        ..reply('GET', searchRoute, found([], patch: {'q': typedImei, 'intent': 'imei'}))
        ..reply('GET', listRoute, <Object?>[], headers: {'x-total-count': '0'});
      await screen.show(const SearchPage());
      await _search(screen, typedImei);
      expect(find.text('The shop has no service for an IMEI right now.'), findsOneWidget);
    });
  });
}
