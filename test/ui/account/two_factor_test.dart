import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/account/application/security_controllers.dart';
import 'package:imei_hub/features/account/presentation/two_factor_page.dart';
import 'package:imei_hub/features/account/presentation/two_factor_qr.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../common/on_its_side.dart';
import '../support/live.dart';
import '../support/pump.dart';
import '../support/spoken.dart';
import 'account_pages.dart';

const _setUp = '/store/v1/me/2fa/setup';
const _enable = '/store/v1/me/2fa/enable';
const _disable = '/store/v1/me/2fa/disable';
const _secret = 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP';
const _refused = 'That code is not correct. Try the newest code.';
const _changes = 'The code changes every 30 seconds.';
const _isOn = 'Two-step verification is on';

Map<String, Object?> _setUpAnswer({String secret = _secret, String picture = qrSvg, String? address}) => {
  ...contractRoute('POST', _setUp).example! as Map<String, dynamic>,
  'secret': secret,
  'qrSvg': picture,
  'otpauthUrl': ?address,
};

Future<void> _off(LiveScreen screen) async {
  screen.api.reply('POST', _setUp, _setUpAnswer());
  await screen.signIn(AccountFamily.store, account: {'twofaEnabled': false});
}

Future<void> _on(LiveScreen screen) => screen.signIn(AccountFamily.store, account: {'twofaEnabled': true});

/// The page over another one, so that it can go back.
Future<void> _openOver(LiveScreen screen) async {
  await screen.show(const PageBefore(TwoFactorPage()));
  await screen.tap(find.text('Security'));
  await screen.settle();
}

final _field = find.byType(EditableText);

AppButton _button(WidgetTester tester, String label) => tester.widget<AppButton>(find.widgetWithText(AppButton, label));

String _typed(WidgetTester tester) => tester.widget<EditableText>(_field).controller.text;

