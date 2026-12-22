import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/navigation/leaving.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/navigation/site_address.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/app_link.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/account/presentation/password_page.dart';
import 'package:imei_hub/features/account/presentation/profile_page.dart';
import 'package:imei_hub/features/auth/presentation/finish_sign_up_page.dart';
import 'package:imei_hub/features/auth/presentation/link_request_page.dart';
import 'package:imei_hub/features/auth/presentation/link_sent_page.dart';
import 'package:imei_hub/features/auth/presentation/new_password_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_link_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_up_page.dart';
import 'package:imei_hub/features/auth/presentation/two_step_page.dart';
import 'package:imei_hub/features/invoices/presentation/invoices_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/session/presentation/welcome_page.dart';

import '../support/contract.dart';
import '../support/fake_api.dart';
import '../unit/features/auth/auth_support.dart';
import 'support/pump.dart';
import 'support/whole_app.dart';

const _shop = 'https://shop.example';

/// Every page a link can lead to. The ids are those of the contract's examples where the page reads something.
const _destinations = <AppDestination>[
  AppDestination.home(),
  AppDestination.services(),
  AppDestination.services(search: 'unlock'),
  AppDestination.service('iphone-unlock'),
  AppDestination.helpCentre(),
  AppDestination.helpArticle('how-it-works'),
  AppDestination.sitePage('terms'),
  AppDestination.support(),
  AppDestination.guestTicket('ticket-token'),
  AppDestination.signIn(),
  AppDestination.signUp(),
  AppDestination.forgotPassword(),
  AppDestination.becomeMerchant(),
  AppDestination.signInLink('link-token'),
  AppDestination.setPasswordLink('link-token'),
  AppDestination.verifyEmailLink('link-token'),
  AppDestination.checkoutSession('checkout-token'),
  AppDestination.checkoutReturn('checkout-token'),
  AppDestination.account(),
  AppDestination.orders(),
  AppDestination.order('2481'),
  AppDestination.order('order-token'),
  AppDestination.wallet(),
  AppDestination.wallet(returnedTopUp: 12),
  AppDestination.addFunds(),
  AppDestination.topUp(12),
  AppDestination.invoices(),
  AppDestination.invoice(1042),
  AppDestination.notifications(),
  AppDestination.tickets(),
  AppDestination.ticket(318),
  AppDestination.newTicket(),
  AppDestination.settings(),
  AppDestination.security(),
  AppDestination.notificationPreferences(),
  AppDestination.apiKeys(),
  AppDestination.privacy(),
  AppDestination.telegram(),
];

/// Lets a sign-in link open the session of a customer.
void _opensByLink(WholeApp app, {int claimedOrders = 0, bool unfinished = false}) {
  const route = '/store/v1/auth/verify';
  opensSession(
    app.app,
    route,
    AccountFamily.store,
    body: {
      ...contractRoute('POST', route).example! as Map<String, dynamic>,
      'claimedOrders': claimedOrders,
      if (unfinished) ...{
        'passwordSet': false,
        'pendingDetails': {'firstName': 'Daniel', 'lastName': 'Whitmore', 'country': 'GB', 'phone': '+44 7700 900123'},
      },
    },
  );
  readsAccount(app.app, AccountFamily.store, {'hasPassword': !unfinished});
}

