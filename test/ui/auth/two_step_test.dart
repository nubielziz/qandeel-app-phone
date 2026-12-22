import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/code_boxes.dart';
import 'package:imei_hub/app/ui/parts/keypad.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/auth/presentation/new_password_page.dart';
import 'package:imei_hub/features/auth/presentation/two_step_page.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'auth_up_support.dart';

const _codeRoute = '/client/auth/2fa';
const _passwordRoute = '/client/auth/password/change';

/// The session the last step opens, and its account.
FakeReply _opened(Object? body) => FakeReply(body == null ? 204 : 200, body, {'x-csrf-token': 'csrf-1'});

void _readsAccount(LiveScreen screen) => screen.api.example('GET', '/store/v1/me');

Future<void> _press(LiveScreen screen, String digits) async {
  for (final digit in digits.split('')) {
    await screen.tester.tap(find.descendant(of: find.byType(Keypad), matching: find.text(digit)));
    await screen.tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(loadAppFont);

  group('the code', () {
    screenPictures('auth_up_two_step', prepare: (screen) => waitFor(screen, SignInStep.code), page: TwoStepPage.new);

    screenPictures(
      'auth_up_two_step_wrong',
      prepare: (screen) async {
        await waitFor(screen, SignInStep.code);
        screen.api.problem('POST', _codeRoute, 422, 'VALIDATION_FAILED', errors: [(field: 'code', code: 'invalid')]);
      },
      page: TwoStepPage.new,
      after: (screen) async {
        await _press(screen, '482913');
        await screen.tester.tap(find.text('Verify and sign in'));
      },
    );

    screenPictures(
      'auth_up_two_step_refused',
      prepare: (screen) async {
        await waitFor(screen, SignInStep.code);
        screen.api.problem('POST', _codeRoute, 429, 'RATE_LIMITED', headers: {'retry-after': '600'});
      },
      page: TwoStepPage.new,
      after: (screen) async {
        await _press(screen, '482913');
        await screen.tester.tap(find.text('Verify and sign in'));
      },
    );

    final button = find.widgetWithText(AppButton, 'Verify and sign in');
    bool off(LiveScreen screen) => screen.tester.widget<AppButton>(button).onTap == null;
    String code(LiveScreen screen) => screen.tester.widget<CodeBoxes>(find.byType(CodeBoxes)).code;

    Future<void> open(LiveScreen screen) async {
      await waitFor(screen, SignInStep.code);
      await screen.show(const TwoStepPage());
    }

    testScreen('is typed on a hardware keyboard as well', (screen) async {
      await open(screen);
      for (final key in [LogicalKeyboardKey.digit4, LogicalKeyboardKey.digit8, LogicalKeyboardKey.backspace]) {
        await screen.tester.sendKeyEvent(key);
      }
      await screen.pass();
      expect(code(screen), '4');
    });

    testScreen('takes six digits, sends them once and opens the session', (screen) async {
      await open(screen);
      final answer = Completer<FakeReply>();
      screen.api.on('POST', _codeRoute, (_) => answer.future);
      _readsAccount(screen);
      await _press(screen, '48291');
      expect(off(screen), isTrue);
      await screen.tap(find.bySemanticsLabel('Delete'));
      await _press(screen, '137');
      expect(code(screen), '482913', reason: 'a full code takes no more digits');
      expect(off(screen), isFalse);

      await screen.tap(button);
      await screen.tester.tap(button, warnIfMissed: false);
      await screen.tap(find.bySemanticsLabel('Delete'));
      expect(code(screen), '482913', reason: 'a code on its way stays as it is');
      await screen.tester.runAsync(() => screen.app.storeSession(AccountFamily.store));
      answer.complete(_opened(null));
      await screen.pass();
      expect(screen.api.sent('POST', _codeRoute).single.body, {'code': '482913'});
      expect(sessionOf(screen), isA<SignedIn>());
    });

    testScreen('takes a code from the clipboard, and nothing else from it', (screen) async {
      await open(screen);
      var clipboard = 'see you at 10:41';
      screen.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.getData' ? {'text': clipboard} : null,
      );
      await _press(screen, '48');
      await screen.tap(find.text('Paste the code'));
      expect(code(screen), '48');
      clipboard = ' 482 913 ';
      await screen.tap(find.text('Paste the code'));
      expect(code(screen), '482913');
      expect(off(screen), isFalse);
    });

    testScreen('empties the boxes after a wrong code until it is typed again', (screen) async {
      await open(screen);
      const sentence = 'That code is not correct. Try the newest code.';
      screen.api.problem('POST', _codeRoute, 422, 'VALIDATION_FAILED', errors: [(field: 'code', code: 'invalid')]);
      await _press(screen, '111111');
      await screen.tap(button);
      expect(find.text(sentence), findsOneWidget);
      expect(code(screen), isEmpty);
      expect(off(screen), isTrue);
      await _press(screen, '4');
      await screen.pass();
      expect(find.text(sentence), findsNothing);

      int attempt() => screen.tester.widget<CodeBoxes>(find.byType(CodeBoxes)).attempt;
      final before = attempt();
      await _press(screen, '11111');
      await screen.tap(button);
      expect(find.text(sentence), findsOneWidget);
      expect(attempt(), before + 1, reason: 'the boxes shake again');
      expect(sessionOf(screen), isA<SignInPending>());
    });

    testScreen('keeps a code that could not be sent for another try', (screen) async {
      await open(screen);
      screen.api.on('POST', _codeRoute, (_) => FakeReply.unreachable());
      await _press(screen, '482913');
      await screen.tap(button);
      expect(find.textContaining('Could not reach the server'), findsOneWidget);
      expect(code(screen), '482913');

      screen.api.on('POST', _codeRoute, (_) async {
        await screen.app.storeSession(AccountFamily.store);
        return _opened(null);
      });
      _readsAccount(screen);
      await screen.tap(button);
      await screen.pass();
      expect(find.textContaining('Could not reach the server'), findsNothing);
      expect(sessionOf(screen), isA<SignedIn>());
    });

    testScreen('back gives the sign-in up, by the arrow and by the phone, and says that it is on its way', (
      screen,
    ) async {
      await open(screen);
      final told = Completer<FakeReply>();
      screen.api.on('POST', '/client/auth/logout', (_) => told.future);
      expect(await screen.tester.binding.handlePopRoute(), isTrue);
      await screen.pass();
      expect(find.byType(TwoStepPage), findsOneWidget, reason: 'the app closes it, when the session has ended');
      expect(find.byType(OrbitSpinner), findsOneWidget);
      await screen.tap(find.bySemanticsLabel('Back'));
      await screen.tester.tap(find.text('4'), warnIfMissed: false);
      await screen.pass();
      expect(code(screen), isEmpty);
      told.complete(FakeReply(204, null));
      await screen.pass();
      expect(screen.api.sent('POST', '/client/auth/logout'), hasLength(1));
      expect(sessionOf(screen), isA<SignedOut>());
    });

    testScreen('a phone on its side shows the boxes beside the keys, and why nothing was sent', (screen) async {
      await open(screen);
      screen.api.on('POST', _codeRoute, (_) => FakeReply.unreachable());
      await _press(screen, '482913');
      await screen.tester.tap(button);
      await screen.pass();
      for (final part in [
        find.byType(CodeBoxes),
        find.byType(Keypad),
        find.textContaining('Could not reach the server'),
      ]) {
        final place = screen.tester.getRect(part);
        expect(place.top, greaterThan(screen.tester.getBottomLeft(find.byType(TopBar)).dy), reason: '$part');
        expect(place.bottom, lessThan(412), reason: '$part');
      }
      expect(code(screen), '482913');
    }, size: const Size(915, 412));
  });

  group('the new password', () {
    screenPictures(
      'auth_up_new_password',
      prepare: (screen) => waitFor(screen, SignInStep.newPassword),
      page: NewPasswordPage.new,
    );
    screenPictures(
      'auth_up_new_password_wrong',
      prepare: (screen) => waitFor(screen, SignInStep.newPassword),
      page: NewPasswordPage.new,
      after: (screen) async {
        await screen.type(box('New password'), 'aaaaaaaaaaaa');
        await screen.type(box('Confirm new password'), 'aaaaaaaaaaa');
        await screen.tap(find.text('Save and continue'));
      },
    );

    const password = 'Orchard-Lantern-8841';
    final button = find.widgetWithText(AppButton, 'Save and continue');

    Future<void> open(LiveScreen screen) async {
      await waitFor(screen, SignInStep.newPassword);
      await screen.show(const NewPasswordPage());
    }

    testScreen('is sent once, and the session goes on to the step the answer names', (screen) async {
      await open(screen);
      screen.api.reply('POST', _passwordRoute, {'next': 'totp'});
      await screen.type(box('New password'), password);
      await screen.tester.testTextInput.receiveAction(TextInputAction.next);
      await screen.pass();
      expect(hasFocus(screen, 'Confirm new password'), isTrue);
      await screen.type(box('Confirm new password'), password);
      await screen.tester.testTextInput.receiveAction(TextInputAction.done);
      await screen.tester.tap(button);
      await screen.pass();
      expect(screen.api.sent('POST', _passwordRoute).single.body, {'password': password});
      expect(sessionOf(screen), isA<SignInPending>().having((state) => state.step, 'step', SignInStep.code));
    });

    testScreen('has to be typed twice alike', (screen) async {
      await open(screen);
      await screen.type(box('New password'), password);
      await screen.type(box('Confirm new password'), 'Orchard-Lantern');
      await screen.tap(button);
      expect(find.text('The two passwords do not match.'), findsOneWidget);
      expect(hasFocus(screen, 'Confirm new password'), isTrue);
      expect(screen.api.sent('POST', _passwordRoute), isEmpty);

      // The first box can be the one with the mistake.
      await screen.type(box('New password'), 'Orchard-Lantern');
      await screen.pass();
      expect(find.text('The two passwords do not match.'), findsNothing);
    });

    testScreen('that the server finds weak says so under its box', (screen) async {
      await open(screen);
      screen.api.problem(
        'POST',
        _passwordRoute,
        422,
        'WEAK_PASSWORD',
        errors: [(field: 'password', code: 'WEAK_PASSWORD')],
      );
      await screen.type(box('New password'), password);
      await screen.type(box('Confirm new password'), password);
      await screen.tap(button);
      await screen.pass();
      expect(find.textContaining('no common words'), findsOneWidget);
      expect(hasFocus(screen, 'New password'), isTrue);
    });

    testScreen('back gives the sign-in up', (screen) async {
      await open(screen);
      screen.api.reply('POST', '/client/auth/logout', null);
      await screen.tap(find.bySemanticsLabel('Back'));
      expect(sessionOf(screen), isA<SignedOut>());
    });
  });
}
