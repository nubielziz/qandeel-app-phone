import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/catalog/presentation/service_page.dart';
import 'package:imei_hub/features/catalog/presentation/service_text.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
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
  - from 2019 on
  - older ones after a question to help@shop.example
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
  await _restore(screen);
}

Future<void> _restore(LiveScreen screen) =>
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
      await _restore(screen);
    },
    page: () => ServicePage(slug: 'gsx-full', known: knownService()),
  );
  screenPictures(
    'service_unreadable',
    prepare: (screen) async {
      screen.api.problem('GET', serviceRoute, 400, 'BAD_REQUEST');
      await _customer(screen, sampleService());
    },
    page: () => ServicePage(slug: 'a-service-' * 11, known: knownService()),
  );
  screenPictures(
    'service_loading',
    prepare: (screen) async {
      screen.api.on('GET', '/store/v1/config', (_) => Completer<FakeReply>().future);
      await _restore(screen);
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

    testScreen('refuses no file service before it is known who is looking', (screen) async {
      answerService(screen, detail: sampleService({'type': 'file'}));
      // A merchant whose session is stored, but whose account cannot be read now.
      await screen.tester.runAsync(() => screen.app.storeSession(AccountFamily.client));
      screen.api.problem('GET', '/client/me', 500, 'INTERNAL_ERROR');
      await _restore(screen);
      expect(screen.container.read(sessionControllerProvider), isA<SessionUnreachable>());
      await screen.show(const ServicePage(slug: 'gsx-full'));
      expect(find.text('What you need'), findsOneWidget);
      expect(find.text('Order now'), findsOneWidget);
      expect(find.textContaining('File services are handled by our team.'), findsNothing);
    });

    testScreen('lets a merchant order a file service', (screen) async {
      await _merchant(screen, detail: sampleService({'type': 'file'}));
      await screen.show(const ServicePage(slug: 'gsx-full'));
      expect(find.text('Handled by our team'), findsOneWidget);
      await screen.tap(find.text('Order now'));
      expect(screen.routes.orders, hasLength(1));
    });

    testScreen('names the file a merchant has to send along', (screen) async {
      await _merchant(screen, detail: sampleService({'type': 'file'}));
      await screen.show(const ServicePage(slug: 'gsx-full'));
      expect(find.text('Input file'), findsOneWidget);
      expect(find.text('Up to 25 MB'), findsOneWidget);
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

  testScreen('leaves a long price and its name room in a large text', size: smallPhone, text: 2, (screen) async {
    await _merchant(screen, detail: _fullService()..['id'] = 40, prices: {40: '12345678.4700'});
    await screen.show(const ServicePage(slug: 'galaxy-unlock'));
    final price = screen.tester.getRect(find.text(r'$12,345,678.47'));
    final name = screen.tester.getRect(find.text('Your price per unit'));
    expect(price.right, lessThanOrEqualTo(smallPhone.width - 16));
    expect(name.right, lessThanOrEqualTo(price.left));
    expect(name.width, greaterThan(80));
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
    // The button is seen without scrolling.
    expect(find.text('Try again').hitTestable(), findsOneWidget);
    await screen.tap(find.text('Try again'));
    expect(find.text('You are offline'), findsNothing);
    expect(find.text('What you need'), findsOneWidget);
  });

  group('an address the API refuses for its length', () {
    final slug = 'a-service-' * 11;

    void refuse(LiveScreen screen) => screen.api.problem('GET', serviceRoute, 400, 'BAD_REQUEST');

    testScreen('leaves a customer the way to the team', (screen) async {
      refuse(screen);
      await _customer(screen, sampleService());
      await screen.show(ServicePage(slug: slug, known: knownService()));
      expect(find.textContaining('Apple All iPhone'), findsOneWidget);
      expect(find.text(r'$0.62'), findsOneWidget);
      expect(find.text('No description to show'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      expect(find.text('Order now'), findsNothing);
      await screen.tap(find.text('Contact support'));
      expect(screen.routes.visited, [const AppDestination.support()]);
    });

    testScreen('leaves a merchant the order form, which does without it', (screen) async {
      refuse(screen);
      await _merchant(screen);
      await screen.show(ServicePage(slug: slug, known: knownService()));
      expect(find.text('No description to show'), findsOneWidget);
      await screen.tap(find.text('Order now'));
      expect(screen.routes.orders, hasLength(1));
    });

    testScreen('says so where nothing is known of the service', (screen) async {
      refuse(screen);
      await _customer(screen, sampleService());
      await screen.show(ServicePage(slug: slug));
      expect(find.text('This service cannot be shown in the app yet'), findsOneWidget);
      await screen.tap(find.text('Contact support'));
      expect(screen.routes.visited, [const AppDestination.support()]);
    });
  });

  testScreen('turns the signs of the status bar with what is behind them', (screen) async {
    await _merchant(screen, detail: _fullService()..addAll({'type': 'rent', 'brand': ''}));
    await screen.show(const ServicePage(slug: 'galaxy-unlock'));
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.light);
    await screen.tester.drag(find.byType(Scrollable).first, const Offset(0, -240));
    await screen.pass();
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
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

  group('from a card', () {
    /// A tap on the card of [service] in a list, and the page it leads to a moment later, while the picture still flies.
    Future<void> openFromCard(LiveScreen screen, Service service) async {
      await screen.show(
        Scaffold(
          body: Center(
            child: SizedBox(width: 180, child: ServiceTile(service, place: 'list')),
          ),
        ),
      );
      await screen.tester.tap(find.byType(ServiceTile));
      final (:heroTag, imei: _, service: known) = screen.routes.services.single;
      unawaited(
        Navigator.push(
          screen.tester.element(find.byType(ServiceTile)),
          MaterialPageRoute<void>(
            builder: (_) => ServicePage(slug: known.slug, known: known, heroTag: heroTag),
          ),
        ),
      );
      await screen.tester.pump();
      await screen.tester.pump(const Duration(milliseconds: 100));
    }

    testScreen('stands there at once, and the rest follows', (screen) async {
      final answer = Completer<FakeReply>();
      screen.api.on('GET', serviceRoute, (_) => answer.future);
      await _merchant(screen);
      final service = knownService();
      await openFromCard(screen, service);
      final page = find.byType(ServicePage);
      expect(find.descendant(of: page, matching: find.text(service.title)), findsOneWidget);
      expect(find.descendant(of: page, matching: find.text(r'$0.47')), findsOneWidget);
      expect(find.text('Order now'), findsOneWidget);
      // The logo is on its way: its place on the page is still empty.
      expect(find.descendant(of: page, matching: find.byType(Plate)), findsNothing);
      answer.complete(FakeReply(200, sampleService()));
      await screen.settle();
      expect(find.descendant(of: page, matching: find.byType(Plate)), findsOneWidget);
      expect(find.text('What you need'), findsOneWidget);
      await screen.tap(find.bySemanticsLabel('Back'));
      await screen.pass(1000);
      expect(page, findsNothing);
    });

    testScreen('keeps the photo in its place while the one of the card joins it', (screen) async {
      const plain = {'brand': '', 'title': 'Check any phone'};
      await _merchant(screen, detail: sampleService(plain));
      await openFromCard(screen, knownService(plain));
      expect(find.descendant(of: find.byType(ServicePage), matching: find.byType(ApiPicture)), findsWidgets);
      await screen.settle();
      expect(find.text('What you need'), findsOneWidget);
    });
  });

  testScreen('writes to an address in the text of staff, and says when no app can', (screen) async {
    await _merchant(screen, detail: sampleService({'descriptionMd': 'Ask help@shop.example about it.'}));
    await screen.show(const ServicePage(slug: 'gsx-full'));
    final text = find.textContaining('help@shop.example', findRichText: true).first;
    await screen.tester.ensureVisible(text);
    await screen.tester.tapOnText(find.textRange.ofSubstring('help@shop.example'));
    await screen.pass();
    expect(screen.app.launcher.outside, [Uri.parse('mailto:help@shop.example')]);
    screen.app.launcher.succeeds = false;
    await screen.tester.tapOnText(find.textRange.ofSubstring('help@shop.example'));
    await screen.pass();
    expect(find.text('No app on this phone opens this.'), findsOneWidget);
  });

  group('the text of staff', () {
    StaffWords words(String text, {String? address, bool isStrong = false, bool isStruck = false}) =>
        (text: text, isStrong: isStrong, isStruck: isStruck, address: address);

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

    test('keeps the points of an inner list, and the lines of a point, where they belong', () {
      List<(String, String?, int)> blocks(String markdown) => [
        for (final block in blocksOf(markdown)) (block.text, block.mark, block.level),
      ];
      expect(blocks('1. first\n   - inner\n\t- tabbed\n2. second\n   goes on\n\n   more of it\n3. third\n\nafter'), [
        ('first', '1.', 0),
        ('inner', '•', 1),
        ('tabbed', '•', 1),
        ('second\ngoes on', '2.', 0),
        ('more of it', null, 1),
        ('third', '3.', 0),
        ('after', null, 0),
      ]);
      // A space more or less is no other list.
      expect(blocks('- one\n - two\n  \n- three'), [('one', '•', 0), ('two', '•', 0), ('three', '•', 0)]);
    });

    test('strikes out what staff struck out', () {
      expect(wordsOf('It takes ~~two~~ one day'), [
        words('It takes '),
        words('two', isStruck: true),
        words(' one day'),
      ]);
      expect(wordsOf('**~~old~~ new**'), [words('old', isStrong: true, isStruck: true), words(' new', isStrong: true)]);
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
        words('See '),
        words('here', address: 'https://a.example/x'),
        words(' or '),
        words('https://b.example/y', address: 'https://b.example/y'),
        words('. '),
        words('chart'),
      ]);
      expect(wordsOf('[**Download**](/x)'), [words('Download', address: '/x')]);
    });

    test('finds e-mail addresses', () {
      expect(wordsOf('Write to help@shop.example, or [us](mailto:team@shop.example).'), [
        words('Write to '),
        words('help@shop.example', address: 'mailto:help@shop.example'),
        words(', or '),
        words('us', address: 'mailto:team@shop.example'),
        words('.'),
      ]);
      expect(wordsOf('4 @ 5 and me@home'), [words('4 @ 5 and me@home')]);
    });
  });
}
