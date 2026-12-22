import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/person_fields.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/account/presentation/profile_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../common/helpers.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'profile_support.dart';

Finder _box(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => (widget is AppField && widget.label == label) || (widget is PhoneField && widget.label == label),
  ),
  matching: find.byType(EditableText),
);

Finder _button(String label) => find.widgetWithText(AppButton, label);

String _typed(WidgetTester tester, String label) => tester.widget<EditableText>(_box(label)).controller.text;

bool _hasFocus(WidgetTester tester, String label) => tester.widget<EditableText>(_box(label)).focusNode.hasFocus;

/// The page over another one, so that it can be left.
class _Before extends StatelessWidget {
  const _Before();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: AppButton(
        'Edit profile',
        onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const ProfilePage())),
      ),
    ),
  );
}

void main() {
  setUpAll(loadAppFont);

  screenPictures('profile_merchant', prepare: signInMerchant, page: () => const ProfilePage(), height: 1504);
  screenPictures('profile_customer', prepare: signInCustomer, page: () => const ProfilePage(), height: 1104);

  screenPictures(
    'profile_refused',
    prepare: (screen) async {
      await signInMerchant(screen);
      screen.api.problem(
        'PATCH',
        merchantRoute,
        422,
        'VALIDATION_FAILED',
        errors: const [(field: 'taxId', code: 'too_long'), (field: 'company', code: 'too_big')],
      );
    },
    page: () => const ProfilePage(),
    after: (screen) async {
      await screen.type(_box('Tax ID (optional)'), '1002003004005006007008009001002003004005');
      await screen.type(_box('Company (optional)'), 'Zain Mobile Hub Trading and Repair');
      await screen.tap(_button('Save changes'));
    },
  );

  screenPictures(
    'profile_not_verified',
    prepare: (screen) async {
      await signInMerchant(screen, const {'emailVerifiedAt': null, 'status': 'suspended'});
      screen.api.on('PATCH', merchantRoute, (_) => FakeReply.unreachable());
    },
    page: () => const ProfilePage(),
    after: (screen) async {
      await screen.type(_box('Full name'), 'Zain Mobile');
      await screen.tap(_button('Save changes'));
    },
  );

  screenPictures(
    'profile_leaving',
    prepare: signInCustomer,
    page: () => const _Before(),
    after: (screen) async {
      await screen.tap(_button('Edit profile'));
      await screen.type(_box('Full name'), 'Lina S.');
      await screen.tester.binding.handlePopRoute();
      await screen.pass();
    },
  );

  group('a merchant', () {
    testScreen('sends only what was changed, once, and sees what the shop saved', (screen) async {
      await signInMerchant(screen);
      final answer = Completer<FakeReply>();
      screen.api.on('PATCH', merchantRoute, (_) => answer.future);
      await screen.show(const ProfilePage());
      expect(screen.api.sent('GET', '/store/v1/config'), isEmpty, reason: 'only a customer has preferences');
      expect(find.text('No changes to save.'), findsOneWidget);
      expect(_button('Discard'), findsNothing);

      await screen.type(_box('Full name'), ' Zain Phones ');
      await screen.type(_box('Address (optional)'), 'Main Street 12\nAmman');
      expect(find.text('Review your changes before saving.'), findsOneWidget);
      await screen.tap(_button('Save changes'));
      expect(screen.tester.widget<AppButton>(_button('Save changes')).busy, isTrue);
      await screen.tester.tap(_button('Save changes'), warnIfMissed: false);
      await screen.tester.tap(_box('Full name'), warnIfMissed: false);
      await screen.pass();
      expect(_hasFocus(screen.tester, 'Full name'), isFalse, reason: 'what is being sent cannot be typed into');

      answer.complete(
        FakeReply(200, saved(AccountFamily.client, {'name': 'Zain Phones', 'address': 'Main Street 12\nAmman'})),
      );
      await screen.pass();
      expect(screen.api.sent('PATCH', merchantRoute).single.body, {
        'name': 'Zain Phones',
        'address': 'Main Street 12\nAmman',
      });
      expect(find.text('Profile updated'), findsOneWidget);
      expect(_typed(screen.tester, 'Full name'), 'Zain Phones');
      expect(find.text('No changes to save.'), findsOneWidget);
    });

    testScreen('is led to the first box that is wrong, and the sentence goes when it is put right', (screen) async {
      await signInMerchant(screen);
      await screen.show(const ProfilePage());
      await screen.type(_box('Full name'), ' ');
      await screen.type(_box('Tax ID (optional)'), '1' * 41);
      await screen.tap(_button('Save changes'));
      expect(screen.api.sent('PATCH', merchantRoute), isEmpty);
      expect(find.text('This field is required.'), findsOneWidget);
      expect(find.text('This value is too long.'), findsOneWidget);
      expect(_hasFocus(screen.tester, 'Full name'), isTrue);

      await screen.type(_box('Full name'), 'Zain');
      await screen.pass();
      expect(find.text('This field is required.'), findsNothing);
      expect(find.text('This value is too long.'), findsOneWidget);
    });

    testScreen('reads why the whole form was refused, keeps the typing and tries again', (screen) async {
      await signInMerchant(screen);
      screen.api
        ..problem('PATCH', merchantRoute, 503, 'UNAVAILABLE')
        ..reply('PATCH', merchantRoute, saved(AccountFamily.client, {'taxId': '7'}));
      await screen.show(const ProfilePage());
      await screen.type(_box('Tax ID (optional)'), '7');
      await screen.tap(_button('Save changes'));
      expect(find.text('This is temporarily unavailable. Try again in a moment.'), findsOneWidget);
      expect(find.text('Reference: req-1'), findsOneWidget);
      expect(_typed(screen.tester, 'Tax ID (optional)'), '7');

      await screen.tap(_button('Save changes'));
      expect(find.text('This is temporarily unavailable. Try again in a moment.'), findsNothing);
      expect(find.text('Profile updated'), findsOneWidget);
    });

    testScreen('shows what was changed elsewhere, but never over the typing', (screen) async {
      await signInMerchant(screen);
      screen.api.reply('PATCH', merchantRoute, saved(AccountFamily.client, {'name': 'Zain', 'taxId': '7'}));
      await screen.show(const ProfilePage());
      final session = screen.container.read(sessionControllerProvider.notifier);
      final account = screen.container.read(accountProvider)!;
      session.profileChanged(account.copyWith(company: 'Zain Group'));
      await screen.pass();
      expect(_typed(screen.tester, 'Company (optional)'), 'Zain Group');

      await screen.type(_box('Full name'), 'Zain');
      session.profileChanged(account.copyWith(name: 'Zain Phones', taxId: '7'));
      await screen.pass();
      expect(_typed(screen.tester, 'Full name'), 'Zain');
      await screen.tap(_button('Save changes'));
      expect(screen.api.sent('PATCH', merchantRoute).single.body, {'name': 'Zain'});
      expect(_typed(screen.tester, 'Tax ID (optional)'), '7');
    });

    testScreen('takes the changes back', (screen) async {
      await signInMerchant(screen);
      await screen.show(const ProfilePage());
      await screen.type(_box('Company (optional)'), '');
      await screen.type(_box('Phone number (optional)'), '7 1111 1111');
      await screen.tap(_button('Discard'));
      expect(_typed(screen.tester, 'Company (optional)'), 'Zain Mobile Hub Trading');
      expect(_typed(screen.tester, 'Phone number (optional)'), '7 9000 0000');
      expect(find.text('No changes to save.'), findsOneWidget);
    });

    testScreen('chooses any country, and "next" leads from box to box', (screen) async {
      await signInMerchant(screen);
      screen.api.reply('PATCH', merchantRoute, saved(AccountFamily.client, {'country': 'DE'}));
      await screen.show(const ProfilePage());
      await screen.tap(_box('Company (optional)'));
      await screen.tester.testTextInput.receiveAction(TextInputAction.next);
      await screen.pass();
      expect(_hasFocus(screen.tester, 'Phone number (optional)'), isTrue);
      await screen.tester.testTextInput.receiveAction(TextInputAction.next);
      await screen.pass();
      expect(_hasFocus(screen.tester, 'Tax ID (optional)'), isTrue);

      await screen.tap(find.text('Jordan'));
      await screen.type(find.byType(EditableText).last, 'Germany');
      await screen.tap(find.text('Germany').last);
      await screen.tap(_button('Save changes'));
      expect(screen.api.sent('PATCH', merchantRoute).single.body, {'country': 'DE'});
    });

    testScreen('asks for the verification email again', (screen) async {
      await signInMerchant(screen, const {'emailVerifiedAt': null});
      screen.api
        ..problem('POST', '/client/auth/verify-email/resend', 429, 'RATE_LIMITED')
        ..reply('POST', '/client/auth/verify-email/resend', null);
      await screen.show(const ProfilePage());
      expect(find.text('Not verified'), findsOneWidget);
      expect(find.textContaining('contact support'), findsNothing, reason: 'the button sends a new email');
      await screen.tap(_button('Send the email again'));
      expect(find.text('Too many attempts. Please wait and try again.'), findsOneWidget);
      await screen.tap(_button('Send the email again'));
      expect(find.text('We sent a new email to ops@zainmobilehub.example.'), findsOneWidget);
    });
  });

  for (final (who, signIn, resend) in [
    ('merchant', signInMerchant, findsOneWidget),
    ('customer', signInCustomer, findsNothing),
  ]) {
    testScreen('a $who pastes the link of the verification email, after the warning about a browser', (screen) async {
      fillClipboard(screen.tester, 'https://shop.example/en/verify-email?token=abc123');
      await signIn(screen, const {'emailVerifiedAt': null});
      await screen.show(const ProfilePage());
      expect(find.textContaining('If you open the link in a browser, sign in there'), findsOneWidget);
      expect(_button('Send the email again'), resend, reason: 'only a merchant can ask for another one');
      await screen.tap(_button('Paste the link'));
      expect(screen.routes.visited, [const AppDestination.verifyEmailLink('abc123')]);
    });
  }

  group('a customer', () {
    testScreen('hears which currency a new country brought', (screen) async {
      await signInCustomer(screen);
      screen.api.reply('PATCH', customerRoute, saved(AccountFamily.store, {'country': 'DE', 'currency': 'GBP'}));
      await screen.show(const ProfilePage());
      await screen.tap(find.text('Jordan'));
      expect(find.text('France'), findsNothing, reason: 'the shop does not sell there');
      await screen.tap(find.text('Germany'));
      await screen.tap(_button('Save profile'));
      expect(screen.api.sent('PATCH', customerRoute).single.body, {'country': 'DE'});
      expect(find.text('Profile saved. Prices are now shown in GBP.'), findsOneWidget);
      expect(find.text('GBP, British pound'), findsOneWidget);
    });

    testScreen('saves the preferences with the same button', (screen) async {
      await signInCustomer(screen);
      screen.api.reply(
        'PATCH',
        customerRoute,
        saved(AccountFamily.store, {'marketingOptIn': false, 'currency': 'GBP'}),
      );
      await screen.show(const ProfilePage());
      await screen.tap(find.text('Marketing emails'));
      await screen.tap(find.text('Currency'));
      await screen.tap(find.text('GBP, British pound'));
      expect(screen.api.sent('PATCH', customerRoute), isEmpty);
      await screen.tap(_button('Save profile'));
      expect(screen.api.sent('PATCH', customerRoute).single.body, {'currency': 'GBP', 'marketingOptIn': false});
      expect(find.text('Preferences saved. Prices are now shown in GBP.'), findsOneWidget);
      expect(find.text('No changes to save.'), findsOneWidget);
    });

    testScreen('keeps the preferences on the page when only the profile was saved', (screen) async {
      await signInCustomer(screen);
      screen.api
        ..reply('PATCH', customerRoute, saved(AccountFamily.store, {'name': 'Lina S.'}))
        ..on('PATCH', customerRoute, (_) => FakeReply.unreachable())
        ..reply('PATCH', customerRoute, saved(AccountFamily.store, {'name': 'Lina S.', 'currency': 'GBP'}));
      await screen.show(const ProfilePage());
      await screen.type(_box('Full name'), 'Lina S.');
      await screen.tap(find.text('Currency'));
      await screen.tap(find.text('GBP, British pound'));
      await screen.tap(_button('Save profile'));
      expect(find.text('Could not reach the server. Check your connection and try again.'), findsOneWidget);
      expect(find.text('GBP, British pound'), findsOneWidget);

      await screen.tap(_button('Save profile'));
      expect(
        [for (final request in screen.api.sent('PATCH', customerRoute)) request.body],
        [
          {'name': 'Lina S.'},
          {'currency': 'GBP'},
          {'currency': 'GBP'},
        ],
      );
      expect(find.text('No changes to save.'), findsOneWidget);
    });

    testScreen('chooses a currency after a sign-out in vain', (screen) async {
      await signInCustomer(screen);
      screen.api.on('POST', '/store/v1/auth/logout', (_) => FakeReply(204, null));
      await screen.show(const ProfilePage());
      await screen.tap(find.text('Currency'));
      await screen.tester.runAsync(() => screen.container.read(sessionControllerProvider.notifier).signOut());
      await screen.pass();
      await screen.tap(find.text('GBP, British pound'));
      expect(screen.tester.takeException(), isNull);
      expect(screen.api.sent('PATCH', customerRoute), isEmpty);
    });

    testScreen('reads again what could not be read, and edits the rest meanwhile', (screen) async {
      screen.api.on('GET', '/store/v1/config', (_) => FakeReply.unreachable());
      await screen.signIn(AccountFamily.store, account: customer);
      await screen.show(const ProfilePage());
      expect(find.text('Your preferences could not be read.'), findsOneWidget);
      expect(_typed(screen.tester, 'Full name'), 'Lina Saleh');
      screen.api.example('GET', '/store/v1/config');
      await screen.tap(_button('Try again'));
      await screen.pass();
      expect(find.text('USD, US dollar'), findsOneWidget);
    });
  });

  group('leaving', () {
    Future<void> open(LiveScreen screen) async {
      await signInMerchant(screen);
      await screen.show(const _Before());
      await screen.tap(_button('Edit profile'));
    }

    testScreen('asks while something is not saved', (screen) async {
      await open(screen);
      await screen.type(_box('Full name'), 'Zain');
      await screen.tap(find.bySemanticsLabel('Back'));
      expect(find.text('Leave without saving?'), findsOneWidget);
      await screen.tap(_button('Keep editing'));
      expect(_typed(screen.tester, 'Full name'), 'Zain');

      await screen.tester.binding.handlePopRoute();
      await screen.pass();
      await screen.tap(_button('Discard changes'));
      await screen.pass();
      expect(find.byType(ProfilePage), findsNothing);
      expect(screen.api.sent('PATCH', merchantRoute), isEmpty);
    });

    testScreen('asks nothing without changes', (screen) async {
      await open(screen);
      await screen.tap(find.bySemanticsLabel('Back'));
      await screen.pass();
      expect(find.byType(ProfilePage), findsNothing);
    });

    testScreen('lets a save go on, and says why it was refused', (screen) async {
      await open(screen);
      final answer = Completer<FakeReply>();
      screen.api.on('PATCH', merchantRoute, (_) => answer.future);
      await screen.type(_box('Full name'), 'Zain');
      await screen.tap(_button('Save changes'));
      await screen.tester.binding.handlePopRoute();
      await screen.pass(1000);
      expect(find.byType(ProfilePage), findsNothing);
      answer.complete(FakeReply.unreachable());
      await screen.pass();
      expect(find.text('Could not reach the server. Check your connection and try again.'), findsOneWidget);
    });

    testScreen('asks while the preferences wait for the profile', (screen) async {
      await signInCustomer(screen);
      final answer = Completer<FakeReply>();
      screen.api
        ..on('PATCH', customerRoute, (_) => answer.future)
        ..reply('PATCH', customerRoute, saved(AccountFamily.store, {'name': 'Lina S.', 'marketingOptIn': false}));
      await screen.show(const _Before());
      await screen.tap(_button('Edit profile'));
      await screen.type(_box('Full name'), 'Lina S.');
      await screen.tap(find.text('Marketing emails'));
      await screen.tap(_button('Save profile'));
      await screen.tester.binding.handlePopRoute();
      await screen.pass();
      await screen.tap(_button('Keep editing'));
      answer.complete(FakeReply(200, saved(AccountFamily.store, {'name': 'Lina S.'})));
      await screen.pass();
      expect(
        [for (final request in screen.api.sent('PATCH', customerRoute)) request.body],
        [
          {'name': 'Lina S.'},
          {'marketingOptIn': false},
        ],
      );
      expect(find.text('Profile saved'), findsOneWidget);
    });

    testScreen('shows nothing of the account after a sign-out', (screen) async {
      await signInMerchant(screen);
      screen.api.reply('POST', '/client/auth/logout', null);
      await screen.show(const ProfilePage());
      await screen.type(_box('Full name'), 'Typed');
      await screen.tester.runAsync(() => screen.container.read(sessionControllerProvider.notifier).signOut());
      await screen.pass();
      expect(find.byType(EditableText), findsNothing);
      expect(find.text('zainmobilehub'), findsNothing);
    });
  });

  testScreen('the box that is typed into stays above the keyboard and under the bar', size: smallPhone, text: 2, (
    screen,
  ) async {
    await signInMerchant(screen);
    await screen.show(const ProfilePage());
    screen.tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await screen.type(_box('Full name'), 'Zain');
    await screen.pass();
    for (final label in ['Address (optional)', 'Full name', 'Tax ID (optional)']) {
      await screen.tester.ensureVisible(_box(label));
      await screen.tester.tap(_box(label), warnIfMissed: false);
      await screen.pass();
      final box = screen.tester.getRect(_box(label));
      expect(box.top, greaterThanOrEqualTo(44 + 56), reason: label);
      expect(box.top + 40, lessThanOrEqualTo(screen.tester.getTopLeft(_button('Save changes')).dy), reason: label);
    }
  });

  testScreen('the sentence of a wrong box is in sight, over the keyboard too', size: smallPhone, (screen) async {
    await signInMerchant(screen);
    await screen.show(const ProfilePage());
    await screen.type(_box('Tax ID (optional)'), '1' * 41);
    await screen.tap(_button('Save changes'));
    screen.tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await screen.pass();
    expect(_hasFocus(screen.tester, 'Tax ID (optional)'), isTrue);
    expect(
      screen.tester.getRect(find.text('This value is too long.')).bottom,
      lessThan(screen.tester.getRect(find.byType(BottomBar)).top),
    );
  });

  testScreen('a long refusal leaves room for the page on a small phone with large text', size: smallPhone, text: 2, (
    screen,
  ) async {
    await signInMerchant(screen);
    screen.api.problem('PATCH', merchantRoute, 503, 'UNAVAILABLE');
    await screen.show(const ProfilePage());
    await screen.type(_box('Full name'), 'Zain');
    await screen.tap(_button('Save changes'));
    expect(find.text('Reference: req-1'), findsOneWidget);
    final bar = screen.tester.getRect(find.byType(BottomBar));
    expect(bar.bottom, smallPhone.height);
    expect(bar.top, greaterThan(100 + 48));
  });
}
