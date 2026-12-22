import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/account/presentation/own_password_gate.dart';
import 'package:imei_hub/features/account/presentation/password_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';

const _route = '/client/security/password';
const _current = 'Orchard-Lantern-8841';
const _next = 'Quartz-Meadow-9082';

Finder _box(String label) =>
    find.descendant(of: find.widgetWithText(AppField, label), matching: find.byType(EditableText));
final Finder _currentBox = _box('Current password');
final Finder _nextBox = _box('New password');
final Finder _againBox = _box('Confirm new password');
final Finder _button = find.byType(AppButton);

Future<void> _fill(LiveScreen screen, {String current = _current, String next = _next, String? again}) async {
  await screen.type(_currentBox, current);
  await screen.type(_nextBox, next);
  await screen.type(_againBox, again ?? next);
}

bool _hasFocus(LiveScreen screen, Finder box) => screen.tester.widget<EditableText>(box).focusNode.hasFocus;

String _typedIn(LiveScreen screen, Finder box) => screen.tester.widget<EditableText>(box).controller.text;

void _refuse(LiveScreen screen, String field, String code) =>
    screen.api.problem('POST', _route, 422, 'VALIDATION_FAILED', errors: [(field: field, code: code)]);

void main() {
  setUpAll(loadAppFont);

  screenPictures('security_password', prepare: (screen) => screen.signIn(AccountFamily.client), page: PasswordPage.new);

  screenPictures(
    'security_password_refused',
    prepare: (screen) async {
      _refuse(screen, 'currentPassword', 'INVALID_PASSWORD');
      await screen.signIn(AccountFamily.client);
    },
    page: PasswordPage.new,
    after: (screen) async {
      await _fill(screen);
      await screen.tap(_button);
    },
  );

  screenPictures(
    'security_password_limited',
    prepare: (screen) async {
      screen.api.problem('POST', _route, 429, 'RATE_LIMITED', headers: {'retry-after': '540'});
      await screen.signIn(AccountFamily.client);
    },
    page: PasswordPage.new,
    after: (screen) async {
      await _fill(screen);
      await screen.tap(_button);
    },
  );

  screenPictures(
    'security_password_changed',
    prepare: (screen) async {
      screen.api.reply('POST', _route, null);
      await screen.signIn(AccountFamily.client);
    },
    page: PasswordPage.new,
    after: (screen) async {
      await _fill(screen);
      await screen.tap(_button);
    },
  );

  Future<void> signInTemporary(LiveScreen screen) =>
      screen.signIn(AccountFamily.client, account: {'mustChangePassword': true});

  screenPictures(
    'security_password_temporary',
    prepare: signInTemporary,
    page: () => const OwnPasswordGate(child: SizedBox()),
  );

  screenPictures(
    'tab_password_temporary',
    prepare: signInTemporary,
    page: () => const AppPage(child: OwnPasswordGate.tab('Wallet', child: SizedBox())),
  );

  testScreen('a temporary password gives way to what was asked for once it is changed', (screen) async {
    await signInTemporary(screen);
    await screen.show(const OwnPasswordGate(child: Text('What was asked for')));
    expect(find.text('What was asked for'), findsNothing);
    screen.api
      ..reply('POST', _route, null)
      ..reply('GET', '/client/auth/me', {
        ...contractRoute('GET', '/client/auth/me').example! as Map<String, Object?>,
        'mustChangePassword': false,
      });
    await _fill(screen);
    await screen.tap(_button);
    expect(find.text('What was asked for'), findsOneWidget);
    expect(find.text('Password changed. You were signed out on your other devices.'), findsOneWidget);
  });

  for (final (family, route) in [(AccountFamily.client, _route), (AccountFamily.store, '/store/v1/me/password')]) {
    testScreen('changes the password of ${family.name}, tells it, and forgets what was typed', (screen) async {
      screen.api.reply('POST', route, null);
      await screen.signIn(family);
      await screen.show(const PasswordPage());
      await _fill(screen);
      await screen.tap(_button);
      expect(screen.api.sent('POST', route).single.body, {'currentPassword': _current, 'newPassword': _next});
      expect(find.text('Password changed. You were signed out on your other devices.'), findsOneWidget);
      for (final box in [_currentBox, _nextBox, _againBox]) {
        expect(_typedIn(screen, box), isEmpty);
      }
      expect(screen.tester.widget<AppButton>(_button).onTap, isNull);
    });
  }

  testScreen('the button waits for the rules, and each rule says how it stands', (screen) async {
    final semantics = screen.tester.ensureSemantics();
    await screen.signIn(AccountFamily.client);
    await screen.show(const PasswordPage());

    const rules = {
      'long': '10 to 128 characters',
      'varied': 'At least 5 different characters',
      'new': 'Not your current password',
      'repeated': 'The two new passwords match',
    };
    void expectMet(Set<String> met) {
      for (final MapEntry(:key, :value) in rules.entries) {
        expect(find.bySemanticsLabel('$value, ${met.contains(key) ? 'done' : 'not yet'}'), findsOneWidget, reason: key);
      }
      final ready = met.length == rules.length;
      expect(screen.tester.widget<AppButton>(_button).onTap, ready ? isNotNull : isNull);
    }

    expectMet({});
    await _fill(screen, next: 'aaaaaaaaaaaa');
    expectMet({'long', 'new', 'repeated'});
    await _fill(screen, next: 'Abcd1');
    expectMet({'varied', 'new', 'repeated'});
    await _fill(screen, next: 'Quartz-${'x' * 122}');
    expectMet({'varied', 'new', 'repeated'});
    await _fill(screen, next: _current);
    expectMet({'long', 'varied', 'repeated'});
    await _fill(screen, again: 'Quartz');
    expectMet({'long', 'varied', 'new'});
    await _fill(screen);
    expectMet(rules.keys.toSet());
    semantics.dispose();
  });

  testScreen('without the current password the button waits too', (screen) async {
    await screen.signIn(AccountFamily.client);
    await screen.show(const PasswordPage());
    await _fill(screen, current: '');
    expect(screen.tester.widget<AppButton>(_button).onTap, isNull);
  });

  testScreen('"next" on the keyboard leads from box to box, past the eye', (screen) async {
    await screen.signIn(AccountFamily.client);
    await screen.show(const PasswordPage());
    await screen.tester.showKeyboard(_currentBox);
    for (final box in [_nextBox, _againBox]) {
      await screen.tester.testTextInput.receiveAction(TextInputAction.next);
      await screen.pass();
      expect(_hasFocus(screen, box), isTrue);
    }
  });

  testScreen('the box that is typed in stays visible over the keyboard of a small phone', (screen) async {
    await screen.signIn(AccountFamily.client);
    await screen.show(const PasswordPage());
    screen.tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await screen.tester.showKeyboard(_againBox);
    await screen.pass();
    final box = screen.tester.getRect(_againBox);
    expect(box.top, greaterThan(100));
    expect(box.bottom, lessThan(screen.tester.getRect(_button).top));
  }, size: smallPhone);

  group('"done" on the keyboard', () {
    Future<void> done(LiveScreen screen) async {
      await screen.tester.showKeyboard(_againBox);
      await screen.tester.testTextInput.receiveAction(TextInputAction.done);
      await screen.pass();
    }

    testScreen('sends a form that is complete', (screen) async {
      screen.api.reply('POST', _route, null);
      await screen.signIn(AccountFamily.client);
      await screen.show(const PasswordPage());
      await _fill(screen);
      await done(screen);
      expect(screen.api.sent('POST', _route), hasLength(1));
    });

    testScreen('leads back to a new password that breaks a rule', (screen) async {
      await screen.signIn(AccountFamily.client);
      await screen.show(const PasswordPage());
      await _fill(screen, next: 'short');
      await done(screen);
      expect(_hasFocus(screen, _nextBox), isTrue);
    });

    testScreen('says which box is empty or different, without a call', (screen) async {
      await screen.signIn(AccountFamily.client);
      await screen.show(const PasswordPage());
      await _fill(screen, current: '', again: 'Quartz');
      await done(screen);
      expect(find.text('This field is required.'), findsOneWidget);
      expect(find.text('The two passwords do not match.'), findsOneWidget);
      expect(_hasFocus(screen, _currentBox), isTrue);
      expect(screen.api.sent('POST', _route), isEmpty);
    });
  });

  for (final (field, code, box, sentence) in [
    ('currentPassword', 'INVALID_PASSWORD', _currentBox, 'The current password is not correct.'),
    (
      'newPassword',
      'WEAK_PASSWORD',
      _nextBox,
      'Use 10–128 characters, at least 5 different ones, no common words, sequences, parts of your name or email, or the '
          'password you are using now.',
    ),
  ]) {
    testScreen('$code stands under its box, which takes the focus, and the form can be sent again', (screen) async {
      _refuse(screen, field, code);
      await screen.signIn(AccountFamily.client);
      await screen.show(const PasswordPage());
      await _fill(screen);
      await screen.tap(_button);
      expect(find.text(sentence), findsOneWidget);
      expect(_hasFocus(screen, box), isTrue);
      expect(_typedIn(screen, _nextBox), _next);
      screen.api.reply('POST', _route, null);
      await screen.tap(_button);
      expect(find.text(sentence), findsNothing);
      expect(screen.api.sent('POST', _route), hasLength(2));
    });
  }

  testScreen('what was said about a box goes once it is typed into', (screen) async {
    _refuse(screen, 'currentPassword', 'INVALID_PASSWORD');
    await screen.signIn(AccountFamily.client);
    await screen.show(const PasswordPage());
    await _fill(screen);
    await screen.tap(_button);
    expect(find.text('The current password is not correct.'), findsOneWidget);
    await screen.type(_nextBox, 'Quartz-Meadow-9083');
    await screen.pass();
    expect(find.text('The current password is not correct.'), findsOneWidget);
    await screen.type(_currentBox, 'Orchard-Lantern-8842');
    await screen.pass();
    expect(find.text('The current password is not correct.'), findsNothing);
  });

  testScreen('two passwords that were made the same are not called different any more', (screen) async {
    await screen.signIn(AccountFamily.client);
    await screen.show(const PasswordPage());
    await _fill(screen, again: 'Quartz-Meadow-9083');
    await screen.tester.showKeyboard(_againBox);
    await screen.tester.testTextInput.receiveAction(TextInputAction.done);
    await screen.pass();
    expect(find.text('The two passwords do not match.'), findsOneWidget);
    // The first of them was the wrong one.
    await screen.type(_nextBox, 'Quartz-Meadow-9083');
    await screen.pass();
    expect(find.text('The two passwords do not match.'), findsNothing);
  });

  testScreen(
    'a refusal leaves the room over the keyboard to the box, and is back after it',
    (screen) async {
      screen.api.problem('POST', _route, 429, 'RATE_LIMITED', headers: {'retry-after': '540'});
      await screen.signIn(AccountFamily.client);
      await screen.show(const PasswordPage());
      await _fill(screen);
      await screen.tap(_button);
      final refusal = find.textContaining('Too many attempts.');
      expect(refusal, findsOneWidget);
      screen.tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await screen.tester.showKeyboard(_currentBox);
      await screen.pass();
      expect(refusal, findsNothing);
      final box = screen.tester.getRect(_currentBox);
      expect(box.top, greaterThan(100));
      expect(box.bottom, lessThan(screen.tester.getRect(_button).top));
      screen.tester.view.viewInsets = FakeViewPadding.zero;
      await screen.pass();
      expect(refusal, findsOneWidget);
    },
    size: smallPhone,
    text: 2,
  );

  testScreen('a refusal of the whole form stands above the button, and what was typed stays', (screen) async {
    screen.api.on('POST', _route, (_) => FakeReply.unreachable());
    await screen.signIn(AccountFamily.client);
    await screen.show(const PasswordPage());
    await _fill(screen);
    await screen.tap(_button);
    expect(find.text('Could not reach the server. Check your connection and try again.'), findsOneWidget);
    expect(_typedIn(screen, _currentBox), _current);
    expect(_hasFocus(screen, _againBox), isFalse);
  });

  testScreen('is busy while it sends, and sends once', (screen) async {
    final answer = Completer<FakeReply>();
    screen.api.on('POST', _route, (_) => answer.future);
    await screen.signIn(AccountFamily.client);
    await screen.show(const PasswordPage());
    await _fill(screen);
    await screen.tap(_button);
    expect(screen.tester.widget<AppButton>(_button).busy, isTrue);
    await screen.tap(_button);
    await screen.tester.showKeyboard(_againBox);
    await screen.tester.testTextInput.receiveAction(TextInputAction.done);
    await screen.pass();
    expect(screen.api.sent('POST', _route), hasLength(1));
    answer.complete(FakeReply(204, null));
    await screen.pass();
    expect(screen.tester.widget<AppButton>(_button).busy, isFalse);
  });

  testScreen('an account without a password is led to the email that sets one', (screen) async {
    await screen.signIn(AccountFamily.store, account: {'hasPassword': false});
    await screen.show(const PasswordPage());
    expect(find.byType(AppField), findsNothing);
    expect(find.text('You sign in with email links'), findsOneWidget);
    await screen.tap(find.text('Create a password'));
    expect(screen.routes.visited, [const AppDestination.forgotPassword()]);
  });

  testScreen('an account that turns out to have none is shown how to get one', (screen) async {
    screen.api.problem('POST', _route, 409, 'CONFLICT');
    await screen.signIn(AccountFamily.client);
    await screen.show(const PasswordPage());
    await _fill(screen);
    final account = contractRoute('GET', '/client/auth/me').example! as Map<String, dynamic>;
    screen.api.reply('GET', '/client/auth/me', {...account, 'hasPassword': false});
    await screen.tap(_button);
    expect(find.text('You sign in with email links'), findsOneWidget);
    expect(find.byType(AppField), findsNothing);
  });
}