void main() {
  setUpAll(loadAppFont);

  test('the address of a page of the website leads back to that page', () {
    const links = AppLinks(_shop);
    for (final page in const [
      AppDestination.helpCentre(),
      AppDestination.helpCentre(search: 'a b&c', category: 'orders'),
      AppDestination.helpArticle('how-it-works'),
      AppDestination.sitePage('privacy-policy'),
    ]) {
      expect(links.fromStaffLink('${siteAddress(_shop, page)}'), page);
    }
  });

  test('a page of the other family becomes the nearest one of its own', () {
    expect(destinationFor(AccountFamily.store, const AppDestination.invoice(7)), const AppDestination.wallet());
    expect(destinationFor(AccountFamily.client, const AppDestination.topUp(7)), const AppDestination.wallet());
    expect(destinationFor(AccountFamily.client, const AppDestination.invoice(7)), const AppDestination.invoice(7));
    expect(destinationFor(AccountFamily.store, const AppDestination.apiKeys()), const AppDestination.account());
    expect(destinationFor(AccountFamily.store, const AppDestination.order('2481')), const AppDestination.orders());
    expect(
      destinationFor(AccountFamily.store, const AppDestination.order('order-token')),
      const AppDestination.order('order-token'),
    );
  });

  for (final family in [null, ...AccountFamily.values]) {
    wholeAppTest('every destination opens for ${family?.name ?? 'a visitor'} and leads back', (app) async {
      family == null ? await app.browse() : await app.open(family: family);
      for (final destination in _destinations) {
        await app.go(destination);
        expect(app.tester.takeException(), isNull, reason: '$destination');
        await app.go(const AppDestination.home());
        expect(app.tab, AppTab.home, reason: '$destination');
      }
    });
  }

  wholeAppTest('a page of the website says when no app opens it', (app) async {
    const reason = 'No app on this phone opens this.';
    await app.browse();
    await app.go(const AppDestination.helpCentre());
    expect(app.app.launcher.tabs, [siteAddress(_shop, const AppDestination.helpCentre())]);
    expect(find.text(reason), findsNothing);
    app.app.launcher.succeeds = false;
    await app.go(const AppDestination.sitePage('terms'));
    expect(find.text(reason), findsOneWidget);
  });

  wholeAppTest('a visitor signs in on the way to a page of the account, and then is there', (app) async {
    await app.open();
    expect(find.byType(WelcomePage), findsOneWidget);
    await app.go(const AppDestination.settings());
    expect(find.byType(SignInPage), findsOneWidget);
    await app.signIn(AccountFamily.store);
    expect(find.byType(SignInPage), findsNothing);
    expect(find.byType(ProfilePage), findsOneWidget);
  });

  wholeAppTest('a sign-in that was closed forgets where it was to lead', (app) async {
    await app.browse();
    await app.go(const AppDestination.settings());
    await app.back();
    expect(find.byType(SignInPage), findsNothing);
    await app.signIn(AccountFamily.store);
    expect(find.byType(ProfilePage), findsNothing);
  });

  wholeAppTest('going over to the sign-up and back stays one sign-in', (app) async {
    await app.browse();
    await app.go(const AppDestination.settings());
    app.router.to(const AppDestination.signUp(), replace: true);
    await app.pass();
    expect(find.byType(SignUpPage), findsOneWidget);
    await app.signIn(AccountFamily.store);
    expect(find.byType(SignUpPage), findsNothing);
    expect(find.byType(ProfilePage), findsOneWidget);
  });

  wholeAppTest('the page of a link stays when its session begins, and what led to it is gone', (app) async {
    await app.open();
    await app.go(const AppDestination.signIn());
    await app.go(const AppDestination.signInLink('link-token'));
    expect(find.byType(SignInLinkPage), findsOneWidget);
    expect(find.byType(SignInPage, skipOffstage: false), findsNothing);
    await app.signIn(AccountFamily.store);
    expect(find.byType(SignInLinkPage), findsOneWidget);
  });

  wholeAppTest('a password set by link leads to the sign-in, and that to the page the visitor asked for', (app) async {
    await app.browse();
    await app.go(const AppDestination.settings());
    await app.go(const AppDestination.forgotPassword());
    await app.go(const AppDestination.setPasswordLink('link-token'));
    app.api.reply('POST', '/client/auth/password/reset', null);
    for (final box in [0, 1]) {
      await app.tester.enterText(find.byType(EditableText).at(box), 'Orchard-Lantern-8841');
    }
    await app.tap(find.text('Save password'));
    await app.tap(find.text('Sign in'));
    expect(find.byType(SignInPage), findsOneWidget);

    await app.signIn(AccountFamily.store);
    expect(find.byType(SignInPage, skipOffstage: false), findsNothing);
    expect(find.byType(ProfilePage), findsOneWidget);
    await app.back();
    expect(app.tab, AppTab.home);
  });

  wholeAppTest('a spent link leads to a new one, which takes the place of every page on that way', (app) async {
    await app.browse();
    await app.go(const AppDestination.settings());
    await app.go(const AppDestination.signInLink('link-token'));
    app.api
      ..problem('POST', '/store/v1/auth/verify', 410, 'TOKEN_INVALID')
      ..reply('POST', '/store/v1/auth/magic-link', null);
    await app.tap(find.text('Sign in to IMEI-HUB'));
    await app.tap(find.text('Request a new link'));
    expect(find.byType(LinkRequestPage), findsOneWidget);
    expect(find.byType(SignInLinkPage, skipOffstage: false), findsNothing);
    await app.tester.enterText(find.byType(EditableText), 'daniel@example.com');
    await app.tap(find.text('Email me the link'));
    expect(find.byType(LinkSentPage), findsOneWidget);

    await app.go(const AppDestination.signInLink('new-token'));
    _opensByLink(app);
    await app.tap(find.text('Sign in to IMEI-HUB'));
    expect(find.byType(ProfilePage), findsOneWidget, reason: 'what the visitor wanted from the start');
    for (final page in [SignInLinkPage, LinkSentPage, LinkRequestPage, SignInPage]) {
      expect(find.byType(page, skipOffstage: false), findsNothing);
    }
    await app.back();
    expect(app.tab, AppTab.home);
  });

  wholeAppTest('an unfinished sign-up whose session ends leads to the sign-in, which closes when it is done', (
    app,
  ) async {
    await app.open();
    await app.go(const AppDestination.signInLink('link-token'));
    _opensByLink(app, unfinished: true);
    await app.tap(find.text('Sign in to IMEI-HUB'));
    expect(find.byType(FinishSignUpPage), findsOneWidget);
    app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
    await app.pass();
    expect(find.byType(SignInPage), findsOneWidget);
    expect(find.byType(FinishSignUpPage, skipOffstage: false), findsNothing);

    await app.signIn(AccountFamily.store);
    expect(find.byType(SignInPage, skipOffstage: false), findsNothing);
    expect(app.tab, AppTab.home);
  });

  wholeAppTest('a sign-in link opens the page the visitor asked for, once its own page is closed', (app) async {
    await app.browse();
    await app.go(const AppDestination.settings());
    await app.go(const AppDestination.signInLink('link-token'));
    _opensByLink(app, claimedOrders: 1);
    await app.tap(find.text('Sign in to IMEI-HUB'));
    expect(find.byType(SignInLinkPage), findsOneWidget);
    expect(find.byType(ProfilePage, skipOffstage: false), findsNothing);
    await app.back();
    expect(find.byType(SignInLinkPage), findsNothing);
    expect(find.byType(ProfilePage), findsOneWidget);
  });

  wholeAppTest('a sign-in link that asks for a code opens the page the visitor asked for', (app) async {
    await app.browse();
    await app.go(const AppDestination.settings());
    await app.go(const AppDestination.signInLink('link-token'));
    app.session.pending(SignInStep.code);
    await app.pass();
    expect(find.byType(TwoStepPage), findsOneWidget);
    app.tester.element(find.byType(SignInLinkPage, skipOffstage: false)).leavePage();
    await app.pass();
    expect(find.byType(TwoStepPage), findsOneWidget);
    await app.signIn(AccountFamily.store);
    expect(find.byType(ProfilePage), findsOneWidget);
  });

  wholeAppTest('a link that signed nobody in forgets what the visitor asked for', (app) async {
    await app.browse();
    await app.go(const AppDestination.settings());
    await app.go(const AppDestination.signInLink('link-token'));
    await app.back();
    await app.signIn(AccountFamily.store);
    expect(find.byType(ProfilePage), findsNothing);
  });

  wholeAppTest('a sign-in link whose code was not given forgets what the visitor asked for', (app) async {
    await app.browse();
    await app.go(const AppDestination.settings());
    await app.go(const AppDestination.signInLink('link-token'));
    app.session.pending(SignInStep.code);
    await app.pass();
    app.tester.element(find.byType(SignInLinkPage, skipOffstage: false)).leavePage();
    await app.pass();
    app.api.reply('POST', '/client/auth/logout', null);
    await app.tester.runAsync(app.session.signOut);
    await app.pass();
    expect(app.tab, AppTab.home);
    await app.signIn(AccountFamily.store);
    expect(find.byType(ProfilePage), findsNothing);
  });

  wholeAppTest('the page of a sign-in step comes and goes with the session', (app) async {
    await app.open();
    await app.go(const AppDestination.settings());
    final session = app.session..pending(SignInStep.code);
    await app.pass();
    expect(find.byType(TwoStepPage), findsOneWidget);

    app.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    await app.tester.runAsync(session.signOut);
    await app.pass();
    expect(find.byType(TwoStepPage), findsNothing);
    expect(find.byType(SignInPage), findsOneWidget);
    expect(find.byType(Notice), findsNothing, reason: 'the person went back, nothing expired');

    session.pending(SignInStep.newPassword);
    await app.pass();
    expect(find.byType(NewPasswordPage), findsOneWidget);
    await app.signIn(AccountFamily.store);
    expect(find.byType(NewPasswordPage), findsNothing);
    expect(find.byType(SignInPage), findsNothing);
    expect(find.byType(ProfilePage), findsOneWidget);
  });

  wholeAppTest('a temporary password comes before every page of the account, and only before those', (app) async {
    await app.open();
    await app.signIn(AccountFamily.client, account: {'mustChangePassword': true});
    for (final (destination, asks) in const [
      (AppDestination.invoices(), true),
      (AppDestination.security(), true),
      (AppDestination.order('2481'), true),
      (AppDestination.account(), false),
      (AppDestination.support(), false),
    ]) {
      await app.go(destination);
      expect(find.byType(PasswordPage), asks ? findsOneWidget : findsNothing, reason: '$destination');
      await app.go(const AppDestination.home());
    }
    await app.go(const AppDestination.wallet());
    await app.tap(find.text('Set your password'));
    expect(find.byType(PasswordPage), findsOneWidget);
  });

  wholeAppTest('an account that signs out leaves every page behind', (app) async {
    await app.open(family: AccountFamily.client);
    await app.go(const AppDestination.invoices());
    expect(find.byType(InvoicesPage), findsOneWidget);
    app.api.reply('POST', '/client/auth/logout', null);
    await app.tester.runAsync(() => app.session.signOut());
    await app.pass();
    expect(app.container.read(sessionControllerProvider), isA<SignedOut>());
    expect(find.byType(InvoicesPage), findsNothing);
    expect(find.byType(WelcomePage), findsOneWidget);
  });

  wholeAppTest('a second tap does not open the page twice', (app) async {
    await app.open(family: AccountFamily.client);
    app.router
      ..to(const AppDestination.invoices())
      ..to(const AppDestination.invoices());
    await app.pass();
    await app.back();
    expect(find.byType(InvoicesPage), findsNothing);
  });
}