void main() {
  setUpAll(loadAppFont);

  screenPictures('two_step_setup', prepare: _off, page: TwoFactorPage.new, height: 1010);

  screenPictures(
    'two_step_setup_loading',
    prepare: (screen) async {
      screen.api.on('POST', _setUp, (_) => Completer<FakeReply>().future);
      await screen.signIn(AccountFamily.store, account: {'twofaEnabled': false});
    },
    page: TwoFactorPage.new,
    height: 1010,
  );

  screenPictures(
    'two_step_setup_refused',
    prepare: (screen) async {
      await _off(screen);
      screen.api.problem('POST', _enable, 422, 'VALIDATION_FAILED', errors: [(field: 'code', code: 'invalid')]);
    },
    page: TwoFactorPage.new,
    after: (screen) async {
      await screen.type(_field, '123456');
      await screen.tap(find.text('Turn on'));
    },
    height: 1010,
  );

  screenPictures('two_step_on', prepare: _on, page: TwoFactorPage.new);

  screenPictures(
    'two_step_not_possible',
    prepare: (screen) => screen.signIn(AccountFamily.store, account: {'twofaEnabled': false, 'hasPassword': false}),
    page: TwoFactorPage.new,
  );

  screenPictures(
    'two_step_setup_failed',
    prepare: (screen) async {
      screen.api.on('POST', _setUp, (_) => FakeReply.unreachable());
      await screen.signIn(AccountFamily.store, account: {'twofaEnabled': false});
    },
    page: TwoFactorPage.new,
  );

  group('set-up', () {
    testScreen('shows the secret in groups, copies it as a secret and forgets it with the page', (screen) async {
      await _off(screen);
      await _openOver(screen);
      expect(find.text('JBSW Y3DP\nEHPK 3PXP\nJBSW Y3DP\nEHPK 3PXP'), findsOneWidget);
      expect(find.byType(QrPicture), findsOneWidget);

      expect(spoken('Copy'), findsNothing);
      await screen.tap(find.text('Copy'));
      expect(screen.phone.secrets, [_secret]);
      expect(find.text('Copied'), findsOneWidget);
      expect(spoken('Copied'), findsOne);

      Navigator.pop(screen.tester.element(find.byType(TwoFactorPage)));
      await screen.settle();
      expect(find.byType(TwoFactorPage), findsNothing);
      expect(screen.container.read(twoFactorProvider).setup, isNull);
      expect(screen.api.sent('POST', _setUp), hasLength(1));
    });

    testScreen('opens the authenticator app with the address of the API, and says when there is none', (screen) async {
      await _off(screen);
      await screen.show(const TwoFactorPage());
      await screen.tap(find.text('Open in authenticator app'));
      expect(screen.app.launcher.outside.single.toString(), _setUpAnswer()['otpauthUrl']);

      screen.app.launcher.succeeds = false;
      await screen.tap(find.text('Open in authenticator app'));
      expect(find.text('No authenticator app was found on this phone.'), findsOneWidget);
    });

    testScreen('offers no button for an address that is not one of an authenticator app', (screen) async {
      screen.api.reply('POST', _setUp, _setUpAnswer(address: 'https://evil.example/totp'));
      await screen.signIn(AccountFamily.store, account: {'twofaEnabled': false});
      await screen.show(const TwoFactorPage());
      expect(find.text('Open in authenticator app'), findsNothing);
      expect(find.text('Copy'), findsOneWidget);
    });

    testScreen('shows only the key when the picture cannot be read', (screen) async {
      screen.api.reply('POST', _setUp, _setUpAnswer(picture: '<svg viewBox="0 0 29 29"></svg>'));
      await screen.signIn(AccountFamily.store, account: {'twofaEnabled': false});
      await screen.show(const TwoFactorPage());
      expect(find.byType(QrPicture), findsNothing);
      expect(find.text('Type this key into the app'), findsOneWidget);
    });

    testScreen('turns it on with the whole code, once, and shows that it is on', (screen) async {
      await _off(screen);
      final answer = Completer<FakeReply>();
      screen.api.on('POST', _enable, (_) => answer.future);
      await screen.show(const TwoFactorPage());
      expect(_button(screen.tester, 'Turn on').onTap, isNull);

      // Arabic digits and the space of an authenticator app.
      await screen.type(_field, '١٢٣ 45');
      expect(_typed(screen.tester), '12345');
      expect(_button(screen.tester, 'Turn on').onTap, isNull);
      await screen.type(_field, '123456');
      await screen.tap(find.text('Turn on'));
      expect(_button(screen.tester, 'Turn on').busy, isTrue);
      await screen.tester.testTextInput.receiveAction(TextInputAction.done);
      await screen.pass();
      expect(screen.api.sent('POST', _enable).single.body, {'code': '123456'});

      accountIs(screen, {'twofaEnabled': true});
      answer.complete(FakeReply(204, null));
      await screen.settle();
      expect(find.text(_isOn), findsOneWidget);
      expect(find.text('Turn on'), findsNothing);
      expect(_typed(screen.tester), isEmpty);
      expect(screen.container.read(accountProvider)?.twoFactorEnabled, isTrue);
      expect(screen.container.read(twoFactorProvider).setup, isNull);
    });

    testScreen('sends the code with the key of the keyboard', (screen) async {
      await _off(screen);
      screen.api.reply('POST', _enable, null);
      await screen.show(const TwoFactorPage());
      await screen.type(_field, '12345');
      await screen.tester.testTextInput.receiveAction(TextInputAction.done);
      await screen.pass();
      expect(screen.api.sent('POST', _enable), isEmpty);

      accountIs(screen, {'twofaEnabled': true});
      await screen.type(_field, '123456');
      await screen.tester.testTextInput.receiveAction(TextInputAction.done);
      await screen.settle();
      expect(screen.api.sent('POST', _enable), hasLength(1));
      expect(find.text(_isOn), findsOneWidget);
    });

    testScreen('a refused code is taken out and its sentence stays until the next digit', (screen) async {
      await _off(screen);
      screen.api.problem('POST', _enable, 422, 'VALIDATION_FAILED', errors: [(field: 'code', code: 'invalid')]);
      await screen.show(const TwoFactorPage());
      for (var attempt = 1; attempt <= 2; attempt++) {
        await screen.type(_field, '12345$attempt');
        await screen.pass();
        expect(find.text(_refused), findsNothing);
        await screen.tap(find.text('Turn on'));
        await screen.pass();
        expect(find.text(_refused), findsOneWidget);
        expect(_typed(screen.tester), isEmpty);
        expect(screen.tester.widget<EditableText>(_field).focusNode.hasFocus, isTrue);
      }
      expect(find.text('Copy'), findsOneWidget, reason: 'the same secret still counts');
      await screen.type(_field, '1');
      await screen.pass();
      expect(find.text(_refused), findsNothing);
      expect(find.text(_changes), findsOneWidget);
    });

    testScreen('keeps the code when the API could not be reached', (screen) async {
      await _off(screen);
      screen.api.on('POST', _enable, (_) => FakeReply.unreachable());
      await screen.show(const TwoFactorPage());
      await screen.type(_field, '123456');
      await screen.tap(find.text('Turn on'));
      await screen.settle();
      expect(find.text('Could not reach the server. Check your connection and try again.'), findsOneWidget);
      expect(_typed(screen.tester), '123456');
      expect(_button(screen.tester, 'Turn on').onTap, isNotNull);
    });

    testScreen('asks again after the secret could not be read', (screen) async {
      screen.api.on('POST', _setUp, (_) => FakeReply.unreachable());
      await screen.signIn(AccountFamily.store, account: {'twofaEnabled': false});
      await screen.show(const TwoFactorPage());
      expect(find.text('Turn on'), findsNothing);
      screen.api.reply('POST', _setUp, _setUpAnswer());
      await screen.tap(find.text('Try again'));
      await screen.settle();
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Turn on'), findsOneWidget);
    });

    testScreen('says that the address must be confirmed first', (screen) async {
      screen.api.problem('POST', _setUp, 409, 'CONFLICT');
      await screen.signIn(AccountFamily.store, account: {'twofaEnabled': false, 'emailVerifiedAt': null});
      accountIs(screen, {'twofaEnabled': false, 'emailVerifiedAt': null});
      await _openOver(screen);
      expect(find.text('Confirm your email address first, then turn it on here.'), findsOneWidget);
      expect(find.text('Turn on'), findsNothing);
      await screen.tap(find.text('Go back'));
      expect(find.byType(TwoFactorPage), findsNothing);
    });

    for (final (name, blocked) in [
      ('the address is confirmed', {'twofaEnabled': false, 'emailVerifiedAt': null}),
      ('there is a password', {'twofaEnabled': false, 'hasPassword': false}),
    ]) {
      testScreen('goes on by itself once $name', (screen) async {
        await screen.signIn(AccountFamily.store, account: blocked);
        if (blocked.containsKey('emailVerifiedAt')) {
          screen.api.problem('POST', _setUp, 409, 'CONFLICT');
          accountIs(screen, blocked);
        }
        await screen.show(const TwoFactorPage());
        expect(find.text('Not possible yet'), findsOneWidget);

        screen.api.reply('POST', _setUp, _setUpAnswer());
        accountIs(screen, {'twofaEnabled': false});
        await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).reloadAccount);
        await screen.settle();
        expect(find.text('Not possible yet'), findsNothing);
        expect(find.text('Copy'), findsOneWidget);
      });
    }

    testScreen('keeps the secret on screen when the account is read again', (screen) async {
      screen.api.reply('POST', _setUp, _setUpAnswer());
      await screen.signIn(AccountFamily.store, account: {'twofaEnabled': false, 'emailVerifiedAt': null});
      await screen.show(const TwoFactorPage());
      accountIs(screen, {'twofaEnabled': false});
      await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).reloadAccount);
      await screen.settle();
      expect(screen.container.read(accountProvider)?.isEmailVerified, isTrue);
      expect(screen.api.sent('POST', _setUp), hasLength(1), reason: 'a new one would end the one in the app');
    });

    testScreen('shows that it is on when another device was faster', (screen) async {
      screen.api.problem('POST', _setUp, 409, 'TWOFA_ALREADY_ENABLED');
      await screen.signIn(AccountFamily.store, account: {'twofaEnabled': false});
      accountIs(screen, {'twofaEnabled': true});
      await screen.show(const TwoFactorPage());
      expect(find.text(_isOn), findsOneWidget);
      expect(find.text('Turn off'), findsOneWidget);
    });

    testScreen('works for a merchant', (screen) async {
      screen.api
        ..reply('POST', '/client/security/2fa/setup', _setUpAnswer())
        ..reply('POST', '/client/security/2fa/enable', null);
      await screen.signIn(AccountFamily.client, account: {'twofaEnabled': false});
      await screen.show(const TwoFactorPage());
      accountIs(screen, {'twofaEnabled': true}, family: AccountFamily.client);
      await screen.type(_field, '123456');
      await screen.tap(find.text('Turn on'));
      await screen.settle();
      expect(find.text(_isOn), findsOneWidget);
    });

    testScreen('shows nothing of the account after a sign-out', (screen) async {
      await _off(screen);
      await screen.show(const TwoFactorPage());
      screen.api.reply('POST', '/client/auth/logout', null);
      await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
      await screen.settle();
      expect(find.byType(QrPicture), findsNothing);
      expect(find.textContaining('JBSW'), findsNothing);
      expect(screen.container.read(twoFactorProvider).setup, isNull);
    });
  });

  group('on', () {
    testScreen('turns it off with a code and goes back with the news', (screen) async {
      await _on(screen);
      screen.api.reply('POST', _disable, null);
      accountIs(screen, {'twofaEnabled': false});
      await _openOver(screen);
      expect(screen.api.sent('POST', _setUp), isEmpty);
      await screen.type(_field, '654321');
      await screen.tap(find.text('Turn off'));
      await screen.settle();
      expect(screen.api.sent('POST', _disable).single.body, {'code': '654321'});
      expect(find.byType(TwoFactorPage), findsNothing);
      expect(find.text('Two-step verification is off'), findsOneWidget);
      expect(screen.api.sent('POST', _setUp), isEmpty, reason: 'no new secret for a page that leaves');
    });

    testScreen('leaves from under another page without closing that one', (screen) async {
      await _on(screen);
      final answer = Completer<FakeReply>();
      screen.api.on('POST', _disable, (_) => answer.future);
      accountIs(screen, {'twofaEnabled': false});
      await _openOver(screen);
      await screen.type(_field, '654321');
      await screen.tap(find.text('Turn off'));
      await screen.cover();
      answer.complete(FakeReply(204, null));
      await screen.settle();
      expect(screen.coveringPage, findsOneWidget);

      await screen.back();
      expect(find.byType(TwoFactorPage), findsNothing);
      expect(find.text('Security'), findsOneWidget);
    });

    testScreen('keeps it on after a wrong code', (screen) async {
      await _on(screen);
      screen.api.problem('POST', _disable, 422, 'VALIDATION_FAILED', errors: [(field: 'code', code: 'invalid')]);
      await screen.show(const TwoFactorPage());
      await screen.type(_field, '654321');
      await screen.tap(find.text('Turn off'));
      await screen.settle();
      expect(find.text(_refused), findsOneWidget);
      expect(find.text(_isOn), findsOneWidget);
    });

    testScreen('goes back when another device turned it off', (screen) async {
      await _on(screen);
      screen.api.problem('POST', _disable, 409, 'TWOFA_NOT_ENABLED');
      accountIs(screen, {'twofaEnabled': false});
      await _openOver(screen);
      await screen.type(_field, '654321');
      await screen.tap(find.text('Turn off'));
      await screen.settle();
      expect(find.byType(TwoFactorPage), findsNothing);
      expect(screen.api.sent('POST', _setUp), isEmpty);
    });
  });

  testScreen('a pasted code takes the place of the old one, and digits come and go at the end', (screen) async {
    await _on(screen);
    await screen.show(const TwoFactorPage());
    await screen.type(_field, '111111');
    await screen.type(_field, '111111222222');
    expect(_typed(screen.tester), '222222');
    await screen.type(_field, '2222223');
    expect(_typed(screen.tester), '222222');
    final controller = screen.tester.widget<EditableText>(_field).controller
      ..selection = const TextSelection(baseOffset: 0, extentOffset: 3);
    expect(controller.selection, const TextSelection.collapsed(offset: 6));
  });

  testScreen('a long press offers to paste a code', (screen) async {
    screen.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => switch (call.method) {
        'Clipboard.getData' => {'text': 'Your code is 123 456'},
        'Clipboard.hasStrings' => {'value': true},
        _ => null,
      },
    );
    await _on(screen);
    await screen.show(const TwoFactorPage());
    await screen.tester.longPress(_field);
    await screen.pass();
    await screen.tap(find.text('Paste'));
    expect(_typed(screen.tester), '123456');
    expect(_button(screen.tester, 'Turn off').onTap, isNotNull);
  });

  testScreen('a screen reader hears one field with its name and what is wrong with it', (screen) async {
    final semantics = screen.tester.ensureSemantics();
    await _on(screen);
    screen.api.problem('POST', _disable, 422, 'VALIDATION_FAILED', errors: [(field: 'code', code: 'invalid')]);
    await screen.show(const TwoFactorPage());
    await screen.type(_field, '654321');
    expect(screen.tester.getSemantics(_field), isSemantics(label: '6-digit code', value: '654321', isTextField: true));
    await screen.tap(find.text('Turn off'));
    await screen.settle();
    expect(screen.tester.getSemantics(_field), isSemantics(label: '6-digit code, $_refused', isTextField: true));
    semantics.dispose();
  });

  for (final (text, lowest) in [(1.0, find.text(_changes)), (2.0, find.byType(TextField))]) {
    testScreen('the code stays in sight over the keyboard of a small phone, text $text', size: smallPhone, text: text, (
      screen,
    ) async {
      await _off(screen);
      await screen.show(const TwoFactorPage());
      await screen.tester.ensureVisible(_field);
      screen.tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await screen.tester.showKeyboard(_field);
      await screen.settle();
      final button = screen.tester.getRect(find.widgetWithText(AppButton, 'Turn on'));
      expect(button.bottom, lessThanOrEqualTo(smallPhone.height - 280));
      expect(screen.tester.getRect(lowest).bottom, lessThan(button.top));
      expect(
        screen.tester.getRect(_field).top,
        greaterThan(screen.tester.getRect(find.text('Two-step verification')).bottom),
      );
    });
  }

  for (final (size, keyboard) in onItsSide) {
    testScreen('the code and why it was refused stay in sight on a phone ${size.width.toInt()} wide', size: size, (
      screen,
    ) async {
      await _off(screen);
      screen.api.problem('POST', _enable, 422, 'VALIDATION_FAILED', errors: [(field: 'code', code: 'invalid')]);
      await showOnItsSide(screen, const TwoFactorPage());
      await screen.tap(_field);
      await moveKeyboard(screen, keyboard);
      expectInSight(screen.tester, find.byType(TextField));

      await screen.type(_field, '123456');
      await screen.tester.testTextInput.receiveAction(TextInputAction.done);
      await screen.settle();
      expectInSight(screen.tester, find.byType(TextField));
      expectInSight(screen.tester, find.text(_refused));
    });
  }

  group('QR picture', () {
    test('is read from the format of the API', () => expect(QrCode.read(qrSvg), isNotNull));

    for (final (name, svg) in [
      ('nothing', ''),
      ('no shapes', '<svg viewBox="0 0 29 29"></svg>'),
      ('no size', '<svg><path stroke="#000" d="M4 4.5h7"/></svg>'),
      ('an unknown element', '<svg viewBox="0 0 29 29"><path stroke="#000" d="M4 4.5h7"/><rect width="4"/></svg>'),
      ('a moved shape', '<svg viewBox="0 0 29 29"><path transform="scale(2)" stroke="#000" d="M4 4.5h7"/></svg>'),
      ('a broken path', '<svg viewBox="0 0 29 29"><path stroke="#000" d="M4 4.5h7m"/></svg>'),
    ]) {
      test('is left out for $name', () => expect(QrCode.read(svg), isNull));
    }
  });
}
