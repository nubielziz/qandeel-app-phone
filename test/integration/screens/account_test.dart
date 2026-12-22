import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/notifications/application/notification_controllers.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/notifications/application/unread_count_controller.dart';
import 'package:imei_hub/features/notifications/domain/notification_list.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';

import '../support/local_backend.dart';
import '../support/real_app.dart';
import '../support/real_phone.dart';

const _newPassword = 'Another-Pass-7319';

final LocalBackend _shop = LocalBackend.instance;

/// What the app says when nothing reached the shop. After a lost answer it would send the person into doing the same again.
final String _tryAgain = failureText(const NetworkFailure());

Finder _field(String label) => find.descendant(
  of: find.byWidgetPredicate((widget) => widget is AppField && widget.label == label),
  matching: find.byType(EditableText),
);

Finder _switch(String title, {required bool on}) =>
    find.byWidgetPredicate((widget) => widget is SwitchRow && widget.title == title && widget.on == on);

String _nameOf(ShopCurrency currency) => '${currency.code}, ${currency.name}';

Finder _button(String label) => find.widgetWithText(AppButton, label).hitTestable();

Future<void> _tapIcon(RealPhone phone, String label) =>
    phone.tap(find.byWidgetPredicate((widget) => widget is AppIconButton && widget.label == label));

Future<void> _typePasswords(RealPhone phone, {required String current}) async {
  await phone.type(_field('Current password'), current);
  await phone.type(_field('New password'), _newPassword);
  await phone.type(_field('Confirm new password'), _newPassword);
}

/// The shop does what [act] asks for, and the app never hears of it. Then the app has a moment to find out by itself.
Future<void> _withoutAnswer(RealPhone phone, String method, String path, Future<void> Function() act) async {
  final answered = Completer<void>();
  phone.app.network
    ..beforeNextAnswer(path, () async => answered.complete())
    ..loseNextAnswer(method, path);
  await act();
  await answered.future;
  await phone.look(1500);
}

/// The team writes to the person at [phone], once the app hears of news at once: what came before is only counted.
Future<void> _write(RealPhone phone, TestAccount to, String title) async {
  final feed = phone.container.read(notificationFeedProvider);
  if (!feed.isLive) await feed.liveChanges.firstWhere((isLive) => isLive).timeout(const Duration(seconds: 20));
  await _shop.staff('sendCampaign', [
    {
      'to': {'type': 'account', 'id': to.id},
      'title': title,
      'body': 'Written by a test.',
      'link': '/account/wallet',
    },
  ]);
}

