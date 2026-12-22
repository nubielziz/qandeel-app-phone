import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/core/antibot/turnstile_check.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/presentation/link_request_page.dart';
import 'package:imei_hub/features/auth/presentation/link_sent_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';

const _signIn = '/client/auth/sign-in';
const _code = '/client/auth/2fa';
const _signInLink = '/store/v1/auth/magic-link';
const _passwordLink = '/client/auth/password/forgot';
const _address = 'ops@zainmobilehub.example';
const _password = 'Orchard-Lantern-8841';
const _link = 'https://shop.example/en/sign-in?token=abc123';

const _wrongCredentials = 'The email or password is incorrect.';
const _required = 'This field is required.';
const _noLink = 'This is not a link from our emails. Copy the whole link and try again.';

Future<void> _nothing(LiveScreen screen) async {}

Map<String, Object?> _answer(String next) => {
  ...contractRoute('POST', _signIn).example! as Map<String, dynamic>,
  'next': next,
};

/// The answer of a sign-in that worked, which brings the cookies of its session.
Future<FakeReply> _opened(LiveScreen screen, String next) async {
  await screen.app.storeSession(AccountFamily.store);
  return FakeReply(200, _answer(next), const {'x-csrf-token': 'csrf-1'});
}

Finder _field(String label) => find.descendant(
  of: find.byWidgetPredicate((widget) => widget is AppField && widget.label == label),
  matching: find.byType(TextField),
);

final Finder _emailBox = _field('Email address');
final Finder _passwordBox = _field('Password');

Finder _button(String label) => find.widgetWithText(AppButton, label);

String _typed(LiveScreen screen, Finder field) => screen.tester.widget<TextField>(field).controller!.text;

bool _focused(LiveScreen screen, Finder field) => screen.tester.widget<TextField>(field).focusNode!.hasFocus;

String? _errorOf(LiveScreen screen, String label) => screen.tester
    .widget<AppField>(find.byWidgetPredicate((widget) => widget is AppField && widget.label == label))
    .error;

Future<void> _fill(LiveScreen screen, {String email = _address, String password = _password}) async {
  await screen.type(_emailBox, email);
  await screen.type(_passwordBox, password);
}

/// What the phone was asked to do, and what lies in its clipboard.
final class _Phone {
  _Phone(LiveScreen screen, {this.copied}) {
    final messenger = screen.tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method != 'Clipboard.getData') return null;
        read++;
        final text = copied;
        if (gate case final gate?) await gate;
        return text == null ? null : {'text': text};
      });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
  }

  String? copied;
  int read = 0;

  /// While it is open the clipboard has not answered yet.
  Future<void>? gate;
}

/// The app's root as far as these pages know it: it says why a session ended.
class _Root extends ConsumerWidget {
  const _Root();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(sessionControllerProvider, (_, session) {
      if (session case SignedOut(:final endedBy?)) NoticeHost.of(context).problem(failureText(endedBy));
    });
    return const SignInPage();
  }
}

