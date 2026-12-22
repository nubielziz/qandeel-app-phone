import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/core/antibot/turnstile_check.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_form.dart';
import 'package:imei_hub/features/auth/presentation/sign_up_page.dart';

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'auth_up_support.dart';

const _route = '/store/v1/auth/sign-up';
const _password = 'Orchard-Lantern-8841';

Future<void> _chooseCountry(LiveScreen screen, String name) async {
  // The box that was typed in last still glides into view.
  await screen.pass();
  await screen.tap(find.text('Select your country'));
  await screen.tap(find.text(name).last);
  await screen.pass();
}

Future<void> _fill(LiveScreen screen) async {
  await screen.type(box('First name'), 'Lina');
  await screen.type(box('Last name'), 'Haddad');
  await screen.type(box('Email address'), 'lina@example.com');
  await _chooseCountry(screen, 'Jordan');
  await screen.type(box('Phone number'), '7 9000 0000');
  await screen.type(box('Password'), _password);
}

void main() {
  setUpAll(loadAppFont);

  Future<void> shop(LiveScreen screen) async => sellsTo(screen, ['GB', 'JO', 'DE']);
  Widget page() => SignUpPage(onLinkSent: (_) {});

  screenPictures('auth_up_sign_up', prepare: shop, page: page, after: (screen) => _chooseCountry(screen, 'Jordan'));

  screenPictures(
    'auth_up_sign_up_wrong',
    prepare: shop,
    page: page,
    after: (screen) async {
      await screen.type(box('First name'), 'Lina');
      await screen.type(box('Email address'), 'lina');
      await screen.type(box('Password'), 'short');
      await screen.tap(find.text('Create account'));
    },
    height: 1000,
  );

  screenPictures(
    'auth_up_sign_up_refused',
    prepare: (screen) async {
      await shop(screen);
      screen.api.problem('POST', _route, 429, 'RATE_LIMITED', headers: {'retry-after': '600'});
    },
    page: page,
    after: (screen) async {
      await _fill(screen);
      await screen.tap(find.text('Create account'));
    },
  );

  final button = find.widgetWithText(AppButton, 'Create account');

  Future<List<String>> open(LiveScreen screen) async {
    final sent = <String>[];
    await shop(screen);
    await screen.show(SignUpPage(onLinkSent: sent.add));
    return sent;
  }

  /// What is between the bar at the top and the one at the bottom.
  bool inView(LiveScreen screen, Finder finder) {
    final place = screen.tester.getRect(finder);
    return place.top >= screen.tester.getBottomLeft(find.byType(TopBar)).dy &&
        place.bottom <= screen.tester.getTopLeft(find.byType(BottomBar)).dy;
  }

  testScreen('sends the form once and hands over the address', (screen) async {
    final sent = await open(screen);
    final answer = Completer<FakeReply>();
    screen.api.on('POST', _route, (_) => answer.future);
    await _fill(screen);
    await screen.tap(button);
    expect(screen.tester.widget<AppButton>(button).busy, isTrue);
    expect(hasFocus(screen, 'Password'), isFalse, reason: 'the keyboard makes room for what comes next');

    await screen.tester.tap(button, warnIfMissed: false);
    await screen.tester.tap(box('First name'), warnIfMissed: false);
    await screen.pass();
    expect(hasFocus(screen, 'First name'), isFalse, reason: 'the boxes rest while the form is on its way');
    expect(sent, isEmpty);

    answer.complete(FakeReply(204, null));
    await screen.pass();
    expect(screen.api.sent('POST', _route).single.body, {
      'email': 'lina@example.com',
      'password': _password,
      'firstName': 'Lina',
      'lastName': 'Haddad',
      'country': 'JO',
      'phone': '+962790000000',
    });
    expect(sent, ['lina@example.com']);
    // Back from the page that says so, with another address in mind.
    expect(textOf(screen, 'Password'), isEmpty);
    expect(textOf(screen, 'First name'), 'Lina');
    expect(screen.tester.widget<AppButton>(button).busy, isFalse);
  });

  testScreen('leads to the first wrong box and sends nothing', (screen) async {
    await open(screen);
    await screen.type(box('First name'), 'Lina');
    await screen.type(box('Last name'), 'Haddad');
    await screen.type(box('Email address'), 'lina');
    await screen.tap(button);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('Choose your country from the list.'), findsOneWidget);
    expect(find.text('This field is required.'), findsNWidgets(2));
    expect(find.descendant(of: find.byType(Refusal), matching: find.byType(Text)), findsNothing);
    expect(hasFocus(screen, 'Email address'), isTrue);

    // A box that is put right loses its sentence, the others keep theirs.
    await screen.type(box('Email address'), 'lina@example.com');
    await screen.pass();
    expect(find.text('Enter a valid email address.'), findsNothing);
    expect(find.text('This field is required.'), findsNWidgets(2));
    expect(screen.api.sent('POST', _route), isEmpty);
    expect(screen.app.human.asked, 0);
  });

  testScreen('shows the country when it is the first wrong box, without a keyboard over it', (screen) async {
    await open(screen);
    await screen.type(box('First name'), 'Lina');
    await screen.type(box('Last name'), 'Haddad');
    await screen.type(box('Email address'), 'lina@example.com');
    await screen.type(box('Password'), _password);
    screen.tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await screen.pass();
    expect(inView(screen, find.text('Select your country')), isFalse);
    await screen.tap(button);
    expect(inView(screen, find.text('Select your country')), isTrue);
    expect(inView(screen, find.text('Choose your country from the list.')), isTrue);
    expect(screen.tester.testTextInput.hasAnyClients, isFalse);
  }, size: smallPhone);

  testScreen('choosing a country gives an empty phone box its code and leaves a typed number alone', (screen) async {
    await open(screen);
    await _chooseCountry(screen, 'Jordan');
    expect(find.text('+962'), findsOneWidget);
    await screen.type(box('Phone number'), '7 9000 0000');
    await screen.tap(find.text('Jordan'));
    await screen.tap(find.text('Germany'));
    await screen.pass();
    expect(find.text('Germany'), findsOneWidget);
    expect(find.text('+962'), findsOneWidget);
    expect(textOf(screen, 'Phone number'), '7 9000 0000');
  });

  testScreen('offers only the countries the shop sells to', (screen) async {
    await open(screen);
    await screen.tap(find.text('Select your country'));
    expect(find.text('United Kingdom'), findsOneWidget);
    expect(find.text('France'), findsNothing);
  });

  testScreen('puts what the server refuses under its box', (screen) async {
    await open(screen);
    screen.api.problem('POST', _route, 422, 'WEAK_PASSWORD', errors: [(field: 'password', code: 'WEAK_PASSWORD')]);
    await _fill(screen);
    await screen.tap(button);
    await screen.pass();
    expect(find.textContaining('no common words'), findsOneWidget);
    expect(hasFocus(screen, 'Password'), isTrue);
    expect(textOf(screen, 'Password'), _password);
  });

  testScreen('says why nothing was sent, and forgets it with the next try', (screen) async {
    final sent = await open(screen);
    screen.api.on('POST', _route, (_) => FakeReply.unreachable());
    screen.api.reply('POST', _route, null);
    await _fill(screen);
    await screen.tap(button);
    await screen.pass();
    expect(find.textContaining('Could not reach the server'), findsOneWidget);
    expect(textOf(screen, 'Password'), _password);
    await screen.tap(button);
    await screen.pass();
    expect(find.textContaining('Could not reach the server'), findsNothing);
    expect(sent, ['lina@example.com']);
    expect(screen.app.human.asked, 2, reason: 'a token works once');
  });

  testScreen('the keyboard leads from the address to the phone number once a country is chosen', (screen) async {
    await open(screen);
    Future<void> next() async {
      await screen.tester.testTextInput.receiveAction(TextInputAction.next);
      await screen.pass();
    }

    await screen.type(box('First name'), 'Lina');
    await next();
    expect(hasFocus(screen, 'Last name'), isTrue);
    await next();
    expect(hasFocus(screen, 'Email address'), isTrue);
    await next();
    expect(screen.tester.testTextInput.hasAnyClients, isFalse, reason: 'a country is not typed');

    await _chooseCountry(screen, 'Jordan');
    await screen.type(box('Email address'), 'lina@example.com');
    await next();
    expect(hasFocus(screen, 'Phone number'), isTrue);
    await next();
    expect(hasFocus(screen, 'Password'), isTrue);
  });

  testScreen('keeps the rules of the password in view over the keyboard', (screen) async {
    await open(screen);
    expect(find.text(passwordRules), findsNothing);
    await screen.tap(box('Password'));
    screen.tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await screen.pass();
    expect(inView(screen, find.text(passwordRules)), isTrue);
    expect(find.text('Sign in'), findsNothing, reason: 'its room goes to the boxes');

    screen.tester.testTextInput.closeConnection();
    screen.tester.view.viewInsets = FakeViewPadding.zero;
    await screen.pass();
    expect(find.text(passwordRules), findsNothing);
    expect(find.text('Sign in'), findsOneWidget);
  }, size: smallPhone);

  testScreen('shows the security check when it waits for a tap', (screen) async {
    final sent = await open(screen);
    screen.api.reply('POST', _route, null);
    await _fill(screen);
    final person = Completer<void>();
    screen.app.human.gate = person.future;
    await screen.tap(button);
    await screen.tester.drag(find.byType(FormFrame), const Offset(0, 400));
    await screen.pass();
    expect(inView(screen, find.byType(SecurityCheckCard)), isFalse);

    screen.security.state.value = TurnstileState.needsPerson;
    // It opens first and then comes into view.
    await screen.pass(800);
    expect(inView(screen, find.byType(SecurityCheckCard)), isTrue);
    expect(inView(screen, find.byWidget(screen.security.view)), isTrue);

    screen.security.state.value = TurnstileState.solved;
    person.complete();
    await screen.pass();
    expect(sent, ['lina@example.com']);
  }, size: smallPhone);

  testScreen('leads to the sign-in in its own place', (screen) async {
    await open(screen);
    await screen.tap(find.text('Sign in'));
    expect(screen.routes.visited, [const AppDestination.signIn()]);
    expect(screen.routes.replaced, [const AppDestination.signIn()]);
  });
}
