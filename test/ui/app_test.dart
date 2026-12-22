import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/app.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/launch/launch_mark.dart';
import 'package:imei_hub/app/ui/launch/launch_page.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/app_stage.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/navigation/shell.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/theme_choice.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/session/presentation/unreachable_page.dart';
import 'package:imei_hub/features/session/presentation/welcome_page.dart';
import 'package:material_ui/material_ui.dart';

import '../support/contract.dart';
import '../support/fake_api.dart';
import '../support/test_app.dart';
import 'support/live.dart';
import 'support/pump.dart';

const _me = '/store/v1/me';

FakeReply _account() => FakeReply(200, contractRoute('GET', _me).example);

TestApp _newApp() => TestApp(overrides: [phoneProvider.overrideWithValue(FakePhone())]);

void main() {
  setUpAll(loadAppFont);

  late TestApp app;
  setUp(() => app = _newApp());

  Future<void> start(WidgetTester tester) =>
      tester.pumpWidget(UncontrolledProviderScope(container: app.container, child: const ImeiHubApp()));

  /// A test of the whole app, which is closed at its end so that nothing of it runs on.
  void appTest(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    app.container.dispose();
    await tester.pump(const Duration(seconds: 1));
  });

  /// Lets answers arrive that are on their way, and the time go by frame by frame.
  Future<void> pass(WidgetTester tester, int milliseconds) async {
    await tester.runAsync(pumpEventQueue);
    for (var i = 0; i < milliseconds; i += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Starts the app and waits until its launch is over and the first page takes a tap.
  Future<void> open(WidgetTester tester) async {
    await start(tester);
    await pass(tester, 2000);
  }

  /// A session is stored, and [answer] is all the API says about it. The app has already asked.
  Future<void> restoring(WidgetTester tester, FutureOr<FakeReply> answer) => tester.runAsync(() async {
    await app.storeSession(AccountFamily.store);
    app.api.on('GET', _me, (_) => answer);
    app.container.read(sessionControllerProvider);
    await pumpEventQueue();
  });

  /// The session is first read here, so that what it starts later keeps the time of the test.
  Future<void> signIn(WidgetTester tester) async {
    app.container.read(sessionControllerProvider);
    await tester.pump();
    await tester.runAsync(() => app.signIn(AccountFamily.store));
  }

  void openPage(WidgetTester tester) => unawaited(
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('A service')))),
  );

  AppTab openTab(WidgetTester tester) => tester.widget<AppNavigationBar>(find.byType(AppNavigationBar)).tab;

  group('launch', () {
    double way(WidgetTester tester) => tester.widget<LaunchMark>(find.byType(LaunchMark)).way.value;

    appTest('waits for the ring when the session is known first', (tester) async {
      usePhone(tester);
      await start(tester);
      expect(way(tester), 0);
      await pass(tester, 600);
      expect(app.container.read(sessionControllerProvider), isA<SignedOut>());
      expect(find.byType(LaunchPage), findsOneWidget);
      expect(find.byType(WelcomePage), findsNothing);
      await pass(tester, 800);
      expect(find.byType(LaunchPage), findsNothing);
      expect(find.byType(WelcomePage), findsOneWidget);
    });

    appTest('keeps the ball going around when the ring is drawn first', (tester) async {
      usePhone(tester);
      final answer = Completer<FakeReply>();
      await restoring(tester, answer.future);
      await start(tester);
      await pass(tester, 3000);
      final before = way(tester);
      await pass(tester, 100);
      expect(way(tester), isNot(before));
      answer.complete(_account());
      await pass(tester, 100);
      expect(find.byType(WelcomePage), findsNothing);
      await pass(tester, 400);
      expect(find.byType(LaunchPage), findsNothing);
      expect(find.byType(Shell), findsOneWidget);
    });

    appTest('stands still without animations and leaves at once', (tester) async {
      usePhone(tester, stillMotion: true);
      final answer = Completer<FakeReply>();
      await restoring(tester, answer.future);
      await open(tester);
      expect(way(tester), 0);
      expect(tester.hasRunningAnimations, isFalse);
      answer.complete(_account());
      await pass(tester, 50);
      await tester.pump();
      expect(find.byType(LaunchPage), findsNothing);
      expect(find.byType(Shell), findsOneWidget);
    });

    appTest('can be closed in the middle of the ring', (tester) async {
      usePhone(tester);
      await start(tester);
      await pass(tester, 300);
      await tester.pumpWidget(const SizedBox());
      await pass(tester, 1000);
      expect(app.container.read(entranceProvider).drawn, isFalse);
    });
  });

  group('without an account', () {
    appTest('Welcome leaves out what leads nowhere', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(themed(WelcomePage(onBrowse: () {})));
      expect(find.text('Create an account'), findsNothing);
      expect(find.text('Sign in'), findsNothing);
      final opened = <String>[];
      await tester.pumpWidget(
        themed(WelcomePage(onBrowse: () {}, onSignUp: () => opened.add('up'), onSignIn: () => opened.add('in'))),
      );
      await pass(tester, 600);
      await tester.tap(find.text('Create an account'));
      await tester.tap(find.text('Sign in'));
      expect(opened, ['up', 'in']);
    });

    appTest('each area says one name, and in the shop the open tab says its own', (tester) async {
      usePhone(tester);
      final semantics = tester.ensureSemantics();
      List<String> names() => [
        for (final node in find.semantics.byFlag(SemanticsFlag.namesRoute).evaluate()) node.label,
      ];
      await open(tester);
      expect(names(), ['Welcome']);
      await tester.tap(find.text('Browse services'));
      await pass(tester, 1000);
      expect(names(), ['Home']);
      await tester.tap(find.bySemanticsLabel('Orders'));
      await pass(tester, 400);
      expect(names(), ['Orders']);
      semantics.dispose();
    });

    for (final (name, page, answer) in [
      ('Welcome', WelcomePage, problemReply(401, 'UNAUTHORIZED')),
      ('the unreachable page', UnreachablePage, FakeReply.unreachable()),
    ]) {
      appTest('$name leads to the tabs, also with the largest text on the smallest phone', (tester) async {
        usePhone(tester, size: smallPhone, text: textSizes.last);
        await restoring(tester, answer);
        await open(tester);
        expect(find.byType(page), findsOneWidget);
        await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -2000));
        await pass(tester, 50);
        await tester.tap(find.text('Browse services'));
        await pass(tester, 1000);
        expect(find.byType(page), findsNothing);
        expect(find.byType(Shell), findsOneWidget);
      });
    }
  });

  appTest('trying again is busy until the answer is there, and works as often as it takes', (tester) async {
    usePhone(tester);
    await restoring(tester, problemReply(500, 'INTERNAL_ERROR'));
    await open(tester);
    expect(find.text('Something went wrong on our side. Try again in a moment.'), findsOneWidget);

    for (final (reply, next) in [(problemReply(500, 'INTERNAL_ERROR'), UnreachablePage), (_account(), Shell)]) {
      final answer = Completer<FakeReply>();
      app.api.on('GET', _me, (_) => answer.future);
      int asked() => app.api.requests.where((request) => request.path == _me).length;
      final before = asked();
      await tester.runAsync(() => tester.tap(find.text('Try again')));
      await pass(tester, 300);
      expect(find.bySemanticsLabel('Try again, in progress'), findsOneWidget);
      await tester.runAsync(() => tester.tap(find.text('Try again'), warnIfMissed: false));
      answer.complete(reply);
      await pass(tester, 1000);
      expect(asked(), before + 1);
      expect(find.byType(next), findsOneWidget);
      expect(find.bySemanticsLabel('Try again, in progress'), findsNothing);
    }
    expect(find.byType(UnreachablePage), findsNothing);
  });

  appTest('a phone that keeps its store closed is not taken for a shop out of reach', (tester) async {
    usePhone(tester);
    final semantics = tester.ensureSemantics();
    app.secureStore.isLocked = true;
    await open(tester);
    const title = 'Your account could not be opened';
    expect(find.text(title), findsOneWidget);
    expect(
      [for (final node in find.semantics.byFlag(SemanticsFlag.namesRoute).evaluate()) node.label],
      [title],
      reason: 'the area says the same name',
    );
    expect(tester.widgetList<AppIcon>(find.byType(AppIcon)).map((icon) => icon.icon), [LucideIcons.lock]);
    expect(find.textContaining('shop'), findsNothing);

    app.secureStore.isLocked = false;
    await tester.tap(find.text('Try again'));
    await pass(tester, 1000);
    expect(find.byType(WelcomePage), findsOneWidget, reason: 'nobody was signed in');
    semantics.dispose();
  });

  appTest('looking around while trying again keeps the tabs when the account comes', (tester) async {
    usePhone(tester);
    await restoring(tester, FakeReply.unreachable());
    await open(tester);
    final answer = Completer<FakeReply>();
    app.api.on('GET', _me, (_) => answer.future);
    await tester.runAsync(() => tester.tap(find.text('Try again')));
    await pass(tester, 300);
    await tester.tap(find.text('Browse services'));
    await pass(tester, 1000);
    final shell = tester.state(find.byType(Shell));
    answer.complete(_account());
    await pass(tester, 1000);
    expect(app.container.read(sessionControllerProvider), isA<SignedIn>());
    expect(tester.state(find.byType(Shell)), shell);
  });

  group('the end of a session', () {
    const reason = 'This account cannot be used right now. Contact support.';

    void end() =>
        app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 403, code: ApiCodes.accountSuspended));

    appTest('closes the pages over the tabs and says once why', (tester) async {
      usePhone(tester);
      await signIn(tester);
      await open(tester);
      openPage(tester);
      await pass(tester, 1000);
      end();
      await pass(tester, 1000);
      expect(find.text('A service'), findsNothing);
      expect(find.byType(Shell), findsNothing);
      expect(find.byType(WelcomePage), findsOneWidget);
      expect(find.text(reason), findsOneWidget);
      await pass(tester, 4000);
      expect(find.text(reason), findsNothing);
      app.container.read(themeChoiceProvider.notifier).choose(ThemeMode.dark);
      await tester.tap(find.text('Browse services'));
      await pass(tester, 1000);
      expect(find.text(reason), findsNothing);
    });

    appTest('by signing out in the middle of a tab change leads to Welcome, also after looking around', (tester) async {
      usePhone(tester);
      await open(tester);
      await tester.tap(find.text('Browse services'));
      await pass(tester, 1000);
      await tester.tap(find.text('Orders'));
      await pass(tester, 500);
      final shell = tester.state(find.byType(Shell));
      await signIn(tester);
      await pass(tester, 500);
      expect(tester.state(find.byType(Shell)), shell);
      expect(openTab(tester), AppTab.orders);

      final told = Completer<FakeReply>();
      app.api.on('POST', '/client/auth/logout', (_) => told.future);
      late Future<void> leaving;
      await tester.runAsync(() async {
        leaving = app.container.read(sessionControllerProvider.notifier).signOut();
        await pumpEventQueue();
      });
      await tester.tap(find.text('Wallet'));
      await tester.pump(const Duration(milliseconds: 60));
      told.complete(FakeReply(204, null));
      await tester.runAsync(() => leaving);
      await pass(tester, 1000);
      expect(find.byType(Shell), findsNothing);
      expect(find.byType(WelcomePage), findsOneWidget);
      expect(find.byType(Notice), findsNothing);

      await signIn(tester);
      await pass(tester, 1000);
      expect(openTab(tester), AppTab.home);
    });

    appTest('during the fade before it still ends in the right area', (tester) async {
      usePhone(tester);
      await signIn(tester);
      await open(tester);
      end();
      await pass(tester, 100);
      await signIn(tester);
      await pass(tester, 100);
      end();
      await pass(tester, 1000);
      expect(find.byType(Shell), findsNothing);
      expect(find.byType(WelcomePage), findsOneWidget);
    });
  });

  appTest('back closes a page, then leads home, and only from there out of the app', (tester) async {
    usePhone(tester);
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        calls.add(call);
        return null;
      });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    // Android shows its own way out of the app only while the app does not ask for the back gesture.
    bool? asksForBack() =>
        calls.lastWhere((call) => call.method == 'SystemNavigator.setFrameworkHandlesBack').arguments as bool?;
    Iterable<MethodCall> left() => calls.where((call) => call.method == 'SystemNavigator.pop');
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await pass(tester, 1000);
    }

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await signIn(tester);
    await open(tester);
    await tester.tap(find.text('Orders'));
    await pass(tester, 300);
    openPage(tester);
    await pass(tester, 1000);

    await back();
    expect(find.text('A service'), findsNothing);
    expect(openTab(tester), AppTab.orders);
    expect(asksForBack(), isTrue);
    await back();
    expect(openTab(tester), AppTab.home);
    expect(asksForBack(), isFalse);
    expect(left(), isEmpty);
    await back();
    expect(left(), hasLength(1));
  });

  group('tabs', () {
    final built = <AppTab>{};
    setUp(built.clear);

    Widget shell() => themed(
      Shell(
        runningOrders: 2,
        pageOf: (tab) {
          built.add(tab);
          return ListView(children: [for (var i = 0; i < 40; i++) SizedBox(height: 60, child: Text('${tab.name} $i'))]);
        },
      ),
    );

    double opacity(WidgetTester tester, AppTab tab) => tester
        .widget<Opacity>(find.ancestor(of: find.text('${tab.name} 0'), matching: find.byType(Opacity)).first)
        .opacity;

    testWidgets('are built when they are first opened and keep their place', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(shell());
      expect(built, {AppTab.home});
      await tester.drag(find.text('home 5'), const Offset(0, -600));
      await pass(tester, 200);
      final place = tester.getTopLeft(find.text('home 15'));
      await tester.tap(find.text('Services'));
      await pass(tester, 300);
      expect(built, {AppTab.home, AppTab.services});
      expect(find.text('services 0').hitTestable(), findsOneWidget);
      expect(find.text('home 15'), findsNothing);
      await tester.tap(find.text('Home'));
      await pass(tester, 300);
      expect(tester.getTopLeft(find.text('home 15')), place);
    });

    testWidgets('continue from where they are when a change is turned around', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(shell());
      await tester.tap(find.text('Services'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final before = opacity(tester, AppTab.home);
      expect(before, inExclusiveRange(0, 1));
      await tester.tap(find.text('Home'));
      await tester.pump();
      expect(opacity(tester, AppTab.home), before);
      await pass(tester, 200);
      expect(opacity(tester, AppTab.home), 1);
      expect(find.text('services 0'), findsNothing);
    });

    testWidgets('change at once without animations', (tester) async {
      usePhone(tester, stillMotion: true);
      await tester.pumpWidget(shell());
      await tester.tap(find.text('Wallet'));
      await tester.pump();
      expect(opacity(tester, AppTab.wallet), 1);
      expect(find.text('home 0'), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a keyboard goes through the page first and then once through the bar', (tester) async {
      usePhone(tester);
      Widget button(String label) => Expanded(
        child: Pressable(
          onTap: () {},
          child: SizedBox(height: 60, child: Text(label)),
        ),
      );
      await tester.pumpWidget(
        themed(
          Shell(
            pageOf: (_) => Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                for (final row in ['1', '2']) Row(children: [button('left $row'), button('right $row')]),
              ],
            ),
          ),
        ),
      );
      final stops = <String>[];
      for (var i = 0; i < 8; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        stops.add(
          find.semantics
              .byPredicate((node) => node.flagsCollection.isFocused == Tristate.isTrue)
              .evaluate()
              .single
              .label,
        );
      }
      expect(stops, ['left 1', 'right 1', 'left 2', 'right 2', 'Home', 'Services', 'Orders', 'Wallet']);
    });

    testWidgets('tell a screen reader which one is open and how many orders run', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(shell());
      final home = find.semantics.byLabel(RegExp('^home '));
      expect(home, findsWidgets);
      await tester.tap(find.bySemanticsLabel('Orders, 2 running'));
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('home 0'), findsOneWidget);
      expect(home, findsNothing);
      await pass(tester, 300);
      Matcher tab({required bool open}) =>
          isSemantics(isButton: true, isEnabled: true, hasTapAction: true, isSelected: open);
      expect(tester.getSemantics(find.bySemanticsLabel('Orders, 2 running')), tab(open: true));
      expect(tester.getSemantics(find.bySemanticsLabel('Home')), tab(open: false));
    });
  });

  group('the theme', () {
    ThemeMode theme() => app.container.read(themeChoiceProvider);

    test('is as chosen at the next start', () async {
      app.container.read(themeChoiceProvider.notifier).choose(ThemeMode.dark);
      await pumpEventQueue();
      final kept = app.jsonStore.values;
      app = _newApp()..jsonStore.values.addAll(kept);
      expect(theme(), ThemeMode.system);
      await pumpEventQueue();
      expect(theme(), ThemeMode.dark);
    });

    test('is the one of the phone when the stored value is damaged', () async {
      for (final damaged in ['7', '"purple"', '["dark"]', '{}', 'null']) {
        app = _newApp()..jsonStore.values['theme'] = damaged;
        theme();
        await pumpEventQueue();
        expect(theme(), ThemeMode.system, reason: damaged);
      }
    });

    test('is the new choice when it comes before the stored one is read', () async {
      app.jsonStore.values['theme'] = '"dark"';
      app.container.read(themeChoiceProvider.notifier).choose(ThemeMode.light);
      await pumpEventQueue();
      expect(theme(), ThemeMode.light);
      expect(app.jsonStore.values['theme'], '"light"');
    });

    appTest('fades over the whole app and turns around from where it is', (tester) async {
      usePhone(tester);
      await signIn(tester);
      await open(tester);
      Color page() => tester.element(find.byType(Shell)).colors.page;
      final choice = app.container.read(themeChoiceProvider.notifier)..choose(ThemeMode.dark);
      await pass(tester, 150);
      final between = page().computeLuminance();
      expect(
        between,
        inExclusiveRange(AppColors.dark.page.computeLuminance(), AppColors.light.page.computeLuminance()),
      );
      choice.choose(ThemeMode.light);
      await tester.pump();
      expect(page().computeLuminance(), closeTo(between, 0.01));
      await pass(tester, 400);
      expect(page(), AppColors.light.page);
    });
  });
}
