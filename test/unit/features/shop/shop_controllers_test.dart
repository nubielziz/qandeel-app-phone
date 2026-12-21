import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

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
