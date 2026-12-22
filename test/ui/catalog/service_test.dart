import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/catalog/presentation/service_page.dart';
import 'package:imei_hub/features/catalog/presentation/service_text.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'service_samples.dart';

/// A service with everything a page can hold.
Map<String, dynamic> _fullService() => sampleService({
  'title': 'Samsung Galaxy Network Unlock Code',
  'summary': 'The code that frees the phone from its carrier.',
  'brand': 'Samsung',
  'network': 'AT&T',
  'country': 'US',
  'availability': 'in_stock',
  'deliveryMinutes': 90,
  'price': samplePrice('0.6200', tax: '0.0992', gross: '0.7192', rate: '16.0000'),
  'descriptionMd': '''
## What it does
The code opens the phone for **every** carrier. See [the rules](/en/pages/terms) first.

- Galaxy S and Note
- Galaxy A, M and F
- Watches with a SIM card

The unlock stays after an update and after a reset. It is official: the carrier itself takes the phone off its list, so nothing on the phone is changed and its warranty stays as it was.

Phones that were reported lost or stolen are refused. The shop checks this before the order goes out, and the amount comes back in full when that happens.

The code arrives in the app and by email. Put in a SIM card of another carrier, start the phone, and type the code when it asks for one. It has to be typed only once.''',
  'requirementsMd': r'Dial `*#06#` on the phone to see its IMEI.',
  'quantity': {
    'min': 1,
    'max': 25,
    'options': [5, 10, 25],
  },
  'fields': [
    sampleField('imei', 'IMEI list', 'imei_bulk'),
    sampleField('model', 'Model', 'select', options: ['Galaxy S', 'Galaxy A', 'Watch']),
    sampleField('note', 'Note', 'text', isRequired: false),
  ],
  'faqs': [
    {'question': 'What happens when the code does not work?', 'answerMd': 'The amount comes back to you.'},
    {'question': 'Does it work abroad?', 'answerMd': 'Yes.'},
  ],
});

Future<void> _merchant(LiveScreen screen, {Map<String, dynamic>? detail, Map<int, String> prices = ownPrices}) async {
  answerService(screen, detail: detail ?? sampleService());
  answerOwnPrices(screen, prices);
  await screen.signIn(AccountFamily.client);
}

Future<void> _customer(LiveScreen screen, Map<String, dynamic> detail, {String country = 'GB'}) async {
  answerService(screen, detail: detail);
  await screen.signIn(AccountFamily.store, account: {'country': country, 'currency': 'USD'});
}

Future<void> _visitor(LiveScreen screen, {Map<String, dynamic>? detail}) async {
  answerService(screen, detail: detail);
  await _signedOut(screen);
}

Future<void> _signedOut(LiveScreen screen) =>
    screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).restore);

const _guests = {'GUEST_CHECKOUT': 'true'};

