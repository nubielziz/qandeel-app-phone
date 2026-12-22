import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/profile_controllers.dart';
import 'package:imei_hub/features/account/domain/preferences_form.dart';
import 'package:imei_hub/features/account/domain/profile_form.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'account_samples.dart';

const _store = '/store/v1/me';
const _client = '/client/profile';
const _config = '/store/v1/config';
const _currencyKey = 'preference.currency';

void main() {
  late TestApp app;
  setUp(() {
    app = TestApp();
    app.api.example('GET', _config);
  });

  Future<void> signIn(AccountFamily family, [Map<String, Object?> account = const {}]) =>
      app.signIn(family, account: account);

  /// The boxes as a screen would fill them now.
  ProfileForm boxes() => ProfileForm.of(app.container.read(accountProvider)!);

  Future<ActionState<SaveResult>> save(ProfileForm form, {ProfileForm? from}) async {
    app.watch(profileSaveProvider);
    await app.container.read(profileSaveProvider.notifier).save(form, from: from ?? boxes());
    return app.container.read(profileSaveProvider);
  }

  SaveResult? result(ActionState<SaveResult> state) => state is ActionDone<SaveResult> ? state.value : null;

  group('a retail profile', () {
    const unchanged = ProfileForm.retail(name: 'Daniel Whitmore', phone: '', country: 'GB');

    test('sends nothing when nothing changed, and says so', () async {
      await signIn(AccountFamily.store);
      expect(result(await save(unchanged)), const SaveResult.unchanged());
      expect(app.api.sent('PATCH', _store), isEmpty);
    });

    test('sends only the changed keys and takes the answer over', () async {
      await signIn(AccountFamily.store);
      app.api.reply('PATCH', _store, me(AccountFamily.store, {'name': 'Dan'}));
      final state = await save(const ProfileForm.retail(name: ' Dan ', phone: '+44 ', country: 'GB'));
      expect(result(state), const SaveResult.saved());
      expect(app.api.sent('PATCH', _store).single.body, {'name': 'Dan'});
      expect(app.container.read(accountProvider)?.name, 'Dan');
      expect(app.jsonStore.values, isNot(contains(_currencyKey)));
    });

    test('refuses a name outside its length without a request', () async {
      await signIn(AccountFamily.store);
      final state = await save(const ProfileForm.retail(name: 'D', phone: '', country: 'GB'));
      expect((state.failure! as ValidationFailure).fields, [
        const FieldFailure(field: 'name', code: 'full_name_length'),
      ]);
      expect(app.api.sent('PATCH', _store), isEmpty);
    });

    test('a new country takes over the currency the API chose, without a second request', () async {
      await signIn(AccountFamily.store, {'currency': 'GBP'});
      await app.jsonStore.write(_currencyKey, 'GBP');
      app.api.reply('PATCH', _store, me(AccountFamily.store, {'country': 'US', 'currency': 'USD'}));
      final state = await save(unchanged.copyWith(country: 'US'));
      expect(result(state), const SaveResult.saved(pricesNowIn: 'USD'));
      expect(app.container.read(currencyProvider).value?.code, 'USD');
      expect(app.api.sent('PATCH', _store).single.body, {'country': 'US'});
    });

    test('a new country without a currency forgets the choice of the device, and announces none', () async {
      await signIn(AccountFamily.store);
      await app.jsonStore.write(_currencyKey, 'GBP');
      app.api.reply('PATCH', _store, me(AccountFamily.store, {'country': 'US', 'currency': null}));
      expect(result(await save(unchanged.copyWith(country: 'US'))), const SaveResult.saved());
      expect(app.jsonStore.values, isNot(contains(_currencyKey)));
    });

    test('a new country with the same currency announces nothing', () async {
      await signIn(AccountFamily.store, {'currency': 'GBP'});
      app.api.reply('PATCH', _store, me(AccountFamily.store, {'country': 'US', 'currency': 'GBP'}));
      expect(result(await save(unchanged.copyWith(country: 'US'))), const SaveResult.saved());
    });

    test('a save stands when the shop settings cannot be read to show the new currency', () async {
      app = TestApp();
      app.api.problem('GET', _config, 500, 'INTERNAL_ERROR');
      await signIn(AccountFamily.store, {'currency': 'GBP'});
      app.api.reply('PATCH', _store, me(AccountFamily.store, {'country': 'US', 'currency': 'USD'}));
      expect(result(await save(unchanged.copyWith(country: 'US'))), const SaveResult.saved(pricesNowIn: 'USD'));
    });

    test('words the refusals of the API with its own codes', () async {
      await signIn(AccountFamily.store);
      app.api.problem(
        'PATCH',
        _store,
        422,
        'VALIDATION_FAILED',
        errors: [(field: 'country', code: 'unsupported'), (field: 'name', code: 'too_small')],
      );
      final state = await save(unchanged.copyWith(country: 'US'));
      final failure = state.failure! as ApiFailure;
      expect(failure.field('country')?.code, 'country_unsupported');
      expect(failure.field('name')?.code, 'full_name_length');
      expect(failure.requestId, 'req-1');
    });

    test(
      'a new country still changes the currency of the device when the screen is closed before the answer',
      () async {
        await signIn(AccountFamily.store);
        final slow = Completer<FakeReply>();
        app.api.on('PATCH', _store, (_) => slow.future);
        final screen = app.container.listen(profileSaveProvider, (_, _) {});
        final saving = app.container
            .read(profileSaveProvider.notifier)
            .save(unchanged.copyWith(country: 'US'), from: boxes());
        screen.close();
        await pumpEventQueue();
        slow.complete(FakeReply(200, me(AccountFamily.store, {'country': 'US', 'currency': 'USD'})));
        await saving;
        await pumpEventQueue();
        expect(app.jsonStore.values[_currencyKey], '"USD"');
        // Opened again, the screen does not show the old result.
        expect(app.container.read(profileSaveProvider), isA<ActionIdle<SaveResult>>());
      },
    );

    test('an answer that comes after a sign-out changes nothing on the device', () async {
      await signIn(AccountFamily.store);
      await app.jsonStore.write(_currencyKey, 'GBP');
      final slow = Completer<FakeReply>();
      app.api
        ..on('PATCH', _store, (_) => slow.future)
        ..reply('POST', '/client/auth/logout', null);
      app.watch(profileSaveProvider);
      final saving = app.container
          .read(profileSaveProvider.notifier)
          .save(unchanged.copyWith(country: 'US'), from: boxes());
      await pumpEventQueue();
      await app.container.read(sessionControllerProvider.notifier).signOut();
      await pumpEventQueue();
      slow.complete(FakeReply(200, me(AccountFamily.store, {'country': 'US', 'currency': 'USD'})));
      await saving;
      expect(app.jsonStore.values[_currencyKey], '"GBP"');
      expect(app.container.read(profileSaveProvider), isA<ActionIdle<SaveResult>>());
      expect(app.container.read(accountProvider), isNull);
    });
  });

  test('a box nobody touched does not overwrite what changed while the form was open', () async {
    await signIn(AccountFamily.store);
    final started = boxes() as RetailProfileForm;
    app.api.reply('GET', _store, me(AccountFamily.store, {'phone': '+962 79 111 2222'}));
    await app.container.read(sessionControllerProvider.notifier).reloadAccount();
    app.api.reply('PATCH', _store, me(AccountFamily.store, {'name': 'Dan', 'phone': '+962 79 111 2222'}));
    expect(result(await save(started.copyWith(name: 'Dan'), from: started)), const SaveResult.saved());
    expect(app.api.sent('PATCH', _store).single.body, {'name': 'Dan'});
  });

  test('a merchant saves to its own route and keeps the currency of the device', () async {
    await signIn(AccountFamily.client);
    await app.jsonStore.write(_currencyKey, 'GBP');
    app.api.reply('PATCH', _client, me(AccountFamily.client, {'country': 'AE', 'company': ''}));
    final form = boxes() as MerchantProfileForm;
    expect(result(await save(form.copyWith(country: 'AE', company: ''))), const SaveResult.saved());
    expect(app.api.sent('PATCH', _client).single.body, {'country': 'AE', 'company': ''});
    expect(app.jsonStore.values[_currencyKey], '"GBP"');
  });

  test('offers a retail account the countries the shop sells to and the one it has', () async {
    await signIn(AccountFamily.store, {'country': 'JO'});
    app.watch(profileCountriesProvider);
    await app.container.read(offeredCountriesProvider.future);
    final offered = app.container.read(profileCountriesProvider).requireValue;
    expect(offered.map((country) => country.code), ['JO', 'GB']);
  });

  test('offers a merchant every country, whatever the shop sells to', () async {
    await signIn(AccountFamily.client, {'country': 'JO'});
    app.watch(profileCountriesProvider);
    await app.container.read(offeredCountriesProvider.future);
    expect(app.container.read(profileCountriesProvider).requireValue, countries);
  });

  group('preferences', () {
    Future<PreferencesForm> open() async {
      app.watch(preferencesFormProvider);
      app.watch(preferencesSaveProvider);
      await app.container.read(currencyProvider.future);
      return app.container.read(preferencesFormProvider).requireValue!;
    }

    Future<SaveResult?> submit(PreferencesForm form, {PreferencesForm? from}) async {
      final started = from ?? app.container.read(preferencesFormProvider).requireValue!;
      await app.container.read(preferencesSaveProvider.notifier).save(form, from: started);
      return result(app.container.read(preferencesSaveProvider));
    }

    test('start with the currency of the account, else the choice of the device', () async {
      await app.jsonStore.write(_currencyKey, 'GBP');
      await signIn(AccountFamily.store, {'currency': 'USD'});
      expect((await open()).currency, 'USD');

      app = TestApp();
      app.api.example('GET', _config);
      await app.jsonStore.write(_currencyKey, 'GBP');
      await signIn(AccountFamily.store, {'currency': null});
      expect((await open()).currency, 'GBP');
    });

    test('are not offered to a merchant', () async {
      await signIn(AccountFamily.client);
      app.watch(preferencesFormProvider);
      await app.container.read(currencyProvider.future);
      expect(app.container.read(preferencesFormProvider).requireValue, isNull);
    });

    test('send only what changed, and nothing when nothing did', () async {
      await signIn(AccountFamily.store, {'currency': 'USD', 'marketingOptIn': false});
      final form = await open();
      expect(await submit(form), const SaveResult.unchanged());
      expect(app.api.sent('PATCH', _store), isEmpty);

      app.api.reply('PATCH', _store, me(AccountFamily.store, {'currency': 'GBP', 'marketingOptIn': false}));
      expect(await submit(form.copyWith(currency: 'GBP')), const SaveResult.saved());
      expect(app.api.sent('PATCH', _store).single.body, {'currency': 'GBP'});
      expect(app.container.read(currencyProvider).value?.code, 'GBP');
      expect(app.container.read(preferencesFormProvider).requireValue?.currency, 'GBP');
    });

    test('boxes filled before a new country do not bring the old currency back', () async {
      await signIn(AccountFamily.store, {'currency': 'GBP', 'marketingOptIn': false});
      final started = await open();
      app.api.reply('PATCH', _store, me(AccountFamily.store, {'country': 'US', 'currency': 'USD'}));
      final profile = boxes() as RetailProfileForm;
      await save(profile.copyWith(country: 'US'), from: profile);
      expect(app.container.read(preferencesFormProvider).requireValue?.currency, 'USD');

      app.api.reply('PATCH', _store, me(AccountFamily.store, {'country': 'US', 'currency': 'USD'}));
      await submit(started.copyWith(marketingOptIn: true), from: started);
      expect(app.api.sent('PATCH', _store).last.body, {'marketingOptIn': true});
      expect(app.container.read(currencyProvider).value?.code, 'USD');
    });

    test('a change of the marketing choice alone leaves the currency of the device', () async {
      await app.jsonStore.write(_currencyKey, 'GBP');
      await signIn(AccountFamily.store, {'currency': null, 'marketingOptIn': false});
      final form = await open();
      app.api.reply('PATCH', _store, me(AccountFamily.store, {'currency': null, 'marketingOptIn': true}));
      expect(await submit(form.copyWith(marketingOptIn: true)), const SaveResult.saved());
      expect(app.api.sent('PATCH', _store).single.body, {'marketingOptIn': true});
      expect(app.jsonStore.values[_currencyKey], '"GBP"');
    });

    test('a refusal is shown and the device keeps its currency', () async {
      await signIn(AccountFamily.store, {'currency': 'USD'});
      final form = await open();
      app.api.problem('PATCH', _store, 422, 'VALIDATION_FAILED', errors: [(field: 'currency', code: 'unsupported')]);
      expect(await submit(form.copyWith(currency: 'GBP')), isNull);
      expect(app.container.read(preferencesSaveProvider).failure, isA<ApiFailure>());
      expect(app.jsonStore.values, isNot(contains(_currencyKey)));
    });
  });
}
