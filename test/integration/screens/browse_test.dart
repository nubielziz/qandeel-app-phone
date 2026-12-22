import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/pictures.dart' show nameOfType;
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/format/money_format.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/features/catalog/presentation/home_sections.dart';
import 'package:imei_hub/features/catalog/presentation/service_about.dart';
import 'package:imei_hub/features/catalog/presentation/services_parts.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

import '../support/local_backend.dart';
import '../support/real_phone.dart';

const _imei = '490154203237518';

typedef _Offer = ({int id, String slug, String title, ServiceType type});

/// What the API itself lists, past the screens and their controllers.
Future<List<_Offer>> _offers(
  RealPhone phone, {
  ServiceType? type,
  (String, SortOrder) sort = ('group', SortOrder.asc),
}) async {
  final offers = <_Offer>[];
  while (true) {
    final page = await phone.container
        .read(apiClientProvider)
        .list(
          '/store/v1/services',
          query: listQuery(start: offers.length, limit: 100, sort: [sort], filters: {'type': type?.wire}),
          decodeItem: (json) => switch (json) {
            {'id': final int id, 'slug': final String slug, 'title': final String title, 'type': final String type} => (
              id: id,
              slug: slug,
              title: title,
              type: ServiceType.values.firstWhere((known) => known.wire == type),
            ),
            _ => throw FormatException('$json'),
          },
        );
    offers.addAll(page.items);
    if (page.items.isEmpty || offers.length >= page.total) return offers;
  }
}

/// Waits for the home page with everything on it.
Future<void> _home(RealPhone phone) async {
  await phone.sees(find.byType(HomeSectionView));
  await phone.look(800);
}

ScrollPosition _pageOf(RealPhone phone) => phone.tester
    .stateList<ScrollableState>(find.byType(Scrollable).hitTestable())
    .map((page) => page.position)
    .firstWhere((position) => position.axis == Axis.vertical);

/// Reads the open page down, also what loads on the way, until [isAll] says so of the words of a stop, or nothing more comes.
Future<void> _readDown(RealPhone phone, bool Function(List<String> words) isAll) async {
  final page = _pageOf(phone);
  final still = Stopwatch()..start();
  while (still.elapsedMilliseconds < 3000) {
    await phone.look(120);
    if (isAll(phone.words)) return;
    final loads = find.byType(Breathing).evaluate().isNotEmpty;
    if (loads || page.pixels >= page.maxScrollExtent) continue;
    page.jumpTo(math.min(page.pixels + 450, page.maxScrollExtent));
    still.reset();
  }
}

/// The titles of [wanted] in the order in which the open page shows them on the way down.
Future<List<String>> _readTitles(RealPhone phone, Set<String> wanted) async {
  final seen = <String>{};
  await _readDown(phone, (words) {
    seen.addAll(words.where(wanted.contains));
    return seen.length == wanted.length;
  });
  return seen.toList();
}

/// Taps [what] where it stands: [RealPhone.tap] scrolls it up under the bar of a long page.
Future<void> _touch(RealPhone phone, Object what) async {
  await phone.tester.tap((await phone.sees(what)).first);
  await phone.look(400);
}

/// Scrolls down until [what] is built, and puts it in the middle of the screen.
Future<Finder> _bring(RealPhone phone, Finder what) async {
  final page = _pageOf(phone);
  while (what.evaluate().isEmpty && page.pixels < page.maxScrollExtent) {
    page.jumpTo(math.min(page.pixels + 300, page.maxScrollExtent));
    await phone.look(100);
  }
  await phone.sees(what);
  await Scrollable.ensureVisible(what.evaluate().first, alignment: 0.5);
  await phone.look(300);
  return what;
}

Future<void> _search(RealPhone phone, String text) async {
  await phone.type(find.byType(EditableText), text);
  await phone.tester.testTextInput.receiveAction(TextInputAction.search);
  await phone.look(100);
}

/// A section of the home page for one test. Gives its title.
Future<String> _section(Map<String, Object?> input) async {
  final title = 'E2E ${LocalBackend.freshEmail('browse').split('@').first}';
  final backend = LocalBackend.instance;
  final row = await backend.staff('createHomeSection', [
    {'title': title, ...input},
  ]);
  addTearDown(() => backend.staff('deleteHomeSection', [(row! as Map<String, dynamic>)['id']]));
  return title;
}

Finder _viewAllOf(String section) => find.descendant(
  of: find.ancestor(of: find.text(section), matching: find.byType(Row)).first,
  matching: find.text('View all'),
);

