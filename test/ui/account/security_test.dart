import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/account/presentation/password_page.dart';
import 'package:imei_hub/features/account/presentation/security_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../support/contract.dart';
import '../support/live.dart';
import '../support/pump.dart';

const _unlock = 'Unlock with fingerprint';
const _confirm = 'Confirm every payment';
const _hide = 'Hide my balance';

SecurityPage _page() => SecurityPage(onTwoStep: () {});

/// Signs in, with what is set on this phone, how the shop's bot stands and whether customers have a store balance.
Future<void> _signIn(
  LiveScreen screen,
  AccountFamily family, {
  Map<String, Object?> account = const {},
  Map<String, bool> phone = const {},
  bool bot = false,
  bool linked = false,
  bool balance = true,
}) async {
  await screen.app.jsonStore.write('phone_settings', phone);
  screen.api.reply('GET', '/client/telegram/link', {
    'available': bot,
    'linked': linked,
    'username': linked ? 'zain_hub' : null,
    'linkedAt': linked ? '2026-11-08T09:30:00.000Z' : null,
  });
  final wallet = contractRoute('GET', '/store/v1/me/wallet').example! as Map<String, dynamic>;
  screen.api.reply('GET', '/store/v1/me/wallet', {
    ...wallet,
    if (!balance) ...{'enabled': false, 'balance': '0.0000', 'available': '0.0000'},
  });
  await screen.signIn(family, account: account);
}

PhoneSettings? _settings(LiveScreen screen) => screen.container.read(phoneSettingsProvider);

bool _isOn(LiveScreen screen, String title) =>
    screen.tester.widget<SwitchRow>(find.widgetWithText(SwitchRow, title)).on;

/// A person who takes their time before the question of the phone.
final class _SlowOwner implements OwnerCheck {
  final List<String> asked = [];
  final Completer<OwnerAnswer> answer = Completer();

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<OwnerAnswer> ask(String reason) {
    asked.add(reason);
    return answer.future;
  }
}