void main() {
  setUpAll(loadAppFont);

  screenPictures('auth_in_sign_in', prepare: _nothing, page: SignInPage.new);

  screenPictures(
    'auth_in_sign_in_wrong',
    prepare: (screen) async => screen.api.problem('POST', _signIn, 401, 'UNAUTHORIZED'),
    page: () => const SignInPage(email: _address),
    after: (screen) async {
      await screen.type(_passwordBox, _password);
      await screen.tap(_button('Sign in'));
    },
  );

  screenPictures(
    'auth_in_sign_in_refused',
    prepare: (screen) async =>
        screen.api.problem('POST', _signIn, 429, 'RATE_LIMITED', headers: const {'retry-after': '40'}),
    page: () => const SignInPage(email: _address),
    after: (screen) async {
      await screen.type(_passwordBox, _password);
      await screen.tap(_button('Sign in'));
    },
  );

  screenPictures(
    'auth_in_ask_sign_in',
    prepare: _nothing,
    page: () => const LinkRequestPage.signIn(email: _address),
  );
  screenPictures('auth_in_ask_password', prepare: _nothing, page: LinkRequestPage.password);

  for (final (kind, name) in [
    (LinkKind.signIn, 'sign_in'),
    (LinkKind.password, 'password'),
    (LinkKind.signUp, 'sign_up'),
  ]) {
    screenPictures(
      'auth_in_sent_$name',
      prepare: _nothing,
      page: () => LinkSentPage(kind: kind, email: _address),
    );
  }

  screenPictures(
    'auth_in_paste',
    prepare: (screen) async => _Phone(screen),
    page: () => const LinkSentPage(kind: LinkKind.signIn, email: _address),
    after: (screen) async {
      await screen.tap(_button('Paste the link'));
      await screen.type(_field('Link from the email'), 'https://shop.example/en/help');
      await screen.tap(_button('Open the link'));
    },
  );

  group('signing in', () {
    testScreen('sends the address and the password once, and opens nothing itself', (screen) async {
      screen.api
        ..on('POST', _signIn, (_) => _opened(screen, 'done'))
        ..example('GET', '/store/v1/me');
      final gate = Completer<void>();
      screen.app.human.gate = gate.future;
      await screen.show(const SignInPage());
      expect(_errorOf(screen, 'Password'), isNull);
      await _fill(screen, email: ' $_address ');
      await screen.tester.tap(_button('Sign in'));
      await screen.tester.tap(_button('Sign in'));
      await screen.pass();
      expect(screen.tester.widget<AppButton>(_button('Sign in')).busy, isTrue);
      gate.complete();
      await screen.pass();
      final request = screen.api.sent('POST', _signIn).single;
      expect(request.body, {'email': _address, 'password': _password});
      expect(request.headers['x-turnstile-token'], 'token-1');
      expect(screen.container.read(sessionControllerProvider), isA<SignedIn>());
      expect(screen.routes.visited, isEmpty);
    });

    testScreen('asks for what is missing and goes to the first empty box', (screen) async {
      await screen.show(const SignInPage());
      await screen.tap(_button('Sign in'));
      expect(find.text(_required), findsNWidgets(2));
      expect(_focused(screen, _emailBox), isTrue);

      await screen.type(_emailBox, _address);
      await screen.tap(_button('Sign in'));
      expect(find.text(_required), findsOneWidget);
      expect(_errorOf(screen, 'Password'), _required);
      expect(_focused(screen, _passwordBox), isTrue);
      expect(screen.api.requests, isEmpty);
    });

    testScreen('brings a wrong box back that was scrolled away from the keyboard', size: smallPhone, (screen) async {
      screen.tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await screen.show(const SignInPage());
      await screen.type(_emailBox, 'ops');
      await screen.tap(_button('Sign in'));
      await screen.pass();
      expect(_focused(screen, _emailBox), isTrue);
      final (label, sentence) = (find.text('Email address'), find.text(_required).first);
      expect(screen.tester.getTopLeft(label).dy, greaterThan(100), reason: 'under the bar');
      expect(screen.tester.getBottomLeft(sentence).dy, lessThan(360), reason: 'over the keyboard');
    });

    testScreen('says under the password that one of the two is wrong, and keeps both', (screen) async {
      screen.api.problem('POST', _signIn, 401, 'UNAUTHORIZED');
      await screen.show(const SignInPage());
      await _fill(screen);
      await screen.tap(_button('Sign in'));
      expect(_errorOf(screen, 'Password'), _wrongCredentials);
      expect(_errorOf(screen, 'Email address'), isNull);
      expect(find.text(_wrongCredentials), findsOneWidget);
      expect(_focused(screen, _passwordBox), isTrue);
      expect((_typed(screen, _emailBox), _typed(screen, _passwordBox)), (_address, _password));
    });

    testScreen('puts a refused box of the API under the box, and the rest over the button', (screen) async {
      screen.api.problem(
        'POST',
        _signIn,
        422,
        'VALIDATION_FAILED',
        errors: [(field: 'email', code: 'email_shape'), (field: 'body', code: 'custom')],
      );
      await screen.show(const SignInPage());
      await _fill(screen);
      await screen.tap(_button('Sign in'));
      expect(_errorOf(screen, 'Email address'), 'Enter a valid email address.');
      expect(_focused(screen, _emailBox), isTrue);
      expect(screen.tester.widget<Refusal>(find.byType(Refusal)).sentence, 'Some fields need your attention.');
    });

    testScreen('stays as it is while offline, and the next try works', (screen) async {
      screen.api.on('POST', _signIn, (_) => FakeReply.unreachable());
      await screen.show(const SignInPage());
      await _fill(screen);
      await screen.tap(_button('Sign in'));
      expect(find.text(failureText(const NetworkFailure())), findsOneWidget);
      expect(_typed(screen, _passwordBox), _password);

      screen.api.reply('POST', _signIn, _answer('totp'));
      await screen.tap(_button('Sign in'));
      expect(find.text(failureText(const NetworkFailure())), findsNothing);
      expect(screen.app.human.asked, 2);
      expect(
        screen.container.read(sessionControllerProvider),
        isA<SignInPending>().having((state) => state.step, 'step', SignInStep.code),
      );
      expect(_typed(screen, _passwordBox), isEmpty, reason: 'nobody comes back to a filled password');
    });

    testScreen('sends from the keyboard', (screen) async {
      screen.api.problem('POST', _signIn, 401, 'UNAUTHORIZED');
      await screen.show(const SignInPage());
      await screen.type(_emailBox, _address);
      await screen.tester.testTextInput.receiveAction(TextInputAction.next);
      await screen.pass();
      expect(_focused(screen, _passwordBox), isTrue);
      await screen.type(_passwordBox, _password);
      await screen.tester.testTextInput.receiveAction(TextInputAction.done);
      await screen.pass();
      expect(screen.api.sent('POST', _signIn), hasLength(1));
    });

    testScreen('offers to keep the password only after a sign-in that worked', (screen) async {
      List<Object?> kept() => [
        for (final call in screen.tester.testTextInput.log)
          if (call.method == 'TextInput.finishAutofillContext') call.arguments,
      ];
      screen.api.problem('POST', _signIn, 401, 'UNAUTHORIZED');
      await screen.show(const SignInPage());
      await _fill(screen);
      await screen.tap(_button('Sign in'));
      expect(kept(), isEmpty);
      screen.api.reply('POST', _signIn, _answer('totp'));
      await screen.type(_passwordBox, _password);
      await screen.tap(_button('Sign in'));
      expect(kept(), [true]);
    });

    testScreen('leads to the sign-up in its own place', (screen) async {
      await screen.show(const SignInPage());
      await screen.tap(find.text('Create an account'));
      expect(screen.routes.replaced, [const AppDestination.signUp()]);
    });

    testScreen('has one security check at a time', (screen) async {
      screen.security.state.value = TurnstileState.solving;
      await screen.show(const SignInPage());
      expect(screen.security.prepared, 1);
      await screen.tap(find.text('Forgot password?'));
      expect(screen.security.prepared, 2);
      await screen.settle();
      expect(find.byType(Placeholder, skipOffstage: false), findsOneWidget, reason: 'one web view in one place');
    });

    group('a second step that took too long', () {
      Future<void> wait(LiveScreen screen, {required bool expires}) async {
        screen.api.on('POST', _signIn, (_) => _opened(screen, 'totp'));
        await screen.show(const _Root());
        await _fill(screen);
        await screen.tap(_button('Sign in'));
        // The page of the second step covers this one.
        final over = Navigator.of(screen.tester.element(find.byType(SignInPage)));
        unawaited(over.push(MaterialPageRoute<void>(builder: (_) => const Scaffold())));
        await screen.pass(1000);
        if (expires) {
          screen.api.problem('POST', _code, 401, 'UNAUTHORIZED');
          screen.container.listen(signInCodeProvider, (_, _) {});
          final code = screen.container.read(signInCodeProvider.notifier);
          await screen.tester.runAsync(() => code.submit('123456'));
        } else {
          screen.api.reply('POST', '/client/auth/logout', null);
          await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
        }
        over.pop();
        await screen.pass(1000);
      }

      testScreen('says so, once', (screen) async {
        await wait(screen, expires: true);
        expect(screen.container.read(sessionControllerProvider), isA<SignedOut>());
        expect(find.text('Your sign-in expired. Start again.'), findsOneWidget);
        expect(find.byType(Notice), findsOneWidget);
      });

      testScreen('says nothing when the person went back', (screen) async {
        await wait(screen, expires: false);
        expect(screen.container.read(sessionControllerProvider), isA<SignedOut>());
        expect(find.byType(Notice), findsNothing);
      });
    });
  });

  group('asking for a link', () {
    for (final (opener, route, title, submit, sent) in [
      ('Email me a sign-in link', _signInLink, 'Email me a sign-in link', 'Email me the link', 'can sign in'),
      ('Forgot password?', _passwordLink, 'Reset your password', 'Email me a reset link', 'choose a new password'),
    ]) {
      testScreen('"$opener" takes the address along and shows where the link went', (screen) async {
        screen.api.reply('POST', route, null);
        await screen.show(const SignInPage());
        await screen.type(_emailBox, ' $_address ');
        await screen.tap(find.text(opener));
        await screen.settle();
        expect(find.byType(LinkRequestPage), findsOneWidget);
        expect(find.text(title), findsOneWidget);
        expect(_typed(screen, _emailBox), _address);

        await screen.tester.tap(_button(submit));
        await screen.tester.tap(_button(submit));
        await screen.settle();
        expect(screen.api.sent('POST', route).single.body, {'email': _address});
        expect(find.byType(LinkRequestPage, skipOffstage: false), findsNothing);
        expect(find.textContaining(sent, findRichText: true), findsOneWidget);
        expect(find.textContaining(_address, findRichText: true), findsOneWidget);

        await screen.tap(find.text('Use a different email'));
        await screen.settle();
        expect(find.byType(LinkSentPage), findsNothing);
        expect(_typed(screen, _emailBox), ' $_address ');
      });
    }

    testScreen('asks for an address first', (screen) async {
      await screen.show(const LinkRequestPage.password());
      await screen.tap(_button('Email me a reset link'));
      expect(_errorOf(screen, 'Email address'), _required);
      expect(_focused(screen, _emailBox), isTrue);
      expect(screen.api.requests, isEmpty);
    });

    testScreen('leaves the page before alone when the person went back while it was sent', (screen) async {
      final gate = Completer<void>();
      screen.app.human.gate = gate.future;
      screen.api.reply('POST', _signInLink, null);
      await screen.show(const SignInPage(email: _address));
      await screen.tap(find.text('Email me a sign-in link'));
      await screen.settle();
      await screen.tap(_button('Email me the link'));
      Navigator.of(screen.tester.element(find.byType(LinkRequestPage))).pop();
      await screen.tester.pump(const Duration(milliseconds: 20));
      gate.complete();
      await screen.tester.runAsync(pumpEventQueue);
      expect(find.byType(LinkRequestPage), findsOneWidget, reason: 'it is still leaving');
      await screen.settle();
      expect(find.byType(SignInPage), findsOneWidget);
      expect(find.byType(LinkSentPage, skipOffstage: false), findsNothing);
    });

    testScreen('says over the button why nothing was sent, and sends the next try', (screen) async {
      screen.app.human.failure = const HumanCheckFailure();
      await screen.show(const LinkRequestPage.signIn(email: _address));
      await screen.tap(_button('Email me the link'));
      expect(find.text('The anti-bot check failed. Try again.'), findsOneWidget);
      expect(screen.api.requests, isEmpty);

      screen.app.human.failure = null;
      screen.api.reply('POST', _signInLink, null);
      await screen.tap(_button('Email me the link'));
      await screen.settle();
      expect(find.byType(LinkSentPage), findsOneWidget);
    });
  });

  group('the sent link', () {
    Future<void> show(LiveScreen screen, [LinkKind kind = LinkKind.signIn]) =>
        screen.show(LinkSentPage(kind: kind, email: _address));

    testScreen('opens the mail app, and says when there is none', (screen) async {
      await show(screen);
      await screen.tap(_button('Open your mail app'));
      expect(screen.phone.mailAppOpened, 1);
      expect(find.byType(Notice), findsNothing);
      screen.phone.hasMailApp = false;
      await screen.tap(_button('Open your mail app'));
      expect(find.text('No mail app was found on this phone.'), findsOneWidget);
    });

    testScreen('reads the clipboard only after the tap, and opens the link in it', (screen) async {
      final phone = _Phone(screen, copied: ' $_link\n');
      await show(screen);
      expect(phone.read, 0);
      await screen.tap(_button('Paste the link'));
      expect(phone.read, 1);
      expect(screen.routes.visited, [const AppDestination.signInLink('abc123')]);
      expect(find.byType(Notice), findsNothing);
      expect(find.textContaining('abc123'), findsNothing, reason: 'a token is never shown');
    });

    testScreen('does not follow anything else that was copied', (screen) async {
      final phone = _Phone(screen);
      await show(screen);
      for (final text in [
        'hello',
        'https://shop.example/en/help',
        'https://other.example/en/sign-in?token=abc123',
        'https://shop.example/en/sign-in',
      ]) {
        phone.copied = text;
        await screen.tap(_button('Paste the link'));
        expect(find.text(_noLink), findsOneWidget, reason: text);
      }
      expect(screen.routes.visited, isEmpty);
    });

    testScreen('takes the link by hand while nothing is copied', (screen) async {
      _Phone(screen, copied: '  ');
      await show(screen, LinkKind.password);
      await screen.tap(_button('Paste the link'));
      final box = _field('Link from the email');
      await screen.type(box, 'https://shop.example');
      await screen.tap(_button('Open the link'));
      expect(find.text(_noLink), findsOneWidget);
      expect(_focused(screen, box), isTrue);
      expect(screen.routes.visited, isEmpty);

      await screen.type(box, 'https://shop.example/en/set-password?token=xyz');
      await screen.tap(_button('Open the link'));
      expect(screen.routes.visited, [const AppDestination.setPasswordLink('xyz')]);
      await screen.pass(1000);
      expect(box, findsNothing);
    });

    testScreen('opens one sheet for two quick taps', (screen) async {
      final gate = Completer<void>();
      _Phone(screen).gate = gate.future;
      await show(screen);
      await screen.tap(_button('Paste the link'));
      await screen.tap(_button('Paste the link'));
      gate.complete();
      await screen.pass(1000);
      expect(_button('Open the link'), findsOneWidget);
    });

    testScreen('opens nothing for who went back before the clipboard answered', (screen) async {
      final gate = Completer<void>();
      final phone = _Phone(screen, copied: _link)..gate = gate.future;
      screen.api.reply('POST', _signInLink, null);
      await screen.show(const SignInPage(email: _address));
      await screen.tap(find.text('Email me a sign-in link'));
      await screen.settle();
      await screen.tap(_button('Email me the link'));
      await screen.settle();
      await screen.tester.tap(_button('Paste the link'));
      await screen.tester.tap(_button('Use a different email'));
      await screen.tester.pump(const Duration(milliseconds: 20));
      gate.complete();
      await screen.settle();
      expect(phone.read, 1);
      expect(screen.routes.visited, isEmpty);
      expect(find.byType(SignInPage), findsOneWidget);
    });

    testScreen('goes nowhere when the sheet is closed', (screen) async {
      _Phone(screen);
      await show(screen);
      await screen.tap(_button('Paste the link'));
      Navigator.of(screen.tester.element(_button('Open the link'))).pop();
      await screen.pass(1000);
      expect(screen.routes.visited, isEmpty);
      expect(find.byType(Notice), findsNothing);
    });

    testScreen('draws the ring once the page is there', (screen) async {
      double travelled() => screen.tester.widget<Orbit>(find.byType(Orbit)).value.value.travelled;
      screen.api.reply('POST', _signInLink, null);
      await screen.show(const LinkRequestPage.signIn(email: _address));
      await screen.tester.tap(_button('Email me the link'));
      await screen.tester.runAsync(pumpEventQueue);
      while (find.byType(LinkSentPage).evaluate().isEmpty) {
        await screen.tester.pump(const Duration(milliseconds: 20));
      }
      expect(travelled(), 0);
      await screen.pass(2000);
      expect(travelled(), 151);
    });

    testScreen('shows the whole ring at once without animations', stillMotion: true, (screen) async {
      await screen.tester.pumpWidget(const SizedBox());
      await show(screen);
      expect(screen.tester.widget<Orbit>(find.byType(Orbit)).value.value.travelled, 151);
    });
  });
}