void main() {
  usePhones();

  phoneTest('a new password keeps this phone signed in and signs the other one out', (phone) async {
    final account = await _shop.newAccount();
    final other = RealApp();
    await other.signIn(account);
    await phone.signIn(account);
    await phone.sees('Home');
    await phone.follow(const AppDestination.security());
    await phone.tap('Password');
    await _typePasswords(phone, current: 'Not-The-Password-1');
    await phone.tap(_button('Change password'));
    await phone.sees('The current password is not correct.');

    await _typePasswords(phone, current: account.password);
    phone.app.network
      ..delay = const Duration(milliseconds: 600)
      ..paths.clear();
    await phone.tapTwice(_button('Change password'));
    await phone.sees('Password changed. You were signed out on your other devices.');
    expect(phone.app.network.paths.where((path) => path.endsWith('/password')), hasLength(1));
    await other.container.read(sessionControllerProvider.notifier).reloadAccount();
    expect(other.session, isA<SignedOut>());

    await phone.open();
    await phone.sees('Home');
    await other.submitPassword(account.email, account.password);
    expect(other.session, isA<SignedOut>());
    await other.submitPassword(account.email, _newPassword);
    expect(other.session, isA<SignedIn>());
  });

  phoneTest('a notification arrives on two phones, leads to its page and is read on both', (phone) async {
    final account = await _shop.newAccount(isMerchant: true);
    final other = RealApp();
    await other.signIn(account);
    await phone.signIn(account);
    await phone.sees('Home');
    await _write(phone, account, 'Your invoice is ready');
    await phone.sees(RegExp('Your invoice is ready'));
    await phone.tap('View');
    await phone.sees('Account statement');
    await other.waitFor(unreadCountProvider, (count) => count == 1);

    await phone.follow(const AppDestination.notifications());
    await phone.sees('Your invoice is ready');
    await _write(phone, account, 'Your prices changed');
    await phone.sees('Your prices changed');
    await _tapIcon(phone, 'Mark all as read');
    await phone.sees('2 marked as read');
    await other.waitFor(unreadCountProvider, (count) => count == 0);

    // Now the other phone is the faster one.
    await _write(phone, account, 'Your order is ready');
    await phone.sees('Your order is ready');
    await phone.tap('Unread');
    await phone.sees('Your order is ready');
    final inbox = notificationListProvider(NotificationView.all);
    final list = await other.waitFor(inbox, (list) => list.value?.items.length == 3);
    await other.hold(markAllReadProvider, markAllReadProvider.notifier).markAll(list.requireValue.items);
    await phone.sees('You are all caught up');
  });

  phoneTest('the settings of this phone are there again at its next start', (phone) async {
    final account = await _shop.newAccount(isMerchant: true);
    await _shop.credit(account, '50');
    await phone.signIn(account);
    await phone.sees(r'$50.00');
    await phone.follow(const AppDestination.security());
    const settings = ['Unlock with fingerprint', 'Confirm every payment', 'Hide my balance'];
    for (final setting in settings) {
      await phone.tap(setting);
      await phone.sees(_switch(setting, on: true));
    }

    phone.owner.answer = OwnerAnswer.dismissed;
    await phone.open();
    await phone.sees('Unlock');
    expect(phone.words, isNot(contains('Home')));
    phone.owner.answer = OwnerAnswer.confirmed;
    await phone.tap('Unlock');
    await phone.sees('Home');
    await phone.sees('Available balance');
    expect(phone.words, isNot(contains(r'$50.00')));
    await phone.follow(const AppDestination.security());
    for (final setting in settings) {
      await phone.sees(_switch(setting, on: true));
    }
  });

  phoneTest('the account page names the currency of the prices, also one chosen on another phone', (phone) async {
    final account = await _shop.newAccount();
    final other = RealApp();
    await other.signIn(account);
    final usual = await other.container.read(currencyProvider.future);
    final offered = (await other.container.read(shopConfigProvider.future)).currencies;
    for (final chosen in offered.where((currency) => currency.code != usual.code).take(1)) {
      await other.container.read(currencyProvider.notifier).choose(chosen.code);

      await phone.signIn(account);
      await phone.sees('Home');
      await phone.follow(const AppDestination.account());
      await phone.sees('Marketing emails');
      ShopCurrency ofPrices() => phone.container.read(currencyProvider).requireValue;
      expect(phone.words, contains(_nameOf(ofPrices())));

      await phone.tap('Currency');
      await phone.tap(find.text(_nameOf(chosen)).last);
      await phone.look();
      expect(ofPrices().code, chosen.code);
    }
  });

  phoneTest('a profile and a two-step verification whose answers were lost show as the shop has them', (phone) async {
    final account = await _shop.newAccount();
    await phone.signIn(account);
    await phone.sees('Home');
    await phone.follow(const AppDestination.settings());
    await phone.type(_field('Full name'), 'Sara Haddad');
    await _withoutAnswer(phone, 'PATCH', '/me', () => phone.tap('Save profile'));
    await phone.follow(const AppDestination.account());
    final name = phone.words.contains('Sara Haddad');
    await _withoutAnswer(phone, 'PATCH', '/me', () => phone.tap('Marketing emails'));
    final marketing = _switch('Marketing emails', on: true).evaluate().isNotEmpty;
    final other = RealApp();
    await other.signIn(account);
    final kept = (other.session as SignedIn).account;
    expect((kept.name, kept.marketingOptIn), ('Sara Haddad', true));

    await phone.follow(const AppDestination.security());
    await phone.tap('Two-step verification');
    await phone.tap('Copy');
    final secret = phone.system.secrets.last;
    final code = await _shop.staff('totp', [secret, DateTime.now().millisecondsSinceEpoch]);
    await phone.type(find.byType(EditableText), code! as String);
    await _withoutAnswer(phone, 'POST', '/2fa/enable', () => phone.tap('Turn on'));
    await phone.back();
    await phone.sees('Sign-in');
    final twoStep = phone.words.contains('On');
    final third = RealApp();
    await third.submitPassword(account.email, account.password);
    expect(third.session, isA<SignInPending>());
    expect((name: name, marketing: marketing, twoStep: twoStep), (name: true, marketing: true, twoStep: true));
  });

  phoneTest('a notification setting whose answer was lost shows as the shop has it', (phone) async {
    final account = await _shop.newAccount(isMerchant: true);
    await phone.signIn(account);
    await phone.sees('Home');
    await phone.follow(const AppDestination.notificationPreferences());
    await phone.sees(_switch('Order completed', on: false));
    await _withoutAnswer(phone, 'PUT', '/notification-preferences', () => phone.tap('Order completed'));
    expect(_switch('Order completed', on: true), findsOneWidget);
  });

  phoneTest('a password change or a data request whose answer was lost is not called a failure', (phone) async {
    final account = await _shop.newAccount();
    await phone.signIn(account);
    await phone.sees('Home');
    final misled = <String>[];
    await phone.follow(const AppDestination.privacy());
    await _withoutAnswer(phone, 'POST', '/data-export', () => phone.tap('Request data export'));
    if (phone.words.contains(_tryAgain)) misled.add('data export');

    await phone.follow(const AppDestination.security());
    await phone.tap('Password');
    await _typePasswords(phone, current: account.password);
    await _withoutAnswer(phone, 'POST', '/password', () => phone.tap(_button('Change password')));
    if (phone.words.contains(_tryAgain)) misled.add('password');
    expect(misled, isEmpty);
  });

  phoneTest('a notice leaves the buttons of a question and of the start page free', (phone) async {
    final account = await _shop.newAccount();
    await phone.signIn(account);
    await phone.sees('Home');
    final covered = <String>[];
    await phone.follow(const AppDestination.settings());
    await phone.type(_field('Full name'), 'Sara Haddad');
    await phone.back();
    await phone.sees('Leave without saving?');
    await _write(phone, account, 'Your invoice is ready');
    await phone.sees(RegExp('Your invoice is ready'));
    await phone.look();
    for (final button in ['Discard changes', 'Keep editing']) {
      if (_button(button).evaluate().isEmpty) covered.add(button);
    }

    await _shop.staff('temporaryPassword', [account.id]);
    await phone.leaveAndReturn();
    await phone.sees('You were signed out. Sign in again to continue.');
    await phone.look();
    for (final button in ['Create an account', 'Sign in']) {
      if (_button(button).evaluate().isEmpty) covered.add(button);
    }
    expect(covered, isEmpty);
  });
}
