import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/keypad.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

import '../support/local_backend.dart';
import '../support/real_app.dart';
import '../support/real_phone.dart';

const _password = 'Another-Pass-7319';

/// Stands on the home page only for whoever is signed in.
const _balance = 'Available balance';

const _required = 'This field is required.';

/// How long something that needs no network may take, also on a busy machine.
const _atOnce = Duration(seconds: 2);

final LocalBackend _shop = LocalBackend.instance;

Finder _box(String label) => find.descendant(
  of: find.byWidgetPredicate((widget) => widget is AppField && widget.label == label),
  matching: find.byType(EditableText),
);

Finder _button(String label) => find.widgetWithText(AppButton, label).hitTestable();

String _typed(RealPhone phone, String label) => phone.tester.widget<EditableText>(_box(label)).controller.text;

int _sent(RealPhone phone, String path) => phone.app.network.paths.where((sent) => sent.endsWith(path)).length;

/// Fills the sign-in page, which is open already.
Future<void> _signIn(RealPhone phone, String email, String password) async {
  await phone.type(_box('Email address'), email);
  await phone.type(_box('Password'), password);
  await phone.tap(_button('Sign in'));
}

Future<void> _signOut(RealPhone phone) async {
  await phone.follow(const AppDestination.account());
  await phone.tap(find.text('Sign out'));
  await phone.tap(_button('Sign out').last);
  await phone.sees('Browse services');
}

/// Fills the sign-up page, which is open already.
Future<void> _fillSignUp(RealPhone phone, String email) async {
  final countries = await phone.container.read(offeredCountriesProvider.future);
  await phone.type(_box('First name'), 'Nadia');
  await phone.type(_box('Last name'), 'Example');
  await phone.type(_box('Email address'), email);
  await phone.tap('Select your country');
  await phone.tap(find.text(countries.first.name));
  await phone.type(_box('Phone number'), '+33612345678');
  await phone.type(_box('Password'), _password);
}

/// The second tap comes while the first one is still on its way.
Future<void> _tapTwiceOnSlowNetwork(RealPhone phone, Finder button) async {
  phone.app.network.delay = const Duration(milliseconds: 400);
  await phone.tapTwice(button);
  phone.app.network.delay = Duration.zero;
}

/// Copies the link out of the mail to [email] and pastes it on the page that waits for it.
Future<void> _pasteLink(RealPhone phone, String email, {required String path}) async {
  final link = await _shop.mailedLink(email, path: path);
  await phone.sees(find.text('Paste the link'), within: _atOnce);
  await phone.tap(find.text('Paste the link'));
  await phone.type(_box('Link from the email'), link);
  await phone.tap(_button('Open the link'));
}

/// The code an authenticator app shows for [secret]; [step] is 1 for the next one. Each works once.
Future<String> _code(String secret, [int step = 0]) async =>
    (await _shop.staff('totp', [secret, DateTime.now().millisecondsSinceEpoch, step]))! as String;