void main() {
  setUpAll(loadAppFont);

  screenPictures(
    'security_protected',
    prepare: (screen) => _signIn(
      screen,
      AccountFamily.client,
      account: {'twofaEnabled': true},
      phone: {'unlock': true, 'confirmPayments': true},
    ),
    page: _page,
  );

  screenPictures(
    'security_open',
    prepare: (screen) => _signIn(screen, AccountFamily.client, bot: true, linked: true),
    page: _page,
  );

  screenPictures(
    'security_no_password',
    prepare: (screen) => _signIn(screen, AccountFamily.store, account: {'hasPassword': false}, phone: {'unlock': true}),
    page: _page,
  );

  group('the head card', () {
    for (final (phone, twoStep, title, text) in [
      ({'unlock': true}, true, 'Your wallet is protected', 'Fingerprint and two-step verification are on.'),
      ({'unlock': true}, false, 'Your wallet is protected', 'Unlock with fingerprint is on.'),
      (<String, bool>{}, true, 'Your wallet is protected', 'Two-step verification is on.'),
      ({'confirmPayments': true}, false, 'Your wallet is protected', 'Every payment asks for your fingerprint.'),
      (<String, bool>{}, false, 'Protect your wallet', 'Choose below what keeps others out.'),
    ]) {
      testScreen('says "$text"', (screen) async {
        await _signIn(screen, AccountFamily.client, account: {'twofaEnabled': twoStep}, phone: phone);
        await screen.show(_page());
        expect(find.text(title), findsOneWidget);
        expect(find.text(text), findsOneWidget);
      });
    }

    for (final (twoStep, title) in [(true, 'Your account is protected'), (false, 'Protect your account')]) {
      testScreen('tells a customer, who may have no wallet, "$title"', (screen) async {
        await _signIn(screen, AccountFamily.store, account: {'twofaEnabled': twoStep});
        await screen.show(_page());
        expect(find.text(title), findsOneWidget);
      });
    }

    testScreen('follows a switch at once', (screen) async {
      await _signIn(screen, AccountFamily.client);
      await screen.show(_page());
      await screen.tap(find.text(_unlock));
      expect(find.text('Protect your wallet'), findsNothing);
      expect(find.text('Unlock with fingerprint is on.'), findsOneWidget);
    });
  });

  group('a switch that keeps others out', () {
    for (final (title, key, onReason, offReason) in [
      (_unlock, 'unlock', 'Turn on unlock with fingerprint', 'Turn off unlock with fingerprint'),
      (_confirm, 'confirmPayments', 'Confirm every payment from now on', 'Stop confirming every payment'),
    ]) {
      testScreen('"$title" asks for the fingerprint both ways and is stored', (screen) async {
        await _signIn(screen, AccountFamily.client);
        await screen.show(_page());
        await screen.tap(find.text(title));
        expect(_isOn(screen, title), isTrue);
        expect(await screen.app.jsonStore.read('phone_settings'), containsPair(key, true));
        await screen.tap(find.text(title));
        expect(_isOn(screen, title), isFalse);
        expect(await screen.app.jsonStore.read('phone_settings'), containsPair(key, false));
        expect(screen.owner.asked, [onReason, offReason]);
      });
    }

    testScreen('stays off on a phone without a screen lock, and says how to get one', (screen) async {
      await _signIn(screen, AccountFamily.client);
      screen.owner.available = false;
      await screen.show(_page());
      await screen.tap(find.text(_unlock));
      expect(_isOn(screen, _unlock), isFalse);
      expect(screen.owner.asked, isEmpty);
      expect(find.text('This phone has no screen lock. Set one in its settings first.'), findsOneWidget);
    });

    testScreen('asks one question at a time', (screen) async {
      await _signIn(screen, AccountFamily.client);
      final owner = _SlowOwner();
      await screen.show(ProviderScope(overrides: [ownerCheckProvider.overrideWithValue(owner)], child: _page()));
      await screen.tap(find.text(_unlock));
      await screen.tap(find.text(_unlock));
      await screen.tap(find.text(_confirm));
      expect(owner.asked, ['Turn on unlock with fingerprint']);
      owner.answer.complete(OwnerAnswer.confirmed);
      await screen.pass();
      expect(_isOn(screen, _unlock), isTrue);
      expect(_isOn(screen, _confirm), isFalse);
    });

    testScreen('stays as it was when the question is closed, without a word', (screen) async {
      await _signIn(screen, AccountFamily.client, phone: {'unlock': true});
      screen.owner.answer = OwnerAnswer.dismissed;
      await screen.show(_page());
      await screen.tap(find.text(_unlock));
      await screen.tap(find.text(_confirm));
      expect(_isOn(screen, _unlock), isTrue);
      expect(_isOn(screen, _confirm), isFalse);
      expect(screen.owner.asked, hasLength(2));
    });

    testScreen('says when the phone refuses after too many tries', (screen) async {
      await _signIn(screen, AccountFamily.client, phone: {'confirmPayments': true});
      screen.owner.answer = OwnerAnswer.locked;
      await screen.show(_page());
      await screen.tap(find.text(_confirm));
      expect(_settings(screen)?.confirmPayments, isTrue);
      expect(find.text('Too many tries. Wait a moment, then try again.'), findsOneWidget);
    });
  });

  testScreen('hiding the balance needs no fingerprint and keeps the other settings', (screen) async {
    await _signIn(screen, AccountFamily.client, phone: {'unlock': true});
    await screen.show(_page());
    await screen.tap(find.text(_hide));
    expect(_isOn(screen, _hide), isTrue);
    expect(screen.owner.asked, isEmpty);
    expect(await screen.app.jsonStore.read('phone_settings'), {
      'unlock': true,
      'confirmPayments': false,
      'hideBalance': true,
    });
  });

  testScreen('a customer without a store balance has none to hide', (screen) async {
    await _signIn(screen, AccountFamily.store, balance: false);
    await screen.show(_page());
    expect(find.text(_hide), findsNothing);
    expect(find.text(_unlock), findsOneWidget);
  });

  testScreen('a customer confirms payments only where the phone was already set so, and can end it', (screen) async {
    await _signIn(screen, AccountFamily.store, phone: {'confirmPayments': true});
    await screen.show(_page());
    await screen.tap(find.text(_confirm));
    expect(_isOn(screen, _confirm), isFalse);
  });

  testScreen('a customer with a password has no row for payments', (screen) async {
    await _signIn(screen, AccountFamily.store);
    await screen.show(_page());
    expect(find.text(_confirm), findsNothing);
    expect(find.text('Change your password'), findsOneWidget);
  });

  testScreen('the rows lead to their pages', (screen) async {
    await _signIn(screen, AccountFamily.client, bot: true);
    var twoStep = 0;
    await screen.show(SecurityPage(onTwoStep: () => twoStep++));
    await screen.tap(find.text('Two-step verification'));
    expect(twoStep, 1);
    await screen.tap(find.text('Telegram'));
    expect(screen.routes.visited, [const AppDestination.telegram()]);
    await screen.tap(find.text('Password'));
    expect(find.byType(PasswordPage), findsOneWidget);
  });

  testScreen('an account without a password is led to the email that sets one, not to two-step', (screen) async {
    await _signIn(screen, AccountFamily.store, account: {'hasPassword': false});
    var twoStep = 0;
    await screen.show(SecurityPage(onTwoStep: () => twoStep++));
    expect(find.text('Change your password'), findsNothing);
    await screen.tester.tap(find.text('Two-step verification'));
    await screen.tap(find.widgetWithText(AppButton, 'Create a password'));
    expect(screen.routes.visited, [const AppDestination.forgotPassword()]);
    expect(twoStep, 0);
  });

  group('Telegram', () {
    for (final (family, linked, note, state) in [
      (AccountFamily.client, true, 'Order in a chat', 'Connected'),
      (AccountFamily.store, false, 'Order results in a chat', 'Not connected'),
    ]) {
      testScreen('says how it stands for ${family.name}', (screen) async {
        await _signIn(screen, family, bot: true, linked: linked);
        await screen.show(_page());
        final row = screen.tester.widget<LinkRow>(find.widgetWithText(LinkRow, 'Telegram'));
        expect((row.note, row.endText), (note, state));
      });
    }

    testScreen('has no row while its state cannot be read, and the rest of the page stands', (screen) async {
      await screen.app.jsonStore.write('phone_settings', const <String, bool>{});
      screen.api.problem('GET', '/client/telegram/link', 500, 'INTERNAL_ERROR');
      await screen.signIn(AccountFamily.client);
      await screen.show(_page());
      expect(find.text('Telegram'), findsNothing);
      expect(find.text(_unlock), findsOneWidget);
    });
  });

  testScreen('nothing of the account stays after a sign-out', (screen) async {
    await _signIn(screen, AccountFamily.client);
    screen.api.reply('POST', '/client/auth/logout', null);
    await screen.show(_page());
    await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
    await screen.pass();
    expect(find.text('Sign-in'), findsNothing);
    expect(find.text(_unlock), findsNothing);
  });
}
