import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/motion/seen.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/cards.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/parts/voice_wave.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/catalog/presentation/home_head.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import '../support/spoken.dart';
import 'home_answers.dart';

final Finder page = find.byType(ListView).first;

/// Drags the page up by [distance]; a drag loses the first pixels until it counts as one.
Future<void> scrollBy(LiveScreen screen, double distance) async {
  final finger = await screen.tester.startGesture(screen.tester.getCenter(page) + const Offset(0, 60));
  await finger.moveBy(Offset(0, distance > 0 ? -kDragSlopDefault : kDragSlopDefault));
  await finger.moveBy(Offset(0, -distance));
  // It rests before it leaves, so that the page does not fly on.
  await screen.pass(200);
  await finger.up();
  await screen.pass(600);
}

/// A tap on something in sight. Scrolling to it first, as [LiveScreen.tap] does, would put it under the bar.
Future<void> press(LiveScreen screen, Finder finder) async {
  await screen.tester.tap(finder);
  await screen.pass();
}

/// What was sent to routes of an account.
Iterable<String> privateRequests(LiveScreen screen) => screen.api.requests
    .map((request) => request.path)
    .where((path) => path.startsWith('/client') || path.startsWith('/store/v1/me/'));

void main() {
  setUpAll(loadAppFont);

  group('pictures', () {
    screenPictures(
      'home_merchant',
      prepare: (screen) async {
        answerShop(screen.api);
        await signInMerchant(screen);
      },
      page: () => homeInShell(runningOrders: 2),
    );

    screenPictures(
      'home_scrolled',
      prepare: (screen) async {
        answerShop(screen.api);
        await signInMerchant(screen);
      },
      page: () => homeInShell(runningOrders: 2),
      after: (screen) => scrollBy(screen, 701),
    );

    screenPictures(
      'home_customer',
      prepare: (screen) async {
        answerShop(screen.api, banners: const []);
        await signInCustomer(screen);
        await leaveCheckout(screen, owner: 114);
      },
      page: homeInShell,
    );

    screenPictures(
      'home_visitor',
      height: 2650,
      prepare: (screen) async => answerShop(
        screen.api,
        sections: [
          ...usualSections,
          voiceSectionJson,
          sectionJson(
            3,
            'Offers',
            subtitle: 'Until the end of the year',
            images: [
              bannerJson(31, 'Unlock any iPhone', link: '/services', picture: 3),
              bannerJson(32, 'Rent a tool'),
            ],
          ),
        ],
      ),
      page: homeInShell,
    );

    screenPictures(
      'home_unreachable',
      prepare: (screen) async {
        answerShop(screen.api);
        await leaveAccountUnread(screen);
      },
      page: homeInShell,
    );

    screenPictures('home_offline', prepare: (screen) async => answerNothing(screen.api), page: homeInShell);

    screenPictures(
      'home_loading',
      prepare: (screen) async {
        answerNothing(screen.api, answer: neverAnswers);
        await signInMerchant(screen, fails: neverAnswers);
      },
      page: homeInShell,
    );
  });

  group('the head', () {
    testScreen('leads to every page it names', (screen) async {
      answerShop(screen.api);
      await signInMerchant(screen);
      await screen.show(homeInShell());

      await press(screen, find.bySemanticsLabel('Notifications, 3 unread'));
      await press(screen, find.bySemanticsLabel('Account'));
      await press(screen, find.text(r'$3,193.85').first);
      await press(screen, find.text('Add funds'));
      await press(screen, find.byType(RunningOrderCard).first);
      expect(screen.routes.visited, const [
        AppDestination.notifications(),
        AppDestination.account(),
        AppDestination.wallet(),
        AppDestination.addFunds(),
        AppDestination.order('2481'),
      ]);

      await press(screen, find.text('Search or enter an IMEI'));
      expect(screen.routes.searches, ['']);
    });

    testScreen('is read out before the page under it', (screen) async {
      answerShop(screen.api);
      await signInMerchant(screen);
      await screen.show(homeInShell());
      expect(readInOrder(screen.tester).take(4), [
        'Home',
        'Notifications, 3 unread',
        'Account',
        contains('Available balance'),
      ]);
    });

    testScreen('shows the running orders of a merchant only', (screen) async {
      answerShop(screen.api);
      await signInMerchant(screen);
      await screen.show(homeInShell());

      expect(find.byType(RunningOrderCard), findsNWidgets(2));
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Vodafone UK iPhone Unlock'), findsNothing);
      expect(screen.api.sent('GET', '/client/orders').single.query['status'], ['pending', 'processing']);
      expect(screen.api.requests.where((request) => request.path == '/store/v1/me/orders'), isEmpty);
    });

    testScreen('an order with a status of a newer API runs for a merchant too, also beside the ring', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      answerShop(screen.api);
      await signInMerchant(
        screen,
        orders: [
          merchantOrder(2483, 'Blacklist check', status: 'on_hold'),
          merchantOrder(2481, 'iCloud Clean / Lost Check'),
          merchantOrder(2479, 'Vodafone UK iPhone Unlock', status: 'rejected'),
        ],
      );
      await screen.show(homeInShell());
      expect(find.byType(RunningOrderCard), findsNWidgets(2));
      expect(find.text('In progress'), findsOneWidget);

      await scrollBy(screen, 700);
      expect(find.bySemanticsLabel('2 live orders'), findsOneWidget);
      semantics.dispose();
    });

    testScreen('shrinks into a bar and opens again', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      answerShop(screen.api);
      await signInMerchant(screen);
      await screen.show(homeInShell());
      expect(find.bySemanticsLabel('2 live orders'), findsNothing);
      expect(find.bySemanticsLabel('Search'), findsNothing);

      await scrollBy(screen, 700);
      expect(find.bySemanticsLabel('Account'), findsNothing);
      expect(screen.tester.getSize(find.byType(HomeBar)).height, 100);
      await screen.tester.tap(find.bySemanticsLabel('2 live orders'));
      await screen.tester.tap(find.bySemanticsLabel('Search'));
      await screen.tester.tap(
        find.descendant(of: find.byType(HomeBar), matching: find.bySemanticsLabel(RegExp('Available balance'))),
      );
      await screen.pass();
      expect(screen.routes.visited, const [AppDestination.orders(), AppDestination.wallet()]);
      expect(screen.routes.searches, ['']);

      await scrollBy(screen, -700);
      expect(find.bySemanticsLabel('Account'), findsOneWidget);
      expect(find.bySemanticsLabel('2 live orders'), findsNothing);
      semantics.dispose();
    });

    testScreen('the small ring shows the stage of another order at once', (screen) async {
      answerShop(screen.api);
      await signInMerchant(screen);
      await screen.show(homeInShell());
      await scrollBy(screen, 700);
      double travelled() => screen.tester
          .widget<Orbit>(find.descendant(of: find.byType(HomeBar), matching: find.byType(Orbit)))
          .value
          .value
          .travelled;
      expect(travelled(), OrbitStage.processing.travelled);

      await signInMerchant(screen, orders: [merchantOrder(2482, 'Griffin-Unlocker', status: 'pending')]);
      await screen.tester.runAsync(screen.container.read(merchantOrdersInProgressProvider.notifier).refresh);
      await screen.tester.pump(const Duration(milliseconds: 80));
      expect(travelled(), OrbitStage.pending.travelled);

      await signInMerchant(screen, orders: [merchantOrder(2482, 'Griffin-Unlocker')]);
      await screen.tester.runAsync(screen.container.read(merchantOrdersInProgressProvider.notifier).refresh);
      await screen.tester.pump();
      await screen.tester.pump(const Duration(milliseconds: 200));
      expect(travelled(), inExclusiveRange(OrbitStage.pending.travelled, OrbitStage.processing.travelled));
    });

    testScreen('its ground keeps to its size on a page shorter than the screen', (screen) async {
      double groundOf() =>
          screen.tester.getSize(find.descendant(of: find.byType(HomeHead), matching: find.byType(Stage)).first).height;
      double headOf() => screen.tester.getSize(find.byType(HomeHead)).height - HomeStage.overhang;
      answerNothing(screen.api);
      await screen.show(homeInShell());
      final visitor = headOf();
      expect(groundOf(), visitor);

      await signInMerchant(screen);
      screen.api.reply('POST', '/client/auth/logout', null);
      await screen.settle();
      expect(headOf(), greaterThan(visitor));
      expect(groundOf(), headOf());

      await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
      await screen.settle();
      expect(headOf(), visitor);
      expect(groundOf(), visitor);
    }, size: const Size(412, 1200));

    testScreen('without a balance the bar changes when the search box reaches it', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      answerShop(screen.api);
      await signInCustomer(screen, wallet: {'enabled': false, 'balance': '0.0000', 'available': '0.0000'});
      await screen.show(homeInShell());

      await scrollBy(screen, 40);
      expect(find.bySemanticsLabel('Search'), findsNothing);
      await scrollBy(screen, 300);
      expect(find.bySemanticsLabel('Search'), findsOneWidget);
      expect(find.bySemanticsLabel('1 live order'), findsOneWidget);
      semantics.dispose();
    });

    testScreen('a hidden balance shows itself on a tap and leads nowhere', (screen) async {
      answerShop(screen.api);
      await signInMerchant(screen);
      screen.container
        ..read(phoneSettingsProvider)
        ..read(phoneSettingsProvider.notifier).change((settings) => settings.copyWith(hideBalance: true));
      await screen.show(homeInShell());
      expect(find.text(r'$3,193.85'), findsNothing);

      await press(screen, find.bySemanticsLabel('Balance hidden. Show it'));
      expect(find.text(r'$3,193.85').hitTestable(), findsOneWidget);
      expect(screen.routes.visited, isEmpty);
    });

    testScreen('a visitor can sign in or create an account, and nothing private is asked for', (screen) async {
      answerShop(screen.api);
      await screen.show(homeInShell());

      expect(find.text('Available balance'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Notifications')), findsNothing);
      await press(screen, find.text('Sign in'));
      await press(screen, find.text('Create account'));
      expect(screen.routes.visited, const [AppDestination.signIn(), AppDestination.signUp()]);
      expect(privateRequests(screen), isEmpty);
    });

    testScreen('a customer without a store balance sees none', (screen) async {
      answerShop(screen.api);
      await signInCustomer(screen, wallet: {'enabled': false, 'balance': '0.0000', 'available': '0.0000'});
      await screen.show(homeInShell());

      expect(find.text('Available balance'), findsNothing);
      expect(find.text('Add funds'), findsNothing);
      expect(find.byType(RunningOrderCard), findsOneWidget);
    });

    testScreen('a balance that is switched off but holds something stays, without "Add funds"', (screen) async {
      answerShop(screen.api);
      await signInCustomer(screen, wallet: {'enabled': false});
      await screen.show(homeInShell());

      expect(find.text('Available balance'), findsOneWidget);
      expect(find.text('Add funds'), findsNothing);
    });

    testScreen('the running orders of a customer open by their token and ignore the filter of the Orders tab', (
      screen,
    ) async {
      answerShop(screen.api);
      await signInCustomer(
        screen,
        orders: [
          retailOrder(4021, 'Vodafone UK iPhone Unlock', token: orderToken),
          retailOrder(4020, 'iCloud Clean / Lost Check', status: 'completed', token: 'done'),
          // It has no page.
          retailOrder(4019, 'Samsung code', status: 'pending'),
        ],
      );
      screen.container
        ..listen(retailOrderStatusesProvider, (_, _) {})
        ..read(retailOrderStatusesProvider.notifier).choose({OrderStatus.completed});
      await screen.show(homeInShell());

      expect(screen.api.sent('GET', '/store/v1/me/orders').single.query['status'], ['pending', 'processing']);
      expect(find.byType(RunningOrderCard), findsOneWidget);
      await press(screen, find.byType(RunningOrderCard));
      expect(screen.routes.visited, const [AppDestination.order(orderToken)]);
      expect(find.textContaining(orderToken), findsNothing);
      expect(privateRequests(screen).where((path) => path.startsWith('/client')), isEmpty);

      final semantics = screen.tester.ensureSemantics();
      await scrollBy(screen, 700);
      expect(find.bySemanticsLabel('2 live orders'), findsOneWidget);
      semantics.dispose();
    });

    testScreen('nothing of an account stays after a sign-out', (screen) async {
      answerShop(screen.api);
      await signInMerchant(screen);
      screen.api.reply('POST', '/client/auth/logout', null);
      await screen.show(homeInShell());
      expect(find.byType(RunningOrderCard), findsNWidgets(2));

      await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
      await screen.pass();
      expect(find.byType(RunningOrderCard), findsNothing);
      expect(find.text(r'$3,193.85'), findsNothing);
      expect(find.text('Sign in'), findsOneWidget);
    });
  });

  group('the unfinished checkout', () {
    testScreen('is offered to the customer who left it', (screen) async {
      answerShop(screen.api);
      await signInCustomer(screen);
      await leaveCheckout(screen, owner: 114);
      await screen.show(homeInShell());

      await press(screen, find.text('Continue your checkout'));
      expect(screen.routes.visited, const [AppDestination.checkoutResume(checkoutToken)]);
      expect(find.textContaining(checkoutToken), findsNothing);
    });

    testScreen('is offered to a visitor and goes when it is over', (screen) async {
      answerShop(screen.api);
      await screen.show(homeInShell());
      expect(find.text('Continue your checkout'), findsNothing);

      await leaveCheckout(screen);
      await screen.pass();
      expect(find.text('Continue your checkout'), findsOneWidget);

      await forgetCheckout(screen);
      await screen.pass();
      expect(find.text('Continue your checkout'), findsNothing);
    });

    testScreen('is never offered to a merchant', (screen) async {
      answerShop(screen.api);
      await signInMerchant(screen);
      await leaveCheckout(screen, owner: 12);
      await screen.show(homeInShell());
      expect(find.text('Continue your checkout'), findsNothing);
    });
  });

  group('what the shop shows', () {
    testScreen('leads where the staff sends it', (screen) async {
      answerShop(screen.api);
      await screen.show(homeInShell());

      await screen.tap(find.text('Server'));
      await screen.tap(find.bySemanticsLabel('SamsTool Online, one month access'));
      await screen.tap(find.bySemanticsLabel('OumseGsm ToolPro, HOT'));
      await screen.tap(find.text('View all').first);
      await screen.settle();
      await screen.tap(find.text('OumseGsm ToolPro').last);
      expect(screen.routes.visited, const [
        AppDestination.services(types: ['server']),
        AppDestination.services(types: ['server']),
        AppDestination.services(categories: ['3-group']),
        AppDestination.services(categories: ['3-group']),
      ]);

      await scrollBy(screen, 700);
      await screen.tap(find.text('Pixel Utility Tool - [1 Year Activation]'));
      final opened = screen.routes.services.single;
      expect((opened.service.id, opened.heroTag), (12, ('home 1', 12)));
      await screen.tap(find.text('View all').last);
      expect(screen.routes.visited.last, const AppDestination.services(sort: 'newest'));
    }, size: const Size(412, 1400));

    for (final (size, text) in [(designPhone, 1.0), (smallPhone, 1.0), (smallPhone, 2.0)]) {
      testScreen(
        'calls a kind of services as the staff does, on $size with text $text',
        (screen) async {
          answerShop(screen.api, names: {'imei': 'iPhone and iPad checks!!', 'server': 'Tools'});
          await screen.show(homeInShell());
          await Scrollable.ensureVisible(screen.tester.element(find.text('Tools')), alignment: 0.5);
          await screen.pass();
          expect(find.text('iPhone and iPad checks!!'), findsOneWidget);
          expect(find.text('IMEI'), findsNothing);
          expect(find.text('Server'), findsNothing);
          expect(find.text('Remote'), findsOneWidget, reason: 'without a name of the staff the app has its own');
          await press(screen, find.text('Tools'));
          expect(screen.routes.visited, const [
            AppDestination.services(types: ['server']),
          ]);
        },
        size: size,
        text: text,
      );
    }

    testScreen('a banner turns with a swipe and the dots follow', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      answerShop(screen.api);
      await screen.show(homeInShell());
      expect(find.bySemanticsLabel('Banner 1 of 3'), findsOneWidget);

      final row = find.bySemanticsLabel('SamsTool Online, one month access');
      final start = screen.tester.getTopLeft(row).dx;
      await screen.tester.fling(row, const Offset(-120, 0), 800);
      await screen.pass(1500);
      expect(find.bySemanticsLabel('Banner 2 of 3'), findsOneWidget);
      // The next one stands where the first one stood.
      final second = find.bySemanticsLabel('EFT Pro Tool, instant rent for 6 hours');
      expect(screen.tester.getTopLeft(second).dx, moreOrLessEquals(start, epsilon: 0.5));

      await screen.tester.fling(second, const Offset(-120, 0), 800);
      await screen.pass(1500);
      expect(find.bySemanticsLabel('Banner 3 of 3'), findsOneWidget);
      semantics.dispose();
    });

    testScreen('banners that all fit on the screen stay at the first', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      answerShop(screen.api, banners: [bannerJson(1, 'SamsTool Online'), bannerJson(2, 'EFT Pro Tool')]);
      await screen.show(homeInShell());
      expect(find.bySemanticsLabel('Banner 1 of 2'), findsOneWidget);
      semantics.dispose();
    }, size: const Size(1280, 800));

    testScreen('a banner without a link takes no tap, and one alone has no dots', (screen) async {
      answerShop(screen.api, banners: [bannerJson(2, 'EFT Pro Tool')]);
      await screen.show(homeInShell());

      expect(find.bySemanticsLabel(RegExp('Banner')), findsNothing);
      await screen.tester.tap(find.bySemanticsLabel('EFT Pro Tool'), warnIfMissed: false);
      await screen.pass();
      expect(screen.routes.visited, isEmpty);
    });

    testScreen('a merchant sees the own prices', (screen) async {
      answerShop(screen.api);
      await signInMerchant(screen);
      await screen.show(homeInShell());
      await scrollBy(screen, 700);

      expect(find.text(r'$11.50'), findsOneWidget);
      expect(find.text(r'$43.30'), findsNothing);
    });

    testScreen('the bot opens in Telegram, and a phone without it says so', (screen) async {
      answerShop(screen.api, sections: [voiceSectionJson]);
      await screen.show(homeInShell());
      await scrollBy(screen, 700);

      await screen.tap(find.text('Open the bot'));
      expect(screen.app.launcher.outside, [Uri.parse('https://t.me/ExampleShopBot')]);
      expect(find.text('Telegram could not be opened.'), findsNothing);

      screen.app.launcher.succeeds = false;
      await screen.tap(find.text('Open the bot'));
      expect(find.text('Telegram could not be opened.'), findsOneWidget);
    });
  });

  group('the voice example', () {
    String example(String key) =>
        (((voiceSectionJson['voiceSearch']! as Map<String, Object?>)['examples']! as List<Object?>).first!
                as Map<String, Object?>)[key]!
            as String;

    testScreen('has its answer to read before the voice was heard', (screen) async {
      answerShop(screen.api, sections: [voiceSectionJson]);
      final understood = example('understood');
      await screen.show(homeInShell());
      await screen.tester.scrollUntilVisible(find.text(understood), 200, scrollable: find.byType(Scrollable).first);
      for (final fade in screen.tester.widgetList<FadeTransition>(
        find.ancestor(of: find.text(understood), matching: find.byType(FadeTransition)),
      )) {
        expect(fade.opacity.value, 1);
      }
      await screen.pass(2500);
    });

    testScreen('is not heard behind the navigation bar', (screen) async {
      answerShop(screen.api, sections: [voiceSectionJson]);
      await screen.show(homeInShell());
      await scrollBy(screen, 100);
      double heard() => screen.tester.widget<VoiceWave>(find.byType(VoiceWave, skipOffstage: false)).way.value;
      final said = '\u201c${example('transcript')}\u201d';
      Rect card() => screen.tester.getRect(
        find.ancestor(of: find.text(said, skipOffstage: false), matching: find.byType(PlayOnce, skipOffstage: false)),
      );
      final bar = screen.tester.getRect(find.bySemanticsLabel('Main navigation')).top;
      // Most of it is inside the list, and all of that behind the bar.
      await scrollBy(screen, card().top - bar - 2);
      expect(card().top, inInclusiveRange(bar, designPhone.height - 0.6 * card().height));
      await screen.pass(2500);
      expect(heard(), 0);

      await scrollBy(screen, 200);
      await screen.pass(2500);
      expect(heard(), 1);
    });
  });

  group('failures', () {
    testScreen('a part that fails or is empty is simply not there', (screen) async {
      FakeReply failure(SentRequest _) => problemReply(500, 'INTERNAL_ERROR');
      answerShop(screen.api, sections: const [], bannersFail: failure);
      await signInMerchant(screen, fails: failure);
      await screen.show(homeInShell());

      expect(find.text('Top Categories'), findsOneWidget);
      expect(find.text('Server'), findsOneWidget);
      expect(find.byType(RunningOrderCard), findsNothing);
      expect(find.text('Available balance'), findsNothing);
      expect(find.text('Try again'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Banner')), findsNothing);
    });

    testScreen('a part that is missing for want of a connection is told, and comes with the next try', (screen) async {
      answerShop(screen.api, bannersFail: (_) => FakeReply.unreachable());
      await screen.show(homeInShell());
      expect(find.textContaining('Some of this page is missing'), findsOneWidget);
      expect(find.text('Server'), findsOneWidget);

      answerShop(screen.api);
      await refresh(screen);
      expect(find.textContaining('Some of this page is missing'), findsNothing);
      expect(find.bySemanticsLabel('SamsTool Online, one month access'), findsOneWidget);
    });

    testScreen('offline, "Try again" brings the whole page', (screen) async {
      answerNothing(screen.api);
      await screen.show(homeInShell());
      expect(find.text('You are offline'), findsOneWidget);
      expect(find.text('Server'), findsNothing);
      // The search stays: it says itself that it cannot find.
      expect(find.text('Search or enter an IMEI'), findsOneWidget);

      answerShop(screen.api);
      await screen.tap(find.text('Try again'));
      await screen.settle();
      expect(find.text('You are offline'), findsNothing);
      expect(find.text('Server'), findsOneWidget);
      expect(find.text('Top Categories'), findsOneWidget);
    });

    testScreen('a pull reads every part again, and a failure keeps them', (screen) async {
      answerShop(screen.api);
      await signInMerchant(screen);
      await screen.show(homeInShell());
      const routes = [
        '/store/v1/config',
        '/store/v1/home-banners',
        '/store/v1/categories',
        '/store/v1/home-sections',
        '/client/wallet',
        '/client/orders',
      ];
      int readsOf(String route) => screen.api.sent('GET', route).length;
      final before = {for (final route in routes) route: readsOf(route)};

      await refresh(screen);
      for (final route in routes) {
        expect(readsOf(route), greaterThan(before[route]!), reason: route);
      }

      answerNothing(screen.api);
      await refresh(screen);
      expect(find.text('Could not reach the server. Check your connection and try again.'), findsOneWidget);
      expect(find.text('Server'), findsOneWidget);
      expect(find.text(r'$3,193.85').hitTestable(), findsOneWidget);
    });
  });
}

/// Pulls the page down as far as it takes, and lets go.
Future<void> refresh(LiveScreen screen) async {
  await scrollBy(screen, -260);
  await screen.pass(1000);
}
