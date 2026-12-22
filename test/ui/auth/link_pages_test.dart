import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/link_exchange.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/auth/presentation/finish_sign_up_page.dart';
import 'package:imei_hub/features/auth/presentation/link_request_page.dart';
import 'package:imei_hub/features/auth/presentation/set_password_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_form.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_link_page.dart';
import 'package:imei_hub/features/auth/presentation/verify_email_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../../unit/features/auth/auth_support.dart';
import '../support/live.dart';
import '../support/pump.dart';

const _exchange = '/store/v1/auth/verify';
const _finish = '/store/v1/auth/sign-up/finish';
const _reset = '/client/auth/password/reset';
const _verify = '/client/auth/verify-email';
const _resend = '/client/auth/verify-email/resend';
const _logout = '/client/auth/logout';
const _account = '/store/v1/me';

const _token = 'k3Jx9Qd7mT2vN8bR5yHc1WzA4uLsE6oPgF0iVtXnDqM';
const _password = 'Orchard-Lantern-8841';
const _email = 'da•••@example.com';
const _typed = {'firstName': 'Daniel', 'lastName': 'Whitmore', 'country': 'GB', 'phone': '+44 7700 900123'};
const _details = PersonDetails(firstName: 'Daniel', lastName: 'Whitmore', country: 'GB', phone: '+44 7700 900123');

/// The answer to a link that has nothing to tell, changed by [changes].
Map<String, Object?> _answer([Map<String, Object?> changes = const {}]) => {
  ...contractRoute('POST', _exchange).example! as Map<String, dynamic>,
  'claimedOrders': 0,
  ...changes,
};

void _opens(LiveScreen screen, [Map<String, Object?> changes = const {}]) {
  opensSession(screen.app, _exchange, AccountFamily.store, body: _answer(changes));
  readsAccount(screen.app, AccountFamily.store, {'hasPassword': !changes.containsKey('pendingDetails')});
}

const _elsewhere = {'requestedHere': false, 'maskedEmail': _email};
const _unfinished = {..._elsewhere, 'passwordSet': false, 'pendingDetails': _typed};

Finder _button(String label) => find.widgetWithText(AppButton, label);
Finder _box(String label) => find.descendant(
  of: find.byWidgetPredicate((widget) => widget is AppField && widget.label == label),
  matching: find.byType(EditableText),
);
bool _hasFocus(WidgetTester tester, String label) => tester.widget<EditableText>(_box(label)).focusNode.hasFocus;

/// Opens [page] over another one, as the app does.
Future<void> _open(LiveScreen screen, Widget page) async {
  await screen.show(const Center(child: Text('Shop')));
  Navigator.push(screen.tester.element(find.text('Shop')), MaterialPageRoute<void>(builder: (_) => page)).ignore();
  await screen.pass();
}

/// Waits until a page that closed is off the screen, and checks that only the page under it is left.
Future<void> _leaves(LiveScreen screen, Type page) async {
  await screen.pass(1000);
  expect(find.byType(page, skipOffstage: false), findsNothing);
  expect(find.text('Shop'), findsOneWidget);
}

ActionState<LinkExchange> _linkOf(LiveScreen screen) => screen.container.read(linkSignInProvider);
SessionState _sessionOf(LiveScreen screen) => screen.container.read(sessionControllerProvider);