void main() {
  setUpAll(loadAppFont);

  screenPictures(
    'service_board',
    prepare: _merchant,
    page: () => ServicePage(slug: 'gsx-full', known: knownService(), heroTag: 'card'),
  );
  screenPictures(
    'service_full',
    prepare: (screen) => _customer(screen, _fullService()),
    page: () => const ServicePage(slug: 'galaxy-unlock'),
    height: 1760,
  );
  screenPictures(
    'service_sign_in',
    prepare: (screen) =>
        _visitor(screen, detail: sampleService({'type': 'rent', 'brand': '', 'title': 'Unlock tool, 24 hours'})),
    page: () => const ServicePage(slug: 'gsx-full'),
  );
  screenPictures(
    'service_not_on_sale',
    prepare: _visitor,
    page: () => const ServicePage(slug: 'gsx-full'),
  );
  screenPictures(
    'service_offline',
    prepare: (screen) async {
      for (final route in ['/store/v1/config', serviceRoute]) {
        screen.api.on('GET', route, (_) => FakeReply.unreachable());
      }
      await _signedOut(screen);
    },
    page: () => ServicePage(slug: 'gsx-full', known: knownService()),
  );
  screenPictures(
    'service_loading',
    prepare: (screen) async {
      screen.api.on('GET', '/store/v1/config', (_) => Completer<FakeReply>().future);
      await _signedOut(screen);
    },
    page: () => const ServicePage(slug: 'gsx-full'),
  );

  group('ordering', () {
    testScreen('takes the service, the IMEI and the quantity along', (screen) async {
      await _merchant(screen);
      await screen.show(const ServicePage(slug: 'gsx-full', imei: '356938035643809', quantity: 5));
      expect(find.text('Your price'), findsOneWidget);
      expect(find.text(r'$0.47'), findsOneWidget);
      expect(find.text(r'$0.62'), findsNothing);
      await screen.tap(find.text('Order now'));
      final order = screen.routes.orders.single;
      expect((order.service.id, order.imei, order.quantity), (40, '356938035643809', 5));
    });

    testScreen('never shows a merchant the public price while its own is on its way or missing', (screen) async {
      final answer = Completer<FakeReply>();
      screen.api.on('GET', '/client/services', (_) => answer.future);
      await _merchant(screen);
      await screen.show(ServicePage(slug: 'gsx-full', known: knownService()));
      expect(find.text(r'$0.62'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Loading your price')), findsOneWidget);
      answer.complete(problemReply(500, 'INTERNAL'));
      await screen.pass();
      expect(find.text(r'$0.62'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Your price could not be loaded')), findsOneWidget);
      await screen.tap(find.text('Order now'));
      expect(screen.routes.orders, hasLength(1));
    });

    testScreen('says that an account may not buy it', (screen) async {
      await _merchant(screen, prices: {});
      await screen.show(const ServicePage(slug: 'gsx-full'));
      expect(find.text('Order now'), findsNothing);
      expect(find.text('This service is not available for your account.'), findsOneWidget);
      await screen.tap(find.text('Contact support'));
      expect(screen.routes.visited, [const AppDestination.support()]);
    });

    testScreen('sends a customer with a file service to the team', (screen) async {
      await _customer(screen, sampleService({'type': 'file'}));
      await screen.show(const ServicePage(slug: 'gsx-full'));
      expect(find.text('Order now'), findsNothing);
      expect(find.textContaining('File services are handled by our team.'), findsOneWidget);
      expect(find.text('How it runs'), findsNothing);
      await screen.tap(find.text('Contact support'));
      expect(screen.routes.visited, [const AppDestination.support()]);
    });

    testScreen('lets a merchant order a file service', (screen) async {
      await _merchant(screen, detail: sampleService({'type': 'file'}));
      await screen.show(const ServicePage(slug: 'gsx-full'));
      expect(find.text('Handled by our team'), findsOneWidget);
      await screen.tap(find.text('Order now'));
      expect(screen.routes.orders, hasLength(1));
    });

    testScreen('asks a visitor to sign in where the checkout needs an account', (screen) async {
      await _visitor(screen, detail: sampleService());
      await screen.show(const ServicePage(slug: 'gsx-full'));
      expect(find.text('Order now'), findsNothing);
      expect(find.text('Sign in to order this service.'), findsOneWidget);
      await screen.tap(find.widgetWithText(AppButton, 'Sign in'));
      expect(screen.routes.visited, [const AppDestination.signIn()]);
    });

    testScreen('lets a visitor order where build and shop allow it', environment: _guests, (screen) async {
      await _visitor(screen, detail: sampleService());
      await screen.show(const ServicePage(slug: 'gsx-full'));
      expect(find.text('Price'), findsWidgets);
      expect(find.text('Securely, at the checkout'), findsOneWidget);
      expect(find.text('Tax is added at checkout, based on your country.'), findsOneWidget);
      await screen.tap(find.text('Order now'));
      expect(screen.routes.orders, hasLength(1));
    });
  });

  group('prices', () {
    testScreen('ask with the country of a customer and name its tax', (screen) async {
      await _customer(screen, _fullService(), country: 'US');
      await screen.show(const ServicePage(slug: 'galaxy-unlock'));
      final query = screen.api.sent('GET', serviceRoute).last.query;
      expect(query['buyerCountry'], ['US']);
      expect(query['currency'], ['USD']);
      expect(find.text('Price per unit'), findsOneWidget);
      expect(find.text(r'$0.62'), findsWidgets);
      expect(find.text('Tax per unit, 16%'), findsOneWidget);
      expect(find.text('5 units'), findsOneWidget);
      expect(find.text(r'about $3.10'), findsOneWidget);
    });

    testScreen('say nothing of a tax where the shop takes none', (screen) async {
      await _customer(screen, sampleService(), country: 'JO');
      await screen.show(const ServicePage(slug: 'gsx-full'));
      expect(find.text('How it runs'), findsOneWidget);
      expect(find.textContaining('Tax'), findsNothing);
    });

    testScreen('ask without a country for a merchant, and name no tax', (screen) async {
      await _merchant(
        screen,
        detail: sampleService({
          'quantity': {'min': 10, 'max': 10, 'options': <int>[]},
        }),
      );
      await screen.show(const ServicePage(slug: 'gsx-full'));
      expect(screen.api.sent('GET', serviceRoute).last.query.containsKey('buyerCountry'), isFalse);
      expect(find.text('10 per order'), findsOneWidget);
      expect(find.text('10 units'), findsOneWidget);
      expect(find.text(r'$4.70'), findsOneWidget);
      expect(find.text('Your price per unit'), findsOneWidget);
      expect(find.textContaining('Tax'), findsNothing);
      expect(find.textContaining('The order form shows your exact total.'), findsOneWidget);
    });

    testScreen('name the smallest order of a range', (screen) async {
      await _merchant(
        screen,
        detail: sampleService({
          'availability': 'in_stock',
          'quantity': {'min': 5, 'max': 50, 'options': <int>[]},
        }),
      );
      await screen.show(const ServicePage(slug: 'gsx-full'));
      expect(find.text('Smallest order, 5 units'), findsOneWidget);
      expect(find.text(r'$2.35'), findsOneWidget);
      expect(
        find.text('5 to 50 per order. Instant delivery while stock lasts, otherwise within 6 min'),
        findsOneWidget,
      );
    });
  });

  group('ways from the page', () {
    testScreen('share the address of the website', (screen) async {
      await _merchant(screen);
      await screen.show(ServicePage(slug: 'gsx-full', known: knownService()));
      await screen.tap(find.bySemanticsLabel('Share'));
      expect(screen.phone.shared, ['https://shop.example/en/services/gsx-full']);
    });

    testScreen('lead to the category and to the other services of it', (screen) async {
      await _merchant(screen);
      await screen.show(const ServicePage(slug: 'gsx-full', imei: '356938035643809'));
      const category = AppDestination.services(categories: ['7-Apple GSX Services']);
      await screen.tap(find.text('Apple GSX Services'));
      await screen.tap(find.text('View all'));
      expect(screen.routes.visited, [category, category]);
      expect(find.text('The service of this page'), findsNothing);
      await screen.tap(find.byType(ServiceTile).first);
      expect((screen.routes.services.single.service.id, screen.routes.services.single.imei), (41, '356938035643809'));
      expect(screen.api.sent('GET', '/store/v1/services').single.query['categoryId'], ['7']);
    });

    testScreen('end without a row when the category has nothing else', (screen) async {
      answerService(screen, detail: sampleService(), others: [sampleRow(40, 'The service of this page', '0.6200')]);
      answerOwnPrices(screen, ownPrices);
      await screen.signIn(AccountFamily.client);
      await screen.show(const ServicePage(slug: 'gsx-full'));
      expect(find.text('How it runs'), findsOneWidget);
      expect(find.text('Same category'), findsNothing);
    });

    testScreen('lead from a service that is gone to the list', (screen) async {
      await _visitor(screen);
      await screen.show(ServicePage(slug: 'gsx-full', known: knownService()));
      expect(find.text('This service is not available right now'), findsOneWidget);
      await screen.tap(find.text('Browse services'));
      expect(screen.routes.visited, [const AppDestination.services()]);
    });
  });

  testScreen('reads again after a failure, and keeps what the card knew', (screen) async {
    // A read is repeated twice before the page hears of it.
    for (var i = 0; i < 3; i++) {
      screen.api.on('GET', serviceRoute, (_) => FakeReply.unreachable());
    }
    await _merchant(screen);
    await screen.show(ServicePage(slug: 'gsx-full', known: knownService()));
    await screen.pass(1000);
    expect(find.textContaining('Apple All iPhone'), findsOneWidget);
    expect(find.text('You are offline'), findsOneWidget);
    expect(find.text('Order now'), findsOneWidget);
    await screen.tap(find.text('Try again'));
    expect(find.text('You are offline'), findsNothing);
    expect(find.text('What you need'), findsOneWidget);
  });

  testScreen('gives every target a name and room for a finger', (screen) async {
    final semantics = screen.tester.ensureSemantics();
    await _merchant(screen);
    await screen.show(const ServicePage(slug: 'gsx-full'));
    await expectLater(screen.tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(screen.tester, meetsGuideline(labeledTapTargetGuideline));
    expect(screen.tester.getSemantics(find.text('What you need')), isSemantics(label: 'What you need', isHeader: true));
    semantics.dispose();
  });

  testScreen('opens and closes an answer', (screen) async {
    await _customer(screen, _fullService());
    await screen.show(const ServicePage(slug: 'galaxy-unlock'));
    expect(find.text('Yes.'), findsNothing);
    await screen.tap(find.text('Does it work abroad?'));
    expect(find.text('Yes.'), findsOneWidget);
    await screen.tap(find.text('Does it work abroad?'));
    expect(find.text('Yes.'), findsNothing);
  });

  testScreen('folds a long description and follows its links', (screen) async {
    await _customer(screen, _fullService());
    await screen.show(const ServicePage(slug: 'galaxy-unlock'));
    expect(find.textContaining('reported lost'), findsNothing);
    await screen.tap(find.text('Show all'));
    expect(find.textContaining('reported lost'), findsOneWidget);
    await screen.tester.ensureVisible(find.textContaining('See the rules'));
    await screen.tester.pump();
    await screen.tester.tapOnText(find.textRange.ofSubstring('the rules'));
    expect(screen.routes.visited, [const AppDestination.sitePage('terms')]);
  });

  testScreen('stands there at once when the picture of a card flies to it', (screen) async {
    final answer = Completer<FakeReply>();
    screen.api.on('GET', serviceRoute, (_) => answer.future);
    await _merchant(screen);
    final service = knownService();
    await screen.show(
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ServicePage(slug: service.slug, known: service, heroTag: 'card'),
              ),
            ),
            child: Hero(
              tag: 'card',
              child: SizedBox(width: 160, height: 108, child: service.art.picture()),
            ),
          ),
        ),
      ),
    );
    await screen.tester.tap(find.byType(TextButton));
    await screen.tester.pump();
    await screen.tester.pump(const Duration(milliseconds: 50));
    expect(find.text(service.title), findsOneWidget);
    expect(find.text('Order now'), findsOneWidget);
    answer.complete(FakeReply(200, sampleService()));
    await screen.settle();
    expect(find.text('What you need'), findsOneWidget);
    await screen.tap(find.bySemanticsLabel('Back'));
    await screen.pass(1000);
    expect(find.byType(ServicePage), findsNothing);
  });

  group('the text of staff', () {
    List<(String, String?)> read(String markdown) => [
      for (final block in blocksOf(markdown)) (wordsOf(block.text).map((words) => words.text).join(), block.mark),
    ];

    test('loses its signs', () {
      expect(read('# Title #\nOne **bold** and _slanted_ word\nsecond line\n\n---\n1. first\n2) second\n* third'), [
        ('Title', null),
        ('One bold and slanted word\nsecond line', null),
        ('first', '1.'),
        ('second', '2.'),
        ('third', '•'),
      ]);
      expect(blocksOf('# Title').single.isHeading, isTrue);
      expect(wordsOf('a **b** c').map((words) => words.isStrong), [false, true, false]);
    });

    test('keeps dial codes and names as they are', () {
      for (final text in ['Dial *#06# or *#*#4636#*#* now', 'snake_case_name and 2 * 3 * 4', 'Pay 5 < 6 > 4']) {
        expect(read(text), [(text, null)]);
      }
    });

    test('drops pages of HTML and tables', () {
      expect(read('<p>One<br>two</p><ul><li>three</li></ul>&amp; four'), [
        ('One\ntwo', null),
        ('three', '•'),
        ('& four', null),
      ]);
      expect(read('| Model | Time |\n|---|---|\n| S24 | 1 day |'), [('Model · Time', null), ('S24 · 1 day', null)]);
    });

    test('finds links, and shows only the name of a picture', () {
      expect(wordsOf('See [here](https://a.example/x "t") or https://b.example/y. ![chart](/c.png)'), [
        (text: 'See ', isStrong: false, address: null),
        (text: 'here', isStrong: false, address: 'https://a.example/x'),
        (text: ' or ', isStrong: false, address: null),
        (text: 'https://b.example/y', isStrong: false, address: 'https://b.example/y'),
        (text: '. ', isStrong: false, address: null),
        (text: 'chart', isStrong: false, address: null),
      ]);
    });
  });
}
