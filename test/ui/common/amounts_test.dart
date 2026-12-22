import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/motion/rolling_text.dart';
import 'package:imei_hub/app/ui/parts/cards.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/domain/delivery.dart';
import 'package:imei_hub/features/catalog/domain/own_price.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_label.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/contract.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'helpers.dart';

Money _usd(String amount) => Money.parse(amount, 'USD');

Service _service(int id, {String title = 'AT&T USA iPhone unlock', String brand = 'Apple', String note = ''}) =>
    Service(
      id: id,
      slug: 'service-$id',
      title: title,
      summary: '',
      brand: brand,
      network: '',
      country: '',
      isFeatured: false,
      type: ServiceType.imei,
      category: const ServiceCategory(id: 4, name: 'Carrier unlock'),
      availability: ServiceAvailability.onRequest,
      delivery: Delivery(minutes: 1440, note: note),
      listedAt: null,
      picturePath: null,
      price: ServicePrice(
        net: _usd('12.0000'),
        tax: _usd('2.4000'),
        gross: _usd('14.4000'),
        taxRate: DecimalValue.parse('20'),
      ),
    );

void main() {
  setUpAll(loadAppFont);

  group('an amount', () {
    Widget page(List<Money> amounts) => partsPage([
      Consumer(builder: (context, ref, _) => Column(children: [for (final it in amounts) Text(moneyText(ref, it))])),
    ]);
    List<String?> texts(LiveScreen screen) => [
      for (final text in screen.tester.widgetList<Text>(
        find.descendant(of: find.byType(Column).last, matching: find.byType(Text)),
      ))
        text.data,
    ];

    testScreen('has the decimals the shop gives its currency', (screen) async {
      screen.api.reply('GET', '/store/v1/config', {
        ...contractRoute('GET', '/store/v1/config').example! as Map<String, Object?>,
        'currencies': [
          {'code': 'USD', 'name': 'US dollar', 'decimals': 2, 'fxRate': '1.00000000'},
          {'code': 'JOD', 'name': 'Jordanian dinar', 'decimals': 3, 'fxRate': '0.70900000'},
          {'code': 'SYP', 'name': 'Syrian pound', 'decimals': 0, 'fxRate': '13000.00000000'},
        ],
      });
      await screen.show(
        page([_usd('1234.5000'), Money.parse('8.8640', 'JOD'), Money.parse('150000.0000', 'SYP'), _usd('-3.2000')]),
      );
      expect(texts(screen), [r'$1,234.50', 'JOD\u00A08.864', '£150,000', r'−$3.20']);
    });

    testScreen('says with a sign whether it came or went, where that is asked for', (screen) async {
      screen.api.example('GET', '/store/v1/config');
      await screen.show(
        partsPage([
          Consumer(
            builder: (context, ref, _) => Column(
              children: [
                for (final it in ['5.0000', '-5.0000', '0.0000']) Text(moneyText(ref, _usd(it), signed: true)),
              ],
            ),
          ),
        ]),
      );
      expect(texts(screen), [r'+$5.00', r'−$5.00', r'$0.00']);
    });

    testScreen('is there before the shop answered, and when it cannot be reached', (screen) async {
      screen.api.on('GET', '/store/v1/config', (_) => throw StateError('no answer'));
      await screen.show(page([_usd('5.0000')]));
      expect(texts(screen), [r'$5.00']);
    });
  });

  group('the balance', () {
    const hidden = '••••••';
    final balance = ValueNotifier(_usd('1204.5000'));
    Widget page() => partsPage([changing(balance, (amount) => BalanceText(amount, style: AppType.balance))]);
    void expectShown(LiveScreen screen, {required bool shown}) {
      expect(find.byType(RollingText), shown ? findsOneWidget : findsNothing);
      expect(find.text(hidden), shown ? findsNothing : findsOneWidget);
    }

    Future<void> prepare(LiveScreen screen, {bool hide = true}) async {
      balance.value = _usd('1204.5000');
      screen.api.example('GET', '/store/v1/config');
      await screen.app.jsonStore.write('phone_settings', {'hideBalance': hide});
    }

    testScreen('stands there without the setting, and nothing can be tapped', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      await prepare(screen, hide: false);
      await screen.show(page());
      expectShown(screen, shown: true);
      expect(spoken(screen.tester), [r'$1,204.50']);
      expect(find.semantics.byLabel(r'$1,204.50'), isSemantics(isButton: false, hasTapAction: false));
      semantics.dispose();
    });

    testScreen('is dots until the settings are read, and a tap shows nothing', (screen) async {
      await prepare(screen, hide: false);
      await screen.show(page());
      expectShown(screen, shown: false);
      await screen.tap(find.text(hidden));
      expectShown(screen, shown: false);
      expect(screen.container.read(balanceShownProvider), isFalse);
    }, overrides: [phoneSettingsProvider.overrideWithBuild((_, _) => null)]);

    testScreen('is shown by a tap, hidden by another one, and again when the app comes back', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      await prepare(screen);
      await screen.show(page());
      expectShown(screen, shown: false);
      expect(spoken(screen.tester), ['Balance hidden. Show it']);
      await screen.tap(find.text(hidden));
      expectShown(screen, shown: true);
      expect(spoken(screen.tester), [r'$1,204.50. Hide it']);
      balance.value = _usd('1200.0000');
      await screen.pass();
      expect(spoken(screen.tester), [r'$1,200.00. Hide it']);
      await screen.tap(find.byType(RollingText));
      expectShown(screen, shown: false);

      await screen.tap(find.text(hidden));
      screen.container.read(appActiveProvider.notifier).report(active: false);
      await screen.pass();
      expectShown(screen, shown: false);
      screen.container.read(appActiveProvider.notifier).report(active: true);
      await screen.pass();
      expectShown(screen, shown: false);
      semantics.dispose();
    });

    testScreen('of the next account is hidden again', (screen) async {
      await prepare(screen);
      await screen.signIn(AccountFamily.store);
      await screen.show(page());
      await screen.tap(find.text(hidden));
      expectShown(screen, shown: true);
      screen.api.reply('POST', '/client/auth/logout', null);
      await screen.tester.runAsync(() => screen.container.read(sessionControllerProvider.notifier).signOut());
      await screen.pass();
      expectShown(screen, shown: false);
    });
  });

  group('a service of a list', () {
    OwnPriceState price = const OwnPriceState.public();
    setUp(() => price = const OwnPriceState.public());
    final overrides = [ownPriceProvider.overrideWith((ref, id) => price)];

    Future<void> show(LiveScreen screen, OwnPriceState now, {String? imei}) async {
      price = now;
      screen.api.example('GET', '/store/v1/config');
      await screen.show(partsPage([ServiceTile(_service(7), place: 'new', imei: imei)]));
    }

    for (final (state, shown, said, available) in [
      (const OwnPriceState.public(), r'$14.40', r'$14.40', true),
      (OwnPriceState.own(Money.parse('9.1000', 'USD')), r'$9.10', r'$9.10', true),
      (const OwnPriceState.pending(), null, 'Loading your price', true),
      (const OwnPriceState.unavailable(), 'Not available', 'Not available', false),
      (const OwnPriceState.failed(), '—', 'Your price could not be loaded', true),
    ]) {
      testScreen('shows ${state.runtimeType} as ${shown ?? 'a grey shape'}', (screen) async {
        final semantics = screen.tester.ensureSemantics();
        await show(screen, state);
        final card = screen.tester.widget<ServiceCard>(find.byType(ServiceCard));
        expect((card.price, card.obstacle == null), (shown, available));
        expect(find.text(r'$14.40'), shown == r'$14.40' ? findsOneWidget : findsNothing);
        expect(spoken(screen.tester), ['AT&T USA iPhone unlock, 1 day, $said']);
        semantics.dispose();
      }, overrides: overrides);
    }

    testScreen('opens its page with the IMEI, and its picture flies from this list', (screen) async {
      await show(screen, const OwnPriceState.public(), imei: '356938035643809');
      await screen.tap(find.byType(ServiceTile));
      final (:service, :imei, :heroTag) = screen.routes.services.single;
      expect((service.id, imei), (7, '356938035643809'));
      expect(screen.tester.widget<Hero>(find.byType(Hero)).tag, heroTag);
    }, overrides: overrides);

    testScreen('can stand in two rows of one page', (screen) async {
      screen.api.example('GET', '/store/v1/config');
      await screen.show(
        partsPage([ServiceTile(_service(7), place: 'new'), ServiceTile(_service(7), place: 'popular')]),
      );
      final tags = [for (final hero in screen.tester.widgetList<Hero>(find.byType(Hero))) hero.tag];
      expect(tags.toSet(), hasLength(2));
      // Two with the same tag would fail here.
      Navigator.push(
        screen.tester.element(find.byType(ServiceTile).first),
        MaterialPageRoute<void>(
          builder: (_) => Hero(tag: tags.first, child: const SizedBox(height: 90)),
        ),
      ).ignore();
      await screen.pass();
      expect(screen.tester.takeException(), isNull);
    }, overrides: overrides);

    testScreen('says nothing of a time nobody knows', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      screen.api.example('GET', '/store/v1/config');
      final service = _service(7).copyWith(delivery: const Delivery(minutes: 0, note: ''));
      await screen.show(partsPage([ServiceTile(service, place: 'new')]));
      expect(spoken(screen.tester), ['AT&T USA iPhone unlock, \$14.40']);
      semantics.dispose();
    }, overrides: overrides);

    testScreen('reads the prices of a merchant account, and never shows the public one meanwhile', (screen) async {
      screen.api.example('GET', '/store/v1/config');
      screen.api.example('GET', '/client/services', total: 1);
      await screen.signIn(AccountFamily.client);
      await screen.tester.pumpWidget(const SizedBox());
      await screen.show(partsPage([ServiceTile(_service(5), place: 'new'), ServiceTile(_service(6), place: 'new')]));
      expect(find.text(r'$16.93'), findsOneWidget);
      expect(find.text('Not available'), findsOneWidget);
      expect(find.text(r'$14.40'), findsNothing);
      expect(screen.api.sent('GET', '/client/services').single.query['ids'], ['5,6']);
    });
  });

  testScreen('a word of the shop is black on a light colour and white on a dark one', (screen) async {
    await screen.show(
      partsPage([LabelMark(ShopLabel.of('NEW', '#ffe14d')!), LabelMark(ShopLabel.of('HOT', '#c0142b')!)]),
    );
    Color inkOf(String word) => screen.tester.widget<Text>(find.text(word)).style!.color!;
    expect(inkOf('NEW').computeLuminance(), lessThan(0.1));
    expect(inkOf('HOT').computeLuminance(), greaterThan(0.9));
  });

  screenPictures(
    'parts_services',
    prepare: (screen) async => screen.api.example('GET', '/store/v1/config'),
    page: () => partsPage([
      ServiceRow([
        ServiceTile(_service(1), place: 'a'),
        ServiceTile(
          _service(2, title: 'Samsung USA network unlock by code, all models', brand: 'Samsung'),
          place: 'a',
        ),
      ]),
      ServiceRow([
        ServiceTile(
          _service(3, title: 'Unlocktool rent 6 hours', brand: ''),
          place: 'a',
        ),
        ServiceTile(_service(4, note: '1-3 working days, sometimes longer'), place: 'a'),
      ]),
      ServiceRow([
        ServiceTile(
          _service(5, title: 'Xiaomi account removal', brand: 'Xiaomi'),
          place: 'a',
        ),
      ]),
    ]),
    overrides: [
      ownPriceProvider.overrideWith(
        (ref, id) => switch (id) {
          1 => const OwnPriceState.public(),
          2 => OwnPriceState.own(Money.parse('1234.5600', 'USD')),
          3 => const OwnPriceState.unavailable(),
          4 => const OwnPriceState.failed(),
          _ => const OwnPriceState.pending(),
        },
      ),
    ],
  );

  screenPictures(
    'parts_balance',
    prepare: (screen) async {
      screen.api.example('GET', '/store/v1/config');
      await screen.app.jsonStore.write('phone_settings', {'hideBalance': true});
    },
    page: () => partsPage([BalanceText(_usd('1204.5000'), style: AppType.balance)]),
    height: 240,
  );
}