Set<String> _wordsOf(String title) => title.toLowerCase().split(RegExp('[^a-z0-9]+')).toSet();

/// The lines of a CSV file, each by the names of its heading.
List<Map<String, String>> _rowsOf(List<int> file) {
  final [heading, ...rows] = [
    for (final line in const LineSplitter().convert(utf8.decode(file)))
      if (line.isNotEmpty)
        [
          for (final field in RegExp('(?:"((?:[^"]|"")*)"|([^,]*)),').allMatches('$line,'))
            field[1]?.replaceAll('""', '"') ?? field[2]!,
        ],
  ];
  return [
    for (final row in rows) {for (final (index, name) in heading.indexed) name: row[index]},
  ];
}

void main() {
  usePhones();

  phoneTest('a visitor reads the services by price down to the last one, and comes back to the same place', (
    phone,
  ) async {
    await phone.tap('Browse services');
    await _home(phone);
    final counts = <ServiceType, int>{};
    for (final offer in await _offers(phone)) {
      counts.update(offer.type, (count) => count + 1, ifAbsent: () => 1);
    }
    final type = counts.keys.reduce((most, type) => counts[type]! > counts[most]! ? type : most);
    await phone.tap('Services');
    await phone.tap(nameOfType(type));
    await phone.tap(find.bySemanticsLabel(RegExp('^Filter')));
    await phone.tap(find.widgetWithText(ChoiceField, 'Sort by'));
    await phone.tap('Price: low to high');
    await phone.tap('Show services');

    final offered = {for (final offer in await _offers(phone, type: type, sort: ('price', SortOrder.asc))) offer.title};
    expect(await _readTitles(phone, offered), offered.toList());

    final last = await _bring(phone, find.text(offered.last));
    final place = _pageOf(phone).pixels;
    await _touch(phone, last);
    await phone.sees(find.bySemanticsLabel('Share'));
    await phone.sees(offered.last);
    await phone.back();
    await phone.sees(offered.last);
    expect(_pageOf(phone).pixels, place);
  });

  phoneTest('all of the featured services are the whole shop, whatever the list was left with', (phone) async {
    final section = await _section({'kind': 'services', 'source': 'featured'});
    await phone.tap('Browse services');
    await _home(phone);
    final offered = await _offers(phone);
    await phone.tap('Services');
    await phone.tap(nameOfType(offered.last.type));
    await phone.tap('Home');
    await _bring(phone, find.text(section));
    await _touch(phone, _viewAllOf(section));

    final titles = {for (final offer in offered) offer.title};
    final seen = await _readTitles(phone, titles);
    expect(titles.difference(seen.toSet()), isEmpty, reason: 'The page of all services leaves these out.');
  });

  phoneTest('what staff put on the home page leads into the app or out to the browser', (phone) async {
    final offered = await _offers(phone);
    final service = await phone.container
        .read(apiClientProvider)
        .get('/store/v1/services/${offered.first.slug}', decode: (json) => json! as Map<String, dynamic>);
    final group = await _section({
      'kind': 'services',
      'source': 'manual',
      'entries': [
        {'kind': 'group', 'id': (service['category'] as Map<String, dynamic>)['id']},
      ],
    });
    await _section({
      'kind': 'voice_search_bot',
      'voiceSearch': {
        'eyebrow': 'Voice search',
        'body': 'Say what you need.',
        'cta': 'Ask the bot',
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
            'serviceIds': [for (final offer in offered.take(3)) offer.id],
          },
        ],
      },
    });
    await phone.tap('Browse services');
    await _home(phone);
    await _touch(phone, await _bring(phone, find.text('Ask the bot')));
    expect(phone.app.launcher.outside, [Uri.parse('https://t.me/integration_test_bot')]);
    await _bring(phone, find.text(group));
    await _touch(phone, _viewAllOf(group));
    await phone.sees(find.widgetWithText(ServiceTile, offered.first.title));
    await phone.back();
    await phone.sees(group);
  });

  phoneTest('an IMEI goes from the search to the order form, and no private word is kept', (phone) async {
    final merchant = await LocalBackend.instance.newAccount(isMerchant: true);
    await phone.signIn(merchant);
    await _home(phone);
    late final String title;
    for (final offer in await _offers(phone, type: ServiceType.imei)) {
      final takesOneImei = await phone.container
          .read(apiClientProvider)
          .get(
            '/store/v1/services/${offer.slug}',
            decode: (json) => switch (json) {
              {'fields': [{'fieldType': 'imei'}], 'quantity': {'max': 1}} => true,
              _ => false,
            },
          );
      if (!takesOneImei || offer.title.contains(RegExp(r'\d{5}'))) continue;
      title = offer.title;
      break;
    }

    await _touch(phone, 'Search or enter an IMEI');
    await _search(phone, title);
    await phone.sees(find.widgetWithText(ServiceTile, title));
    for (final private in ['+44 20 7946 0000', merchant.email, _imei]) {
      await _search(phone, private);
    }
    await phone.sees('Services for this IMEI');
    await _touch(phone, await _bring(phone, find.text(title)));
    await phone.tap('Order now');
    await phone.sees('This IMEI is valid.');

    await phone.open();
    await _home(phone);
    await _touch(phone, 'Search or enter an IMEI');
    await phone.sees('Recent searches');
    expect(phone.words, contains(title));
    for (final private in ['7946', merchant.email, _imei]) {
      expect(phone.words, isNot(contains(contains(private))));
    }
  });

  phoneTest('the answer of an older search never takes the place of a newer one', (phone) async {
    await phone.tap('Browse services');
    await _home(phone);
    final titles = [for (final offer in await _offers(phone)) offer.title];
    final older = titles.first;
    final newer = titles.firstWhere((title) => _wordsOf(title).intersection(_wordsOf(older)).isEmpty);
    await _touch(phone, 'Search or enter an IMEI');
    final newerIsThere = Completer<void>();
    phone.app.network.beforeNextAnswer('/store/v1/search', () => newerIsThere.future);
    await _search(phone, older);
    await phone.look(300);
    await _search(phone, newer);
    await phone.sees(find.widgetWithText(ServiceTile, newer));
    expect(phone.app.network.paths.where((path) => path.endsWith('/store/v1/search')), hasLength(2));
    newerIsThere.complete();
    await phone.look(800);
    expect(find.widgetWithText(ServiceTile, newer), findsOneWidget);
    expect(find.widgetWithText(ServiceTile, older), findsNothing);
  });

  phoneTest('a first start without a network says so on every page, and all of them recover with it', (phone) async {
    phone.app.network.offline = true;
    await phone.tap('Browse services');
    await phone.sees('You are offline');
    await phone.tap('Services');
    await phone.sees('You are offline');
    await _touch(phone, 'Search or enter an IMEI');
    await _search(phone, 'unlock');
    await phone.sees('You are offline');
    phone.app.network.offline = false;
    await phone.tap('Try again');
    await phone.seesNoMore('You are offline');
    await phone.back();
    await phone.sees(find.byType(ServiceTile));
    await phone.tap('Home');
    await phone.seesNoMore('You are offline', within: const Duration(seconds: 5));
    await phone.tap('Services');
    await phone.sees(find.byType(CategoryCard));
  });

  phoneTest('a later start without a network shows the stored home page, and "Try again" reads a service', (
    phone,
  ) async {
    await phone.tap('Browse services');
    await _home(phone);
    final stored = phone.words;
    await phone.open();
    phone.app.network.offline = true;
    await phone.tap('Browse services');
    await phone.look(1000);
    expect(phone.words, stored);

    await _touch(phone, await _bring(phone, find.byType(ServiceTile)));
    await phone.sees('You are offline');
    // Time to read it.
    await phone.look();
    phone.app.network.offline = false;
    await phone.tap(find.text('Try again'));
    await phone.sees(find.byType(ServiceAbout));
  });

  phoneTest('the price list of a merchant and its file name the same prices', (phone) async {
    await phone.signIn(await LocalBackend.instance.newAccount(isMerchant: true));
    await _home(phone);
    await phone.tap('Services');
    await phone.tap(find.bySemanticsLabel('Price list'));
    await phone.tap('Export CSV');
    await phone.sees('File saved');
    final missing = {
      for (final {'name': name, 'price': price, 'currency': currency} in _rowsOf(phone.system.saved.single.bytes))
        (name, formatMoney(Money.parse(price, currency))),
    };
    expect(missing, isNotEmpty);
    await _readDown(phone, (words) {
      // Behind a name stand the delivery time, if there is one, and the price.
      missing.removeWhere(
        (row) => words.indexed.any((word) => word.$2 == row.$1 && words.skip(word.$1 + 1).take(2).contains(row.$2)),
      );
      return missing.isEmpty;
    });
    expect(missing, isEmpty);
  });
}
