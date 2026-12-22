import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/app/ui/theme/theme_choice.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/account/presentation/account_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../common/helpers.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'account_support.dart';

const _resend = '/client/auth/verify-email/resend';

AccountPage _page() => const AccountPage();

void main() {
  setUpAll(loadAppFont);

  screenPictures(
    'account_merchant',
    page: _page,
    height: 1416,
    prepare: (screen) async {
      shopAnswers(screen.api);
      await signInMerchant(screen);
    },
  );
  screenPictures(
    'account_customer',
    page: _page,
    height: 1444,
    prepare: (screen) async {
      shopAnswers(screen.api);
      await signInCustomer(screen);
    },
  );
  screenPictures('account_guest', page: _page, height: 956, prepare: (screen) async => shopAnswers(screen.api));
  // Nothing went well: the numbers failed, the address is not confirmed and its email cannot be sent yet.
  screenPictures(
    'account_trouble',
    page: _page,
    height: 1800,
    prepare: (screen) async {
      shopAnswers(screen.api);
      await signInMerchant(screen, account: const {'emailVerifiedAt': null}, numbers: false);
      screen.api.problem('POST', _resend, 429, 'RATE_LIMITED', headers: const {'retry-after': '600'});
    },
    after: (screen) => screen.tap(find.text('Send the email again')),
  );
  screenPictures(
    'account_unreachable',
    page: _page,
    prepare: (screen) async {
      shopAnswers(screen.api);
      await _loseSession(screen);
    },
  );
  screenPictures(
    'account_sign_out',
    page: _page,
    prepare: (screen) async {
      shopAnswers(screen.api);
      await signInCustomer(screen);
    },
    after: (screen) => screen.tap(find.text('Sign out')),
  );

  testScreen('every row of a merchant leads on', (screen) async {
    shopAnswers(
      screen.api,
      documents: const ['terms', 'cookies'],
      helpCenter: true,
      pages: const [
        {
          'kind': 'static',
          'slug': 'about-us',
          'title': 'About us',
          'seoDescription': '',
          'noindex': false,
          'publishedAt': '2026-10-01T09:00:00.000Z',
          'updatedAt': '2026-10-02T09:00:00.000Z',
        },
        {
          'kind': 'blog',
          'slug': 'how-to-find-your-imei',
          'title': 'How to find your IMEI',
          'seoDescription': '',
          'noindex': false,
          'publishedAt': '2026-10-01T09:00:00.000Z',
          'updatedAt': '2026-10-02T09:00:00.000Z',
        },
      ],
    );
    await signInMerchant(screen);
    await screen.show(_page());

    for (final (row, destination) in const <(String, AppDestination)>[
      ('Edit profile', AppDestination.settings()),
      ('Total orders', AppDestination.orders()),
      ('Orders', AppDestination.orders()),
      ('Wallet', AppDestination.wallet()),
      ('Invoices', AppDestination.invoices()),
      ('Security', AppDestination.security()),
      ('Notifications', AppDestination.notificationPreferences()),
      ('API keys', AppDestination.apiKeys()),
      ('Telegram', AppDestination.telegram()),
      ('Privacy and data', AppDestination.privacy()),
      ('Support', AppDestination.tickets()),
      ('Help center', AppDestination.helpCentre()),
      ('Terms of service', AppDestination.sitePage('terms')),
      ('Cookie policy', AppDestination.sitePage('cookies')),
      ('About us', AppDestination.sitePage('about-us')),
    ]) {
      await screen.tap(find.text(row));
      expect(screen.routes.visited.last, destination, reason: row);
    }
    // The rows that open the browser say so.
    for (final row in ['Help center', 'Terms of service', 'Cookie policy', 'About us']) {
      final end = find.descendant(of: find.widgetWithText(LinkRow, row), matching: find.byType(AppIcon)).last;
      expect(screen.tester.widget<AppIcon>(end).icon, LucideIcons.externalLink, reason: row);
    }
    expect(find.text('Become a merchant'), findsNothing);
    // It would change only public prices, and a merchant sees none.
    expect(find.text('Currency'), findsNothing);
    // The blog has its place in the help centre and on the website, and a document that is not in force has none.
    expect(find.text('How to find your IMEI'), findsNothing);
    expect(find.text('Privacy policy'), findsNothing);
  });

  testScreen('a customer finds only what belongs to a customer', (screen) async {
    shopAnswers(screen.api);
    await signInCustomer(screen);
    await screen.show(_page());

    for (final (row, destination) in const <(String, AppDestination)>[
      ('My orders', AppDestination.orders()),
      ('Store balance', AppDestination.wallet()),
      ('Become a merchant', AppDestination.becomeMerchant()),
      ('Security', AppDestination.security()),
      ('Privacy and data', AppDestination.privacy()),
    ]) {
      await screen.tap(find.text(row));
      expect(screen.routes.visited.last, destination, reason: row);
    }
    for (final row in ['Total orders', 'Invoices', 'Notifications', 'API keys']) {
      expect(find.text(row), findsNothing, reason: row);
    }
    // The API refuses these to a customer, so they are not even asked.
    for (final route in ['/client/dashboard', '/client/invoices', '/client/api-keys', '/client/wallet']) {
      expect(screen.api.sent('GET', route), isEmpty, reason: route);
    }
  });

  testScreen('a visitor finds the sign-in, and nothing of an account is read', (screen) async {
    shopAnswers(screen.api);
    await screen.show(_page());

    for (final (row, destination) in const <(String, AppDestination)>[
      ('Sign in', AppDestination.signIn()),
      ('Create account', AppDestination.signUp()),
      ('Become a merchant', AppDestination.becomeMerchant()),
      ('Support', AppDestination.support()),
    ]) {
      await screen.tap(find.text(row));
      expect(screen.routes.visited.last, destination, reason: row);
    }
    expect(find.text('Sign out'), findsNothing);
    expect({for (final request in screen.api.requests) request.path}, {'/store/v1/config', '/store/v1/pages'});
  });

  testScreen('the terms can be read while the shop does not answer', (screen) async {
    screen.api
      ..on('GET', '/store/v1/config', (_) => FakeReply.unreachable())
      ..on('GET', '/store/v1/pages', (_) => FakeReply.unreachable());
    await screen.show(_page());
    for (final row in ['Support', 'Help center', 'Terms of service', 'Privacy policy', 'Refund policy']) {
      expect(find.text(row), findsOneWidget, reason: row);
    }
    // No currency is known, so none can be chosen.
    expect(find.text('Currency'), findsNothing);
  });

  testScreen('a row says nothing where there is nothing to say', (screen) async {
    shopAnswers(screen.api);
    await signInMerchant(
      screen,
      counts: const {'pending': 0, 'processing': 0, 'completed': 0, 'rejected': 0},
      openOrders: 0,
      unpaid: 0,
      telegram: false,
      telegramLinked: false,
      unreadTicket: false,
    );
    await screen.show(_page());

    for (final words in ['running', 'unpaid', 'rejected', 'New reply', 'Telegram']) {
      expect(find.textContaining(words), findsNothing, reason: words);
    }
    expect(find.text('0'), findsNWidgets(4));
  });

  testScreen('an account without a name shows its email address in place of it', (screen) async {
    shopAnswers(screen.api);
    await signInMerchant(screen, account: const {'name': ''});
    await screen.show(_page());
    final title = screen.tester.widget<Text>(find.text('ops@zainmobilehub.example'));
    expect(title.style?.fontSize, AppType.serviceTitle.fontSize);
  });

  testScreen('a store balance the shop does not offer has no row', (screen) async {
    shopAnswers(screen.api);
    await signInCustomer(screen, wallet: const {'enabled': false, 'balance': '0.0000', 'available': '0.0000'});
    await screen.show(_page());
    expect(find.text('Store balance'), findsNothing);
    expect(find.text('My orders'), findsOneWidget);
  });

  testScreen('a hidden balance does not show here either', (screen) async {
    shopAnswers(screen.api);
    await signInMerchant(screen);
    await screen.show(_page());
    expect(find.text(r'$3,193.85'), findsOneWidget);

    screen.container.read(phoneSettingsProvider.notifier).change((settings) => settings.copyWith(hideBalance: true));
    await screen.pass();
    expect(find.text(r'$3,193.85'), findsNothing);
    expect(find.text('Wallet'), findsOneWidget);
  });

  testScreen('numbers that could not be read are read again on a tap', (screen) async {
    shopAnswers(screen.api);
    await signInMerchant(screen, numbers: false);
    await screen.show(_page());
    expect(find.text('We could not load your order numbers.'), findsOneWidget);
    expect(find.text('Orders'), findsOneWidget);

    dashboardAnswers(screen.api);
    await screen.tap(find.text('Try again'));
    expect(find.text('127'), findsOneWidget);
    expect(find.text('2 running'), findsOneWidget);
  });

  testScreen('pulling the page down reads it again and tells a failure', (screen) async {
    shopAnswers(screen.api);
    await signInMerchant(screen);
    await screen.show(_page());

    dashboardAnswers(screen.api, counts: const {'pending': 2, 'processing': 1, 'completed': 119, 'rejected': 6});
    await _pull(screen);
    expect(find.text('128'), findsOneWidget);

    screen.api.on('GET', '/client/dashboard', (_) => FakeReply.unreachable());
    await _pull(screen);
    expect(find.text('128'), findsOneWidget);
    expect(find.text(failureText(const NetworkFailure())), findsOneWidget);
  });

  group('Currency', () {
    testScreen('a visitor chooses it for this phone', (screen) async {
      shopAnswers(screen.api);
      await screen.show(_page());
      await screen.tap(find.text('Currency'));
      await screen.tap(find.text('GBP, British pound'));
      await screen.settle();
      expect(find.text('Prices are now shown in GBP.'), findsOneWidget);
      expect(find.text('GBP, British pound'), findsOneWidget);
      expect(screen.container.read(currencyProvider).value?.code, 'GBP');
    });

    testScreen('is no choice in a shop with one', (screen) async {
      shopAnswers(screen.api, currencies: const ['USD']);
      await screen.show(_page());
      expect(find.text('Preferences'), findsNothing);
      expect(find.text('Appearance'), findsOneWidget);
    });

    testScreen('a customer gets it in the account too', (screen) async {
      shopAnswers(screen.api);
      await signInCustomer(screen);
      _savesProfile(screen);
      await screen.show(_page());
      await screen.tap(find.text('Currency'));
      await screen.tap(find.text('GBP, British pound'));
      await screen.settle();
      expect(screen.api.sent('PATCH', '/store/v1/me').single.body, {'currency': 'GBP'});
      expect(find.text('Prices are now shown in GBP.'), findsOneWidget);
      expect(find.text('GBP, British pound'), findsOneWidget);
    });

    testScreen('a choice that could not be saved goes back', (screen) async {
      shopAnswers(screen.api);
      await signInCustomer(screen);
      screen.api.on('PATCH', '/store/v1/me', (_) => FakeReply.unreachable());
      await screen.show(_page());
      await screen.tap(find.text('Currency'));
      await screen.tap(find.text('GBP, British pound'));
      await screen.settle();
      expect(find.text(failureText(const NetworkFailure())), findsOneWidget);
      expect(find.text('USD, US dollar'), findsOneWidget);
    });

    testScreen('a choice made for an account that is gone changes nothing', (screen) async {
      shopAnswers(screen.api);
      await signInCustomer(screen);
      await screen.show(_page());
      await screen.tap(find.text('Currency'));
      screen.api.reply('POST', '/client/auth/logout', null);
      await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
      await screen.pass();
      await screen.tap(find.text('GBP, British pound'));
      await screen.settle();
      expect(find.text('Prices are now shown in GBP.'), findsNothing);
      expect(find.text('USD, US dollar'), findsOneWidget);
    });

    testScreen('does not bring back another choice that was refused meanwhile', (screen) async {
      shopAnswers(screen.api);
      await signInCustomer(screen);
      final answer = Completer<FakeReply>();
      screen.api.on('PATCH', '/store/v1/me', (_) => answer.future);
      await screen.show(_page());
      await screen.tap(find.text('Marketing emails'));
      await screen.tap(find.text('Currency'));
      answer.complete(FakeReply.unreachable());
      await screen.pass();
      _savesProfile(screen);
      await screen.tap(find.text('GBP, British pound'));
      await screen.settle();
      expect(screen.api.sent('PATCH', '/store/v1/me').last.body, {'currency': 'GBP'});
    });
  });

  testScreen('the marketing choice shows at once, and only the last one counts', (screen) async {
    shopAnswers(screen.api);
    await signInCustomer(screen);
    final answers = <Completer<void>>[];
    _savesProfile(screen, waitFor: () => (answers..add(Completer())).last.future);
    await screen.show(_page());
    bool? shown() => screen.tester.widget<SwitchRow>(find.byType(SwitchRow)).on;

    expect(shown(), isTrue);
    await screen.tap(find.text('Marketing emails'));
    expect(shown(), isFalse);
    // Changed again while the first save is still on its way.
    await screen.tap(find.text('Marketing emails'));
    expect(shown(), isTrue);
    expect(answers, hasLength(1));
    answers.single.complete();
    await screen.pass();
    expect(answers, hasLength(2));
    answers.last.complete();
    await screen.pass();
    expect(
      [for (final request in screen.api.sent('PATCH', '/store/v1/me')) request.body],
      [
        {'marketingOptIn': false},
        {'marketingOptIn': true},
      ],
    );
    expect(shown(), isTrue);
  });

  testScreen('the last choice is saved although the page was closed', (screen) async {
    shopAnswers(screen.api);
    await signInCustomer(screen);
    final answers = <Completer<void>>[];
    _savesProfile(screen, waitFor: () => (answers..add(Completer())).last.future);
    await screen.show(const SizedBox());
    final pages = screen.tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(pages.push(MaterialPageRoute<void>(builder: (_) => _page())));
    await screen.settle();
    await screen.tap(find.text('Marketing emails'));
    await screen.tap(find.text('Marketing emails'));
    pages.pop();
    await screen.settle();
    expect(find.byType(AccountPage), findsNothing);

    answers.single.complete();
    await screen.pass();
    answers.last.complete();
    await screen.pass();
    expect(
      [for (final request in screen.api.sent('PATCH', '/store/v1/me')) request.body],
      [
        {'marketingOptIn': false},
        {'marketingOptIn': true},
      ],
    );
  });

  testScreen('the look of the app is chosen for this phone', (screen) async {
    shopAnswers(screen.api);
    await screen.show(_page());
    await screen.tap(find.text('Dark'));
    expect(screen.container.read(themeChoiceProvider), ThemeMode.dark);
  });

  group('An address that is not confirmed', () {
    Future<void> show(LiveScreen screen) async {
      shopAnswers(screen.api);
      await signInMerchant(screen, account: const {'emailVerifiedAt': null});
      await screen.show(_page());
    }

    testScreen('gets a new email, and the way to the mail app', (screen) async {
      await show(screen);
      screen.api.reply('POST', _resend, null);
      await screen.tap(find.text('Send the email again'));
      expect(
        find.text('A new link is on its way to ops@zainmobilehub.example. Copy it from the email and paste it here.'),
        findsOneWidget,
      );
      expect(find.text('Send the email again'), findsNothing);
      await screen.tap(find.text('Open your mail app'));
      expect(screen.phone.mailAppOpened, 1);
    });

    testScreen('takes the copied link, after the warning about a browser', (screen) async {
      fillClipboard(screen.tester, 'https://shop.example/en/verify-email?token=abc123');
      await show(screen);
      expect(find.textContaining('If you open the link in a browser, sign in there'), findsOneWidget);
      await screen.tap(find.text('Paste the link'));
      expect(screen.routes.visited, [const AppDestination.verifyEmailLink('abc123')]);
    });

    testScreen('is left alone once it was confirmed on the website', (screen) async {
      await show(screen);
      screen.api
        ..problem('POST', _resend, 409, 'CONFLICT')
        ..reply('GET', '/client/auth/me', {
          ...exampleOf('/client/auth/me'),
          'emailVerifiedAt': '2026-11-09T17:40:00.000Z',
        });
      await screen.tap(find.text('Send the email again'));
      await screen.settle();
      expect(find.text('Your email is verified'), findsOneWidget);
      expect(find.text('Confirm your email address'), findsNothing);
    });

    testScreen('is left alone also when the account cannot be read again', (screen) async {
      await show(screen);
      screen.api
        ..problem('POST', _resend, 409, 'CONFLICT')
        ..on('GET', '/client/auth/me', (_) => FakeReply.unreachable());
      await screen.tap(find.text('Send the email again'));
      await screen.settle();
      expect(find.text('Your email is verified'), findsOneWidget);
      expect(find.text('Confirm your email address'), findsNothing);
    });

    testScreen('is looked at again when the person comes back to the app', (screen) async {
      await show(screen);
      screen.api.reply('GET', '/client/auth/me', {
        ...exampleOf('/client/auth/me'),
        'emailVerifiedAt': '2026-11-09T17:40:00.000Z',
      });
      final activity = screen.container.read(appActiveProvider.notifier);
      await screen.tester.runAsync(() async {
        activity
          ..report(active: false)
          ..report(active: true);
        await pumpEventQueue();
      });
      await screen.settle();
      expect(find.text('Confirm your email address'), findsNothing);
    });
  });

  testScreen('an account that cannot be read is tried again', (screen) async {
    shopAnswers(screen.api);
    await _loseSession(screen);
    await screen.show(_page());
    expect(find.text('We could not load your account'), findsOneWidget);
    expect(find.text('Sign in'), findsNothing);
    // It can be the account of a merchant.
    expect(find.text('Become a merchant'), findsNothing);
    expect(find.text('Support'), findsOneWidget);

    customerAnswers(screen.api);
    await screen.tap(find.text('Try again'));
    await screen.settle();
    expect(find.text('Lina Saleh'), findsOneWidget);
  });

  testScreen('pulling the page down tries an account again that could not be read', (screen) async {
    shopAnswers(screen.api);
    await _loseSession(screen);
    await screen.show(_page());
    customerAnswers(screen.api);
    await _pull(screen);
    expect(find.text('Lina Saleh'), findsOneWidget);
  });

  group('Sign out', () {
    Future<void> open(LiveScreen screen) async {
      shopAnswers(screen.api);
      await signInCustomer(screen);
      await screen.show(_page());
      await screen.tap(find.text('Sign out'));
      expect(find.text('Sign out?'), findsOneWidget);
    }

    testScreen('asks first', (screen) async {
      await open(screen);
      await screen.tap(find.text('Stay signed in'));
      await screen.settle();
      expect(find.text('Sign out?'), findsNothing);
      expect(screen.api.sent('POST', '/client/auth/logout'), isEmpty);
      expect(find.text('Lina Saleh'), findsOneWidget);
    });

    testScreen('happens once and leaves nothing of the account', (screen) async {
      await open(screen);
      final answer = Completer<FakeReply>();
      screen.api.on('POST', '/client/auth/logout', (_) => answer.future);
      final button = find.descendant(of: find.byType(SheetMessage), matching: find.text('Sign out'));
      await screen.tap(button);
      await screen.tap(button);
      expect(screen.api.sent('POST', '/client/auth/logout'), hasLength(1));
      answer.complete(FakeReply(204, null));
      await screen.settle();
      expect(find.text('Sign out?'), findsNothing);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.textContaining('Lina'), findsNothing);
      expect(find.text(r'$12.40'), findsNothing);
    });
  });
}

/// The session is stored, but its account cannot be read.
Future<void> _loseSession(LiveScreen screen) async {
  screen.api
    ..on('GET', '/store/v1/me', (_) => FakeReply.unreachable())
    ..on('GET', '/client/auth/me', (_) => FakeReply.unreachable());
  await screen.tester.runAsync(() async {
    await screen.app.storeSession(AccountFamily.store);
    await screen.container.read(sessionControllerProvider.notifier).restore();
  });
}

/// The profile answers what was sent to it.
void _savesProfile(LiveScreen screen, {Future<void> Function()? waitFor}) {
  var profile = customer();
  screen.api.on('PATCH', '/store/v1/me', (request) async {
    await waitFor?.call();
    profile = {...profile, ...request.body! as Map<String, Object?>};
    return FakeReply(200, profile);
  });
}

Future<void> _pull(LiveScreen screen) async {
  await screen.tester.fling(find.text('Account'), const Offset(0, 400), 1200);
  await screen.settle();
}