void main() {
  setUpAll(loadAppFont);

  group('pictures', () {
    Future<void> confirm(LiveScreen screen) => screen.tap(_button('Sign in to IMEI-HUB'));

    screenPictures(
      'auth_links_sign_in',
      prepare: (_) async {},
      page: () => const SignInLinkPage(token: _token),
    );
    screenPictures(
      'auth_links_other_account',
      prepare: (screen) async {
        await screen.signIn(AccountFamily.store);
        screen.api.problem('POST', _exchange, 409, 'CONFLICT');
      },
      page: () => const SignInLinkPage(token: _token),
      after: confirm,
    );
    screenPictures(
      'auth_links_signed_in',
      prepare: (screen) async => _opens(screen, {..._elsewhere, 'claimedOrders': 2, 'claimSkipped': 'busy'}),
      page: () => const SignInLinkPage(token: _token),
      after: confirm,
    );
    screenPictures(
      'auth_links_expired',
      prepare: (screen) async => screen.api.problem('POST', _exchange, 410, 'TOKEN_INVALID'),
      page: () => const SignInLinkPage(token: _token),
      after: confirm,
    );
    screenPictures(
      'auth_links_finish',
      prepare: (screen) async {
        screen.api.example('GET', '/store/v1/config');
        _opens(screen, _unfinished);
      },
      page: () => const SignInLinkPage(token: _token),
      after: confirm,
    );
    screenPictures(
      'auth_links_finish_errors',
      prepare: (screen) async {
        screen.api.example('GET', '/store/v1/config');
        await screen.signIn(AccountFamily.store, account: {'hasPassword': false});
      },
      page: () => const FinishSignUpPage(
        details: PersonDetails(lastName: 'Whitmore', phone: '12'),
      ),
      after: (screen) => screen.tap(_button('Finish creating account')),
    );
    screenPictures(
      'auth_links_finish_already',
      prepare: (screen) async {
        screen.api.example('GET', '/store/v1/config');
        await screen.signIn(AccountFamily.store, account: {'hasPassword': false});
        screen.api.problem('POST', _finish, 409, 'CONFLICT');
        readsAccount(screen.app, AccountFamily.store);
      },
      page: () => const FinishSignUpPage(details: _details),
      after: (screen) async {
        await screen.type(_box('Password'), _password);
        await screen.tap(_button('Finish creating account'));
      },
    );

    screenPictures(
      'auth_links_finish_too_old',
      prepare: (screen) async {
        screen.api.example('GET', '/store/v1/config');
        await screen.signIn(AccountFamily.store, account: {'hasPassword': false});
        screen.api.problem('POST', _finish, 409, 'CONFLICT');
        readsAccount(screen.app, AccountFamily.store, {'hasPassword': false});
      },
      page: () => const FinishSignUpPage(details: _details),
      after: (screen) async {
        await screen.type(_box('Password'), _password);
        await screen.tap(_button('Finish creating account'));
      },
    );

    Future<void> save(LiveScreen screen, {String confirm = _password}) async {
      await screen.type(_box('New password'), _password);
      await screen.type(_box('Confirm new password'), confirm);
      await screen.tap(_button('Save password'));
    }

    screenPictures(
      'auth_links_password',
      prepare: (_) async {},
      page: () => const SetPasswordPage(token: _token),
    );
    screenPictures(
      'auth_links_password_refused',
      prepare: (screen) async =>
          screen.api.problem('POST', _reset, 429, 'RATE_LIMITED', headers: {'retry-after': '90'}),
      page: () => const SetPasswordPage(token: _token),
      after: save,
    );
    screenPictures(
      'auth_links_password_errors',
      prepare: (_) async {},
      page: () => const SetPasswordPage(token: _token),
      after: (screen) => save(screen, confirm: 'Orchard'),
    );
    screenPictures(
      'auth_links_password_saved',
      prepare: (screen) async => screen.api.reply('POST', _reset, null),
      page: () => const SetPasswordPage(token: _token),
      after: save,
    );
    screenPictures(
      'auth_links_verify',
      prepare: (_) async {},
      page: () => const VerifyEmailPage(token: _token),
    );
    screenPictures(
      'auth_links_verified',
      prepare: (screen) async => screen.api.reply('POST', _verify, null),
      page: () => const VerifyEmailPage(token: _token),
      after: (screen) => screen.tap(_button('Verify my email')),
    );
    screenPictures(
      'auth_links_verify_expired',
      prepare: (screen) async => screen.api.problem('POST', _verify, 410, 'TOKEN_INVALID'),
      page: () => const VerifyEmailPage(token: _token),
      after: (screen) => screen.tap(_button('Verify my email')),
    );
  });

  group('sign-in link', () {
    const page = SignInLinkPage(token: _token);
    final signIn = _button('Sign in to IMEI-HUB');

    testScreen('sends nothing before the tap, and leaves when there is nothing to say', (screen) async {
      _opens(screen);
      await _open(screen, page);
      expect(screen.api.requests, isEmpty);
      expect(find.textContaining(_token), findsNothing);

      await screen.tap(signIn);
      expect(screen.api.sent('POST', _exchange).single.body, {'token': _token, 'claimGuestOrders': true});
      expect(_sessionOf(screen), isA<SignedIn>());
      await _leaves(screen, SignInLinkPage);
      expect(_linkOf(screen), isA<ActionIdle<LinkExchange>>());
      expect(screen.routes.visited, isEmpty);
    });

    testScreen('leaves the guest orders alone when the box is not ticked', (screen) async {
      _opens(screen);
      await _open(screen, page);
      await screen.tap(find.text('Add the orders I placed as a guest with this email'));
      await screen.tap(signIn);
      expect(screen.api.sent('POST', _exchange).single.body, {'token': _token, 'claimGuestOrders': false});
    });

    testScreen('sends the link once, and stays open until the answer is there', (screen) async {
      final answer = holds(screen.app, _exchange);
      readsAccount(screen.app, AccountFamily.store);
      await _open(screen, page);
      await screen.tap(signIn);
      await screen.tester.tap(signIn, warnIfMissed: false);
      await screen.tester.binding.handlePopRoute();
      await screen.pass();
      expect(find.byType(SignInLinkPage), findsOneWidget);
      expect(screen.api.sent('POST', _exchange), hasLength(1));

      await screen.app.storeSession(AccountFamily.store);
      answer.complete(FakeReply(200, _answer({'claimedOrders': 1})));
      await screen.pass();
      expect(find.text('1 guest order was added to your account.'), findsOneWidget);
      await screen.tap(_button('Continue'));
      await _leaves(screen, SignInLinkPage);
      expect(_linkOf(screen), isA<ActionIdle<LinkExchange>>());
    });

    testScreen('keeps the news under the page of the two-step code', (screen) async {
      _opens(screen, {'next': 'totp', 'claimedOrders': 2});
      await _open(screen, page);
      await screen.tap(signIn);
      expect(find.text('One more step'), findsOneWidget);
      expect(find.textContaining('the code of your authenticator app'), findsOneWidget);
      expect(find.text('2 guest orders were added to your account.'), findsOneWidget);
      expect(_button('Not you? Sign out'), findsNothing);
      await screen.tap(_button('Continue'));
      await _leaves(screen, SignInLinkPage);
      expect(_sessionOf(screen), isA<SignInPending>());
    });

    testScreen('does not send a used link again when only the account could not be read', (screen) async {
      opensSession(screen.app, _exchange, AccountFamily.store, body: _answer());
      screen.api.problem('GET', _account, 503, 'UNAVAILABLE');
      await _open(screen, page);
      await screen.tap(signIn);
      await _leaves(screen, SignInLinkPage);
      expect(find.text('You are signed in, but we could not load your account.'), findsOneWidget);

      readsAccount(screen.app, AccountFamily.store);
      await screen.tap(find.text('Try again'));
      expect(_sessionOf(screen), isA<SignedIn>());
      expect(screen.api.sent('POST', _exchange), hasLength(1));
    });

    testScreen('leaves from under another page without closing that one', (screen) async {
      _opens(screen, {'next': 'totp', ..._elsewhere});
      screen.api.reply('POST', _logout, null);
      await _open(screen, page);
      await screen.tap(signIn);
      final code = MaterialPageRoute<void>(builder: (_) => const Center(child: Text('Code')));
      Navigator.push(screen.tester.element(find.byType(SignInLinkPage)), code).ignore();
      await screen.pass();
      await screen.tester.runAsync(() => screen.container.read(sessionControllerProvider.notifier).signOut());
      await screen.pass();
      expect(find.text('Code'), findsOneWidget);
      expect(find.byType(SignInLinkPage, skipOffstage: false), findsNothing);
      expect(screen.routes.visited, isEmpty);
    });

    testScreen('offers to sign out of an account that is not theirs', (screen) async {
      _opens(screen, _elsewhere);
      screen.api.reply('POST', _logout, null);
      await _open(screen, page);
      await screen.tap(signIn);
      expect(find.textContaining(_email), findsOneWidget);
      await screen.tap(_button('Not you? Sign out'));
      expect(_sessionOf(screen), isA<SignedOut>());
      expect(screen.routes.replaced, [const AppDestination.signIn()]);
    });

    testScreen('signs out of another account first, and then uses the same link', (screen) async {
      await screen.signIn(AccountFamily.client);
      screen.api
        ..problem('POST', _exchange, 409, 'CONFLICT')
        ..reply('POST', _logout, null);
      await _open(screen, page);
      await screen.tap(signIn);
      expect(find.textContaining('Another account is signed in'), findsOneWidget);
      expect(_sessionOf(screen), isA<SignedIn>());

      await screen.tap(_button('Sign out'));
      expect(find.textContaining('Another account is signed in'), findsNothing);
      expect(screen.routes.visited, isEmpty);

      _opens(screen);
      await screen.tap(signIn);
      await _leaves(screen, SignInLinkPage);
      expect(screen.api.sent('POST', _exchange).map((sent) => (sent.body! as Map)['token']), [_token, _token]);
    });

    testScreen('asks for a new link when this one is spent', (screen) async {
      screen.api.problem('POST', _exchange, 410, 'TOKEN_INVALID');
      await _open(screen, page);
      await screen.tap(signIn);
      expect(find.text('This sign-in link has expired'), findsOneWidget);
      await screen.tap(_button('Request a new link'));
      await screen.settle();
      expect(find.byType(LinkRequestPage), findsOneWidget);
      expect(_button('Email me the link'), findsOneWidget);
      expect(find.byType(SignInLinkPage, skipOffstage: false), findsNothing);
    });

    testScreen('needs no new link while somebody is signed in', (screen) async {
      await screen.signIn(AccountFamily.store);
      screen.api.problem('POST', _exchange, 410, 'TOKEN_INVALID');
      await _open(screen, page);
      await screen.tap(signIn);
      expect(_button('Request a new link'), findsNothing);
      await screen.tap(_button('Continue'));
      await _leaves(screen, SignInLinkPage);
    });

    testScreen('can be tried again when the shop was busy', (screen) async {
      screen.api.problem('POST', _exchange, 503, 'UNAVAILABLE');
      await _open(screen, page);
      await screen.tap(signIn);
      expect(find.textContaining('req-1'), findsOneWidget);
      _opens(screen);
      await screen.tap(signIn);
      await _leaves(screen, SignInLinkPage);
    });

    testScreen('shows nothing of what an earlier link did', (screen) async {
      _opens(screen, {'claimedOrders': 3});
      await screen.tester.runAsync(() => screen.container.read(linkSignInProvider.notifier).submit('earlier-link'));
      await _open(screen, page);
      expect(find.text('You opened a sign-in link'), findsOneWidget);
      screen.api.problem('POST', _exchange, 410, 'TOKEN_INVALID');
      await screen.tap(signIn);
      expect(find.text('This sign-in link has expired'), findsOneWidget);
    });
  });

  group('finish sign-up', () {
    const page = FinishSignUpPage(details: _details);
    final finish = _button('Finish creating account');

    Future<void> openUnfinished(LiveScreen screen) async {
      screen.api.example('GET', '/store/v1/config');
      await screen.signIn(AccountFamily.store, account: {'hasPassword': false});
    }

    testScreen('takes the place of the link, and sends the confirmed details', (screen) async {
      screen.api.example('GET', '/store/v1/config');
      _opens(screen, {..._unfinished, 'claimedOrders': 2});
      await _open(screen, const SignInLinkPage(token: _token));
      await screen.tap(_button('Sign in to IMEI-HUB'));
      await screen.pass(1000);
      expect(find.byType(SignInLinkPage, skipOffstage: false), findsNothing);
      expect(find.textContaining(_email), findsOneWidget);
      expect(find.text('2 guest orders were added to your account.'), findsOneWidget);

      screen.api.reply('POST', _finish, accountOf(AccountFamily.store));
      readsAccount(screen.app, AccountFamily.store);
      await screen.type(_box('First name'), 'Danielle');
      await screen.type(_box('Password'), _password);
      await screen.tap(finish);
      expect(screen.api.sent('POST', _finish).single.body, {
        ..._typed,
        'firstName': 'Danielle',
        'phone': '+447700900123',
        'password': _password,
      });
      await _leaves(screen, FinishSignUpPage);
      expect(find.text('Your account is ready'), findsOneWidget);
      expect(_linkOf(screen), isA<ActionIdle<LinkExchange>>());
    });

    testScreen('sends nothing while a box is wrong, and goes to the first one', (screen) async {
      await openUnfinished(screen);
      await _open(screen, page);
      await screen.type(_box('Last name'), '');
      await screen.tap(finish);
      expect(find.text('This field is required.'), findsNWidgets(2));
      expect(_hasFocus(screen.tester, 'Last name'), isTrue);
      expect(screen.api.sent('POST', _finish), isEmpty);
    });

    testScreen('shows what the API refuses under its box, and keeps what was typed', (screen) async {
      await openUnfinished(screen);
      screen.api.problem('POST', _finish, 422, 'WEAK_PASSWORD', errors: [(field: 'password', code: 'WEAK_PASSWORD')]);
      await _open(screen, page);
      await screen.type(_box('Password'), _password);
      await screen.tap(finish);
      expect(_hasFocus(screen.tester, 'Password'), isTrue);
      expect(find.text(passwordRules), findsNothing);
      expect(screen.tester.widget<EditableText>(_box('Password')).controller.text, _password);
    });

    testScreen('keeps the form still while it is sent', (screen) async {
      screen.api.example('GET', '/store/v1/config');
      _opens(screen, _unfinished);
      await _open(screen, const SignInLinkPage(token: _token));
      await screen.tap(_button('Sign in to IMEI-HUB'));
      await screen.pass(1000);
      final answer = holds(screen.app, _finish);
      await screen.type(_box('Password'), _password);
      // The box with the focus first comes into view.
      await screen.pass();
      final place = screen.tester.getTopLeft(_box('Password'));
      await screen.tap(finish);
      await screen.tester.tap(finish, warnIfMissed: false);
      await screen.pass();
      expect(screen.tester.getTopLeft(_box('Password')), place);
      expect(find.textContaining(_email), findsOneWidget);
      expect(screen.tester.widget<AppButton>(_button('Not you? Sign out')).onTap, isNull);
      expect(screen.api.sent('POST', _finish), hasLength(1));

      answer.complete(FakeReply(200, accountOf(AccountFamily.store)));
      await _leaves(screen, FinishSignUpPage);
    });

    testScreen('gives the room of a refusal to the boxes while the keyboard is open', (screen) async {
      await openUnfinished(screen);
      screen.api.problem('POST', _finish, 503, 'UNAVAILABLE');
      await _open(screen, page);
      await screen.type(_box('Password'), _password);
      await screen.tap(finish);
      final refusal = find.textContaining('temporarily unavailable');
      expect(refusal, findsOneWidget);

      await screen.tap(_box('Password'));
      screen.tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await screen.pass();
      expect(refusal, findsNothing);
      expect(screen.tester.getBottomLeft(_box('Password')).dy, lessThan(screen.tester.getTopLeft(finish).dy));

      screen.tester.view.viewInsets = FakeViewPadding.zero;
      await screen.pass();
      expect(refusal, findsOneWidget);
    }, size: smallPhone);

    testScreen('leaves when the finished account cannot be read', (screen) async {
      await openUnfinished(screen);
      screen.api
        ..reply('POST', _finish, accountOf(AccountFamily.store))
        ..problem('GET', _account, 503, 'UNAVAILABLE');
      await _open(screen, page);
      await screen.type(_box('Password'), _password);
      await screen.tap(finish);
      await _leaves(screen, FinishSignUpPage);
      expect(find.text('You are signed in, but we could not load your account.'), findsOneWidget);
      expect(screen.routes.visited, isEmpty);
    });

    testScreen('says when the account was finished elsewhere', (screen) async {
      await openUnfinished(screen);
      screen.api.problem('POST', _finish, 409, 'CONFLICT');
      readsAccount(screen.app, AccountFamily.store);
      await _open(screen, page);
      await screen.type(_box('Password'), _password);
      await screen.tap(finish);
      expect(find.textContaining('already has a password'), findsOneWidget);
      await screen.tap(_button('Continue'));
      await _leaves(screen, FinishSignUpPage);
      expect(_sessionOf(screen), isA<SignedIn>());
    });

    testScreen('leads to a new link when it is too late to finish', (screen) async {
      await openUnfinished(screen);
      screen.api
        ..problem('POST', _finish, 409, 'CONFLICT')
        ..reply('POST', _logout, null);
      await _open(screen, page);
      await screen.type(_box('Password'), _password);
      await screen.tap(finish);
      await screen.tap(find.text('Sign out and request a new link'));
      expect(_sessionOf(screen), isA<SignedOut>());
      expect(screen.routes.replaced, [const AppDestination.signIn()]);
    });

    testScreen('forgets what the link did when the person goes back', (screen) async {
      screen.api.example('GET', '/store/v1/config');
      _opens(screen, _unfinished);
      await _open(screen, const SignInLinkPage(token: _token));
      await screen.tap(_button('Sign in to IMEI-HUB'));
      await screen.tester.binding.handlePopRoute();
      await screen.pass();
      await _leaves(screen, FinishSignUpPage);
      expect(_linkOf(screen), isA<ActionIdle<LinkExchange>>());
    });
  });

  group('set password', () {
    const page = SetPasswordPage(token: _token);
    final save = _button('Save password');

    Future<void> fill(LiveScreen screen, {String confirm = _password}) async {
      await screen.type(_box('New password'), _password);
      await screen.type(_box('Confirm new password'), confirm);
    }

    testScreen('saves the password and leads to the sign-in', (screen) async {
      screen.api.reply('POST', _reset, null);
      await _open(screen, page);
      expect(find.textContaining(_token), findsNothing);
      await screen.tap(save);
      expect(screen.api.requests, isEmpty);

      await fill(screen);
      await screen.tap(save);
      expect(screen.api.sent('POST', _reset).single.body, {'token': _token, 'password': _password});
      expect(find.text('Your password is saved'), findsOneWidget);
      await screen.tap(_button('Sign in'));
      expect(screen.routes.replaced, [const AppDestination.signIn()]);
    });

    testScreen('sends nothing while the two passwords differ', (screen) async {
      await _open(screen, page);
      await fill(screen, confirm: 'Orchard');
      await screen.tap(save);
      expect(find.text('The two passwords do not match.'), findsOneWidget);
      expect(_hasFocus(screen.tester, 'Confirm new password'), isTrue);
      expect(screen.api.requests, isEmpty);
    });

    testScreen('goes from one box to the other with the keyboard', (screen) async {
      await _open(screen, page);
      await screen.type(_box('New password'), _password);
      await screen.tester.testTextInput.receiveAction(TextInputAction.next);
      await screen.pass();
      expect(_hasFocus(screen.tester, 'Confirm new password'), isTrue);
    });

    testScreen('goes back to the password that the API refuses', (screen) async {
      screen.api.problem('POST', _reset, 422, 'WEAK_PASSWORD', errors: [(field: 'password', code: 'WEAK_PASSWORD')]);
      await _open(screen, page);
      await fill(screen);
      await screen.tap(save);
      expect(_hasFocus(screen.tester, 'New password'), isTrue);
      expect(find.text(passwordRules), findsNothing);
    });

    testScreen('leaves the account that is signed in here', (screen) async {
      await screen.signIn(AccountFamily.client);
      screen.api.reply('POST', _reset, null);
      await _open(screen, page);
      await fill(screen);
      await screen.tap(save);
      expect(_button('Sign in'), findsNothing);
      await screen.tap(_button('Continue'));
      await _leaves(screen, SetPasswordPage);
      expect(_sessionOf(screen), isA<SignedIn>());
    });

    testScreen('asks for a new link when this one is spent', (screen) async {
      screen.api.problem('POST', _reset, 410, 'TOKEN_INVALID');
      await _open(screen, page);
      await fill(screen);
      await screen.tap(save);
      expect(find.text('This link has expired'), findsOneWidget);
      await screen.tap(_button('Request a new link'));
      expect(screen.routes.replaced, [const AppDestination.forgotPassword()]);
    });
  });

  group('verify email', () {
    const page = VerifyEmailPage(token: _token);
    final verify = _button('Verify my email');

    testScreen('tells a visitor before the tap and after it that the password ends', (screen) async {
      screen.api.reply('POST', _verify, null);
      await _open(screen, page);
      expect(screen.api.requests, isEmpty);
      expect(find.textContaining(_token), findsNothing);
      expect(find.textContaining('your password stops working'), findsOneWidget);
      await screen.tap(verify);
      expect(screen.api.sent('POST', _verify).single.body, {'token': _token});
      expect(find.text('Your email is verified'), findsOneWidget);
      expect(find.textContaining('Choose a new password with the link we just emailed you'), findsOneWidget);
      await screen.tap(_button('Sign in'));
      expect(screen.routes.replaced, [const AppDestination.signIn()]);
    });

    testScreen('stays under the sign-in for a visitor who goes there first', (screen) async {
      await _open(screen, page);
      await screen.tap(_button('Sign in first'));
      expect(screen.routes.visited, [const AppDestination.signIn()]);
      expect(screen.routes.replaced, isEmpty);

      await screen.signIn(AccountFamily.client);
      await screen.pass();
      expect(find.textContaining('your password stops working'), findsNothing);
      expect(_button('Sign in first'), findsNothing);
    });

    testScreen('goes on in the app when somebody is signed in', (screen) async {
      await screen.signIn(AccountFamily.client);
      screen.api.reply('POST', _verify, null);
      await _open(screen, page);
      await screen.tap(verify);
      expect(find.text('Your address is confirmed.'), findsOneWidget);
      await screen.tap(_button('Continue'));
      await _leaves(screen, VerifyEmailPage);
      expect(screen.routes.visited, isEmpty);
    });

    testScreen('sends a merchant a new link when this one is spent', (screen) async {
      await screen.signIn(AccountFamily.client, account: {'emailVerifiedAt': null});
      screen.api
        ..problem('POST', _verify, 410, 'TOKEN_INVALID')
        ..problem('POST', _resend, 429, 'RATE_LIMITED', headers: {'retry-after': '90'});
      await _open(screen, page);
      await screen.tap(verify);
      expect(find.textContaining('or your password stops working'), findsOneWidget);
      await screen.tap(_button('Send a new link'));
      expect(find.textContaining('Try again in 90 s'), findsOneWidget);

      screen.api.reply('POST', _resend, null);
      await screen.tap(_button('Send a new link'));
      await _leaves(screen, VerifyEmailPage);
      expect(find.text('A new link is on its way to your email'), findsOneWidget);
    });

    testScreen('offers the new link also when the account page sent the email before', (screen) async {
      await screen.signIn(AccountFamily.client, account: {'emailVerifiedAt': null});
      screen.api
        ..reply('POST', _resend, null)
        ..problem('POST', _verify, 410, 'TOKEN_INVALID');
      await screen.tester.runAsync(screen.container.read(resendVerificationProvider.notifier).submit);
      await _open(screen, page);
      await screen.tap(verify);
      expect(screen.tester.widget<AppButton>(_button('Send a new link')).busy, isFalse);
      await screen.tap(_button('Send a new link'));
      await _leaves(screen, VerifyEmailPage);
      expect(screen.api.sent('POST', _resend), hasLength(2));
    });

    testScreen('tells an account that is verified already', (screen) async {
      await screen.signIn(AccountFamily.client, account: {'emailVerifiedAt': '2026-10-01T08:00:00.000Z'});
      screen.api.problem('POST', _verify, 410, 'TOKEN_INVALID');
      await _open(screen, page);
      await screen.tap(verify);
      expect(find.textContaining('verified already'), findsOneWidget);
      await screen.tap(_button('Continue'));
      await _leaves(screen, VerifyEmailPage);
    });

    testScreen('leads a visitor with a spent link to the sign-in or the support', (screen) async {
      screen.api.problem('POST', _verify, 410, 'TOKEN_INVALID');
      await _open(screen, page);
      await screen.tap(verify);
      await screen.tap(_button('Contact support'));
      expect(screen.routes.visited, [const AppDestination.support()]);
      await screen.tap(_button('Sign in'));
      expect(screen.routes.replaced, [const AppDestination.signIn()]);
    });
  });
}
