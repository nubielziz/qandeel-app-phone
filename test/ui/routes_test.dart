import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/app.dart';
import 'package:imei_hub/app/ui/common/media_image.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/device/file_choice.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/navigation/app_routes.dart';
import 'package:imei_hub/app/ui/navigation/app_stage.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/navigation/site_address.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/app_link.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/account/presentation/password_page.dart';
import 'package:imei_hub/features/account/presentation/profile_page.dart';
import 'package:imei_hub/features/auth/presentation/new_password_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_link_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_up_page.dart';
import 'package:imei_hub/features/auth/presentation/two_step_page.dart';
import 'package:imei_hub/features/invoices/presentation/invoices_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/session/presentation/welcome_page.dart';
import 'package:material_ui/material_ui.dart';

import '../support/contract.dart';
import '../support/fake_api.dart';
import '../support/test_app.dart';
import 'support/live.dart';
import 'support/pump.dart';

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

  late TestApp app;
  late AppRouter router;
  setUp(() {
    app = TestApp(
      clock: () => testNow,
      overrides: [
        mediaPicturesProvider.overrideWithValue((_) => const AssetImage('assets/images/brands/apple.webp')),
        phoneProvider.overrideWithValue(FakePhone()),
        ownerCheckProvider.overrideWithValue(FakeOwnerCheck()),
        fileChoiceProvider.overrideWithValue(FakeFileChoice()),
        securityWidgetProvider.overrideWithValue(FakeSecurityWidget()),
      ],
    );
    // Whatever a page reads is answered with the contract's own example. The account itself comes with the sign-in.
    for (final route in contractRoutes) {
      if (route.method == 'GET' && route.example != null && !route.path.endsWith('/me')) {
        app.api.example(route.method, route.path);
      }
    }
  });

  Future<void> pass(WidgetTester tester, [int milliseconds = 700]) async {
    await tester.runAsync(pumpEventQueue);
    for (var i = 0; i < milliseconds; i += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(WidgetTester tester, {AccountFamily? family}) async {
    usePhone(tester);
    app.container.read(sessionControllerProvider);
    await tester.pumpWidget(UncontrolledProviderScope(container: app.container, child: const ImeiHubApp()));
    router = app.container.read(appRouterProvider);
    if (family != null) await tester.runAsync(() => app.signIn(family));
    await pass(tester, 1400);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    app.container.dispose();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> go(WidgetTester tester, AppDestination destination) async {
    router.to(destination);
    await pass(tester);
  }

  Future<void> signIn(WidgetTester tester, AccountFamily family) async {
    await tester.runAsync(() => app.signIn(family));
    await pass(tester);
  }

  AppTab tab(WidgetTester tester) => tester.widget<AppNavigationBar>(find.byType(AppNavigationBar)).tab;

  for (final family in [null, ...AccountFamily.values]) {
    testWidgets('every destination opens for ${family?.name ?? 'a visitor'} and leads back', (tester) async {
      await open(tester, family: family);
      if (family == null) app.container.read(entranceProvider.notifier).browse();
      await pass(tester);
      for (final destination in _destinations) {
        await go(tester, destination);
        expect(tester.takeException(), isNull, reason: '$destination');
        await go(tester, const AppDestination.home());
        expect(tab(tester), AppTab.home, reason: '$destination');
      }
      await close(tester);
    });
  }

  testWidgets('a visitor signs in on the way to a page of the account, and then is there', (tester) async {
    await open(tester);
    expect(find.byType(WelcomePage), findsOneWidget);
    await go(tester, const AppDestination.settings());
    expect(find.byType(SignInPage), findsOneWidget);
    await signIn(tester, AccountFamily.store);
    expect(find.byType(SignInPage), findsNothing);
    expect(find.byType(ProfilePage), findsOneWidget);
    await close(tester);
  });

  testWidgets('a sign-in that was closed forgets where it was to lead', (tester) async {
    await open(tester);
    app.container.read(entranceProvider.notifier).browse();
    await pass(tester);
    await go(tester, const AppDestination.settings());
    unawaited(tester.state<NavigatorState>(find.byType(Navigator)).maybePop());
    await pass(tester);
    expect(find.byType(SignInPage), findsNothing);
    await signIn(tester, AccountFamily.store);
    expect(find.byType(ProfilePage), findsNothing);
    await close(tester);
  });

  testWidgets('going over to the sign-up and back stays one sign-in', (tester) async {
    await open(tester);
    app.container.read(entranceProvider.notifier).browse();
    await pass(tester);
    await go(tester, const AppDestination.settings());
    router.to(const AppDestination.signUp(), replace: true);
    await pass(tester);
    expect(find.byType(SignUpPage), findsOneWidget);
    await signIn(tester, AccountFamily.store);
    expect(find.byType(SignUpPage), findsNothing);
    expect(find.byType(ProfilePage), findsOneWidget);
    await close(tester);
  });

  testWidgets('the page of a link stays when its session begins, and what led to it is gone', (tester) async {
    await open(tester);
    await go(tester, const AppDestination.signIn());
    await go(tester, const AppDestination.signInLink('link-token'));
    expect(find.byType(SignInLinkPage), findsOneWidget);
    expect(find.byType(SignInPage, skipOffstage: false), findsNothing);
    await signIn(tester, AccountFamily.store);
    expect(find.byType(SignInLinkPage), findsOneWidget);
    await close(tester);
  });

  testWidgets('the page of a sign-in step comes and goes with the session', (tester) async {
    await open(tester);
    await go(tester, const AppDestination.settings());
    final session = app.container.read(sessionControllerProvider.notifier)..pending(SignInStep.code);
    await pass(tester);
    expect(find.byType(TwoStepPage), findsOneWidget);

    app.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    await tester.runAsync(session.signOut);
    await pass(tester);
    expect(find.byType(TwoStepPage), findsNothing);
    expect(find.byType(SignInPage), findsOneWidget);

    session.pending(SignInStep.newPassword);
    await pass(tester);
    expect(find.byType(NewPasswordPage), findsOneWidget);
    await signIn(tester, AccountFamily.store);
    expect(find.byType(NewPasswordPage), findsNothing);
    expect(find.byType(SignInPage), findsNothing);
    expect(find.byType(ProfilePage), findsOneWidget);
    await close(tester);
  });

  testWidgets('a temporary password comes before every page of the account, and only before those', (tester) async {
    await open(tester);
    await tester.runAsync(() => app.signIn(AccountFamily.client, account: {'mustChangePassword': true}));
    await pass(tester);
    for (final (destination, asks) in const [
      (AppDestination.invoices(), true),
      (AppDestination.security(), true),
      (AppDestination.order('2481'), true),
      (AppDestination.account(), false),
      (AppDestination.support(), false),
    ]) {
      await go(tester, destination);
      expect(find.byType(PasswordPage), asks ? findsOneWidget : findsNothing, reason: '$destination');
      await go(tester, const AppDestination.home());
    }
    await go(tester, const AppDestination.wallet());
    await tester.tap(find.text('Set your password'));
    await pass(tester);
    expect(find.byType(PasswordPage), findsOneWidget);
    await close(tester);
  });

  testWidgets('an account that signs out leaves every page behind', (tester) async {
    await open(tester, family: AccountFamily.client);
    await go(tester, const AppDestination.invoices());
    expect(find.byType(InvoicesPage), findsOneWidget);
    app.api.reply('POST', '/client/auth/logout', null);
    await tester.runAsync(() => app.container.read(sessionControllerProvider.notifier).signOut());
    await pass(tester);
    expect(app.container.read(sessionControllerProvider), isA<SignedOut>());
    expect(find.byType(InvoicesPage), findsNothing);
    expect(find.byType(WelcomePage), findsOneWidget);
    await close(tester);
  });

  testWidgets('a second tap does not open the page twice', (tester) async {
    await open(tester, family: AccountFamily.client);
    router
      ..to(const AppDestination.invoices())
      ..to(const AppDestination.invoices());
    await pass(tester);
    unawaited(tester.state<NavigatorState>(find.byType(Navigator)).maybePop());
    await pass(tester);
    expect(find.byType(InvoicesPage), findsNothing);
    await close(tester);
  });
}
