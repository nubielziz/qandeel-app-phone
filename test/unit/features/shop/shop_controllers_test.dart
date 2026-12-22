import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/shop_menu.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

void main() {
  late TestApp app;
  setUp(() {
    app = TestApp();
    app.api.example('GET', '/store/v1/config');
  });

  test('starts in the base currency and keeps a choice for the next start', () async {
    expect((await app.container.read(currencyProvider.future)).code, 'USD');
    await app.container.read(currencyProvider.notifier).choose('gbp');
    expect(app.container.read(currencyProvider).value?.code, 'GBP');
    expect(app.jsonStore.values['preference.currency'], '"GBP"');
    app.container.invalidate(currencyProvider);
    expect((await app.container.read(currencyProvider.future)).code, 'GBP');
  });

  test('a currency the shop no longer offers falls back to the base currency', () async {
    await app.jsonStore.write('preference.currency', 'JPY');
    expect((await app.container.read(currencyProvider.future)).code, 'USD');
  });

  test('saves the choice in a retail profile only, and a failure there changes nothing', () async {
    await app.signIn(AccountFamily.store);
    app.api.problem('PATCH', '/store/v1/me', 500, 'INTERNAL_ERROR');
    await app.container.read(currencyProvider.notifier).choose('GBP');
    expect(app.api.sent('PATCH', '/store/v1/me').single.body, {'currency': 'GBP'});
    expect(app.container.read(currencyProvider).value?.code, 'GBP');

    app = TestApp();
    app.api.example('GET', '/store/v1/config');
    await app.signIn(AccountFamily.client);
    await app.container.read(currencyProvider.notifier).choose('GBP');
    expect(app.api.sent('PATCH', '/store/v1/me'), isEmpty);
  });

  test('the profile of a retail account shows the chosen currency too', () async {
    await app.signIn(AccountFamily.store);
    final me = contractRoute('GET', '/store/v1/me').example! as Map<String, dynamic>;
    app.api.reply('PATCH', '/store/v1/me', {...me, 'currency': 'GBP'});
    await app.container.read(currencyProvider.notifier).choose('GBP');
    expect(app.container.read(accountProvider)?.currency, 'GBP');
  });

  test('a customer sees prices in the currency of the account, whatever this phone showed before', () async {
    await app.container.read(currencyProvider.notifier).choose('USD');
    app.watch(currencyProvider);
    await app.signIn(AccountFamily.store, account: {'currency': 'GBP'});
    await pumpEventQueue();
    expect(app.container.read(currencyProvider).value?.code, 'GBP');
    expect(app.jsonStore.values['preference.currency'], '"GBP"');
    expect(app.api.sent('PATCH', '/store/v1/me'), isEmpty);
  });

  test('the currency of the account shows also where the prices are read after the sign-in', () async {
    await app.jsonStore.write('preference.currency', 'USD');
    await app.signIn(AccountFamily.store, account: {'currency': 'GBP'});
    expect((await app.container.read(currencyProvider.future)).code, 'GBP');
    expect(app.jsonStore.values['preference.currency'], '"GBP"');
  });

  test('a currency the shop does not offer, and the account of a merchant, change no prices', () async {
    await app.signIn(AccountFamily.store, account: {'currency': 'JPY'});
    app.watch(currencyProvider);
    expect((await app.container.read(currencyProvider.future)).code, 'USD');
    await app.signIn(AccountFamily.client);
    await pumpEventQueue();
    expect(app.container.read(currencyProvider).value?.code, 'USD');
    expect(app.jsonStore.values['preference.currency'], isNull);
  });

  test('takes over the currency the API gave the account, without sending it', () async {
    final currency = app.container.read(currencyProvider.notifier);
    expect((await currency.follow('GBP')).code, 'GBP');
    expect(app.jsonStore.values['preference.currency'], '"GBP"');
    expect((await currency.follow(null)).code, 'USD');
    expect(app.container.read(currencyProvider).value?.code, 'USD');
    expect(app.jsonStore.values, isNot(contains('preference.currency')));
    expect(app.api.requests.where((request) => request.method != 'GET'), isEmpty);
  });

  test('offers the countries the shop sells to, and every country while its settings cannot be read', () async {
    final config = contractRoute('GET', '/store/v1/config').example! as Map<String, dynamic>;
    final rate = (config['taxRates'] as List).cast<Map<String, dynamic>>().first;
    app = TestApp();
    app.api
      ..problem('GET', '/store/v1/config', 500, 'INTERNAL_ERROR')
      ..reply('GET', '/store/v1/config', {
        ...config,
        'taxRates': [
          {...rate, 'country': 'JO'},
          {...rate, 'country': 'EG'},
          {...rate, 'country': 'EG', 'region': 'Cairo'},
        ],
      });
    expect(await app.container.read(offeredCountriesProvider.future), countries);
    await app.container.read(shopConfigProvider.notifier).refresh();
    final offered = await app.container.read(offeredCountriesProvider.future);
    expect(offered.map((country) => country.code), ['EG', 'JO']);
  });

  test('the menu is staff\'s, and the shop\'s own row while the settings cannot be read', () async {
    final menu = await app.container.read(shopMenuProvider.future);
    expect(menu.map((item) => item.kind), [ShopMenuKind.serviceType, ShopMenuKind.link, ShopMenuKind.support]);

    app = TestApp()..api.problem('GET', '/store/v1/config', 500, 'INTERNAL_ERROR');
    final own = await app.container.read(shopMenuProvider.future);
    expect(own.map((item) => item.serviceType).nonNulls, defaultServiceTypes);
    expect(own.map((item) => item.kind).skip(4), [ShopMenuKind.orders, ShopMenuKind.help, ShopMenuKind.support]);
  });

  test('shows the stored settings without a network and refreshes them later', () async {
    await app.container.read(shopConfigProvider.future);
    final stored = Map.of(app.jsonStore.values);
    app = TestApp(clock: () => DateTime.now().add(const Duration(hours: 1)));
    app.jsonStore.values.addAll(stored);
    app.api.on('GET', '/store/v1/config', (_) => FakeReply.unreachable());
    expect((await app.container.read(shopConfigProvider.future)).baseCurrency, 'USD');
    await pumpEventQueue();
    expect(app.api.sent('GET', '/store/v1/config'), isNotEmpty);
    expect(app.container.read(shopConfigProvider).error, isNull);
  });
}
