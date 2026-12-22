import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/api_keys_controller.dart';
import 'package:imei_hub/features/account/application/data_request_controller.dart';
import 'package:imei_hub/features/account/application/profile_controllers.dart';
import 'package:imei_hub/features/account/application/security_controllers.dart';
import 'package:imei_hub/features/account/application/telegram_controllers.dart';
import 'package:imei_hub/features/account/domain/api_key.dart';
import 'package:imei_hub/features/account/domain/data_request.dart';
import 'package:imei_hub/features/account/domain/profile_form.dart';
import 'package:imei_hub/features/account/domain/telegram.dart';
import 'package:imei_hub/features/notifications/application/account_stream.dart';
import 'package:imei_hub/features/notifications/application/notification_controllers.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/notifications/application/preferences_controllers.dart';
import 'package:imei_hub/features/notifications/application/toast_controller.dart';
import 'package:imei_hub/features/notifications/application/unread_count_controller.dart';
import 'package:imei_hub/features/notifications/domain/notification_list.dart';
import 'package:imei_hub/features/notifications/domain/notification_toast.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

import 'support/local_backend.dart';
import 'support/real_app.dart';

void main() {
  late final backend = LocalBackend.instance;

  group('against the local backend', skip: LocalBackend.skip, () {
    test('a customer edits the account', () async {
      final account = await backend.newAccount();
      final app = RealApp();
      await app.signIn(account);

      final countries = await app.loaded(profileCountriesProvider);
      final country = countries.firstWhere((country) => country.code != app.container.read(accountProvider)!.country);
      final started = ProfileForm.of(app.container.read(accountProvider)!) as RetailProfileForm;
      app.watch(profileSaveProvider);
      await app.container
          .read(profileSaveProvider.notifier)
          .save(
            started.copyWith(name: 'Other Name', phone: '+4915198765432', country: country.code),
            from: started,
          );
      expect(app.container.read(profileSaveProvider).failure, isNull);
      final saved = app.container.read(accountProvider)!;
      expect((saved.name, saved.phone, saved.country), ('Other Name', '+4915198765432', country.code));

      final config = await app.loaded(shopConfigProvider);
      final currency = config.currencies.map((currency) => currency.code).lastWhere((code) => code != saved.currency);
      final form = (await app.loaded(preferencesFormProvider))!;
      app.watch(preferencesSaveProvider);
      await app.container
          .read(preferencesSaveProvider.notifier)
          .save(
            form.copyWith(currency: currency, marketingOptIn: !form.marketingOptIn),
            from: form,
          );
      expect(app.container.read(preferencesSaveProvider).failure, isNull);
      expect(app.container.read(accountProvider)!.marketingOptIn, !form.marketingOptIn);
      expect((await app.loaded(currencyProvider)).code, currency);

      app.watch(dataRequestProvider);
      final requests = app.container.read(dataRequestProvider.notifier);
      DataRequest sent() => (app.container.read(dataRequestProvider) as ActionDone<DataRequest>).value;
      await requests.requestExport();
      expect((sent().kind, sent().status), (DataRequestKind.export, DataRequestStatus.open));
      await requests.requestErasure();
      expect((sent().kind, sent().status), (DataRequestKind.erasure, DataRequestStatus.open));
      expect(app.session, isA<SignedIn>());
    });

    for (final isMerchant in [false, true]) {
      test('${isMerchant ? 'a merchant' : 'a customer'} gets a link to the Telegram bot and takes it back', () async {
        final app = RealApp();
        await app.signIn(await backend.newAccount(isMerchant: isMerchant));
        expect(await app.loaded(telegramProvider), const TelegramState.start());
        final action = app.hold(telegramActionProvider, telegramActionProvider.notifier);
        await action.connect();
        expect(app.container.read(telegramActionProvider).failure, isNull);
        final waiting = app.container.read(telegramProvider).requireValue as TelegramWaiting;
        expect(waiting.link.url.host, 't.me');
        await app.container.read(telegramProvider.notifier).refresh();
        expect(app.container.read(telegramProvider).requireValue, waiting);
        await action.disconnect();
        expect(app.container.read(telegramActionProvider).failure, isNull);
        expect(app.container.read(telegramProvider).requireValue, const TelegramState.start());
      });
    }

    test('a merchant changes the password and sees the API keys', () async {
      final account = await backend.newAccount(isMerchant: true);
      await backend.staff('staffApiKeyFor', [account.id, 'My tool']);
      final app = RealApp();
      await app.signIn(account);
      final keys = await app.loaded(apiKeysProvider);
      expect(keys.items.single.name, 'My tool');
      expect(keys.items.single.stateAt(DateTime.now()), ApiKeyState.active);

      const next = 'Another-Passphrase-31';
      app.watch(passwordChangeProvider);
      final change = app.container.read(passwordChangeProvider.notifier);
      await change.change(current: 'not the password', next: next, confirmation: next);
      expect(app.container.read(passwordChangeProvider).failure, isNotNull);
      expect(app.session, isA<SignedIn>());
      await change.change(current: account.password, next: next, confirmation: next);
      expect(app.container.read(passwordChangeProvider).failure, isNull);
      expect(app.session, isA<SignedIn>());
      await app.container.read(sessionControllerProvider.notifier).signOut();
      await app.submitPassword(account.email, next);
      expect(app.session, isA<SignedIn>());

      final preferences = await app.loaded(notificationPreferencesProvider);
      expect(preferences.emailAddress, account.email);
      final event = preferences.events.first;
      app.watch(saveNotificationPreferencesProvider);
      await app.container
          .read(saveNotificationPreferencesProvider.notifier)
          .save(threshold: '12.50', email: {event.event: !event.email});
      final saved = app.container.read(notificationPreferencesProvider).requireValue;
      expect(saved.lowBalanceThreshold, Money.parse('12.5', accountCurrency));
      expect(saved.events.first.email, !event.email);
    });

    for (final isMerchant in [false, true]) {
      test('${isMerchant ? 'a merchant' : 'a customer'} gets a notification live, on two devices', () async {
        final account = await backend.newAccount(isMerchant: isMerchant);
        final phone = RealApp();
        final tablet = RealApp();
        for (final app in [phone, tablet]) {
          await app.signIn(account);
          app
            ..watch(notificationFeedProvider)
            ..watch(notificationToastProvider)
            ..watch(unreadCountProvider);
          await app.loaded(notificationListProvider(NotificationView.all));
          await app.loaded(notificationListProvider(NotificationView.unread));
          final connection = app.container.read(accountStreamProvider)!;
          if (connection.status != LiveStatus.open) {
            await connection.statusChanges.firstWhere((status) => status == LiveStatus.open);
          }
        }
        final toast = phone.waitFor(notificationToastProvider, (toast) => toast != null);
        await backend.staff('sendCampaign', [
          {
            'to': {'type': 'account', 'id': account.id},
            'title': 'Planned work',
            'body': 'The shop is closed\ntonight.',
            'link': '/account/orders',
          },
        ]);
        expect(await toast, isA<ItemToast>().having((toast) => toast.text, 'text', 'The shop is closed tonight.'));
        for (final app in [phone, tablet]) {
          await app.waitFor(unreadCountProvider, (count) => count != null && count > 0);
        }
        final unread = notificationListProvider(NotificationView.unread);
        final item = phone.container.read(unread).requireValue.items.firstWhere((item) => item.title == 'Planned work');
        expect(item.link, '/account/orders');

        // The read on the phone reaches the tablet through its own stream.
        expect(await phone.container.read(notificationReaderProvider).markRead(item), isNull);
        await tablet.waitFor(unread, (list) => !(list.value?.items.any((shown) => shown.id == item.id) ?? true));
        final all = notificationListProvider(NotificationView.all);
        expect(
          tablet.container.read(all).requireValue.items.firstWhere((shown) => shown.id == item.id).isUnread,
          isFalse,
        );

        phone.watch(markAllReadProvider);
        await phone.container.read(markAllReadProvider.notifier).markAll(phone.container.read(all).requireValue.items);
        await tablet.waitFor(unreadCountProvider, (count) => count == 0);
      });
    }
  });
}