void main() {
  usePhones();

  phoneTest('a visitor signs up with the link of the mail, and the shop opens with the new account', (phone) async {
    final email = LocalBackend.freshEmail('visitor');
    await phone.tap('Create an account');
    await phone.tap(_button('Create account'));
    expect(phone.words.where((word) => word == _required), hasLength(5));
    expect(phone.words, contains('Choose your country from the list.'));
    await _fillSignUp(phone, email);
    await _tapTwiceOnSlowNetwork(phone, _button('Create account'));
    await phone.sees('Check your email');
    expect(_sent(phone, '/sign-up'), 1);
    await _pasteLink(phone, email, path: '/sign-in');
    await _tapTwiceOnSlowNetwork(phone, _button('Sign in to IMEI-HUB'));
    await phone.sees(_balance);
    expect(_sent(phone, '/verify'), 1);
    await phone.follow(const AppDestination.settings());
    await phone.sees(email);
    await phone.sees('Verified');
    expect(_typed(phone, 'Full name'), 'Nadia Example');
    await RealApp().signIn((id: 0, email: email, password: _password, isMerchant: false));
  });

  phoneTest('an address that was mistyped at the sign-up is corrected without typing the rest again', (phone) async {
    final email = LocalBackend.freshEmail('visitor');
    await phone.tap('Create an account');
    await _fillSignUp(phone, LocalBackend.freshEmail('mistyped'));
    await phone.tap(_button('Create account'));
    await phone.tap('Use a different email');
    await phone.sees(_box('Email address'), within: _atOnce);
    await phone.type(_box('Email address'), email);
    expect([_typed(phone, 'First name'), _typed(phone, 'Last name')], ['Nadia', 'Example']);
    await phone.type(_box('Password'), _password);
    await phone.tap(_button('Create account'));
    await phone.sees('Check your email');
    await _shop.mailedLink(email, path: '/sign-in');
  });

  phoneTest('a dead sign-in link leads to a new one, and that opens what the visitor had asked for', (phone) async {
    final account = await _shop.newAccount();
    await phone.tap('Browse services');
    await phone.follow(const AppDestination.addFunds());
    await phone.sees('Welcome back to your account.');
    await phone.follow(const AppDestination.signInLink('expired'));
    await phone.tap(_button('Sign in to IMEI-HUB'));
    await phone.tap(_button('Request a new link'));
    await phone.sees(_button('Email me the link'), within: _atOnce);
    await phone.type(_box('Email address'), account.email);
    await phone.tap(_button('Email me the link'));
    await phone.sees('Check your email');
    await _pasteLink(phone, account.email, path: '/sign-in');
    await phone.tap(_button('Sign in to IMEI-HUB'));
    await phone.sees('Add funds');
  });

  phoneTest('a forgotten password is replaced by the link of the mail, and the new one opens the shop', (phone) async {
    final account = await _shop.newAccount();
    await phone.tap('Sign in');
    await phone.tap('Forgot password?');
    await phone.type(_box('Email address'), 'nadia');
    await phone.tap(_button('Email me a reset link'));
    final withoutAt = phone.words;
    await phone.type(_box('Email address'), account.email);
    await phone.tap(_button('Email me a reset link'));
    await phone.sees('Check your email');
    await _pasteLink(phone, account.email, path: '/set-password');
    await phone.type(_box('New password'), _password);
    await phone.type(_box('Confirm new password'), _password);
    await _tapTwiceOnSlowNetwork(phone, _button('Save password'));
    await phone.sees('Your password is saved');
    expect(_sent(phone, '/password/reset'), 1);
    await phone.tap(_button('Sign in'));
    await _signIn(phone, account.email, account.password);
    await phone.sees('The email or password is incorrect.');
    await _signIn(phone, account.email, _password);
    await phone.sees(_balance, within: const Duration(seconds: 5));
    expect(withoutAt, isNot(contains(_required)));
  });

  phoneTest('two-step verification is turned on, asked for at the next sign-in and turned off', (phone) async {
    final account = await _shop.newAccount(isMerchant: true);
    await phone.signIn(account);
    await phone.sees(_balance);
    await phone.follow(const AppDestination.security());
    await phone.tap('Two-step verification');
    await phone.tap('Copy');
    final secret = phone.system.secrets.last;
    await phone.type(find.byType(EditableText).last, await _code(secret, -1));
    await phone.tap(_button('Turn on'));
    await phone.sees('Two-step verification is on');

    await _signOut(phone);
    await phone.tap('Sign in');
    await _signIn(phone, account.email, account.password);
    await phone.sees('Verify and sign in');
    for (final digit in (await _code(secret)).split('')) {
      await phone.tester.tap(find.descendant(of: find.byType(Keypad), matching: find.text(digit)));
      await phone.look(50);
    }
    await phone.tap(_button('Verify and sign in'));
    await phone.sees(_balance);

    await phone.follow(const AppDestination.security());
    await phone.tap('Two-step verification');
    await phone.type(find.byType(EditableText).last, await _code(secret, 1));
    await phone.tap(_button('Turn off'));
    await phone.sees('Off');
    await RealApp().signIn(account);
  });

  phoneTest('a sign-out needs no network, and the next person sees nothing of the first', (phone) async {
    final [first, next] = await Future.wait([_shop.newAccount(), _shop.newAccount(isMerchant: true)]);
    await _shop.credit(first, '77');
    await phone.signIn(first);
    await phone.sees(r'$77.00');
    phone.app.network.offline = true;
    await _signOut(phone);
    phone.app.network.offline = false;
    await phone.tap('Sign in');
    await _signIn(phone, next.email, next.password);
    await phone.sees(_balance);
    for (final tab in ['Orders', 'Wallet', 'Home']) {
      await phone.tap(tab);
      await phone.look();
      expect(phone.words.where((word) => word.contains('77.00') || word.contains(first.email)), isEmpty);
    }
  });

  phoneTest('after a start without a network no tab takes a person who is signed in for a visitor', (phone) async {
    await phone.signIn(await _shop.newAccount());
    await phone.sees(_balance);
    await phone.open();
    phone.app.network.offline = true;
    await phone.tap('Browse services');
    for (final tab in ['Orders', 'Wallet', 'Home']) {
      await phone.tap(tab);
      expect(phone.words.where((word) => word.startsWith('Sign in')), isEmpty, reason: tab);
    }
  });

  phoneTest('a temporary password and a changed address are put right without leaving the app', (phone) async {
    final account = await _shop.newAccount(isMerchant: true);
    final email = LocalBackend.freshEmail('changed');
    await _shop.staff('changeAccountEmail', [account.id, email]);
    final temporary = (await _shop.staff('temporaryPassword', [account.id]))! as String;
    await phone.tap('Sign in');
    await _signIn(phone, email, temporary);
    await phone.sees('Choose your own password');
    Future<void> choose(String password) async {
      await phone.type(_box('New password'), password);
      await phone.type(_box('Confirm new password'), password);
      await phone.tap(_button('Save and continue'));
    }

    await choose(temporary);
    await phone.look();
    final sameAgain = phone.words;
    await choose(_password);
    await phone.sees(_balance);

    await phone.follow(const AppDestination.account());
    await _pasteLink(phone, email, path: '/verify-email');
    await phone.tap(_button('Verify my email'));
    await phone.sees('Your email is verified');
    expect(phone.container.read(sessionControllerProvider), isA<SignedIn>());
    await RealApp().signIn((id: account.id, email: email, password: _password, isMerchant: true));
    expect(sameAgain, contains(matches('using now|current')));
  });
}
