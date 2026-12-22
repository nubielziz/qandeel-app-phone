import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/device/app_lock.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart' hide LockState;

import '../../support/fake_api.dart';
import '../common/helpers.dart';
import '../support/live.dart';
import '../support/pump.dart';

const _settings = 'phone_settings';
const _on = {'unlock': true, 'confirmPayments': false, 'hideBalance': false};

/// The fingerprint sheet of the phone, which stays until the test answers.
final class _OpenQuestion implements OwnerCheck {
  final List<Completer<OwnerAnswer>> questions = [];

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<OwnerAnswer> ask(String reason) => (questions..add(Completer())).last.future;
}

/// The plugin of the phone, which answers or fails as the test says.
final class _Plugin extends Fake implements LocalAuthentication {
  _Plugin(this.answer);

  final bool Function() answer;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<Object> authMessages = const [],
    bool biometricOnly = false,
    bool sensitiveTransaction = true,
    bool persistAcrossBackgrounding = false,
  }) async => answer();
}

const _private = Text('Balance \$1,204.50');

/// The app as its root puts it together: the gate over the navigator and the notices.
Widget _app(
  LiveScreen screen, {
  Widget home = const Center(child: _private),
  GlobalKey<NavigatorState>? navigator,
  OwnerCheck? asks,
}) => UncontrolledProviderScope(
  container: screen.container,
  child: ProviderScope(
    overrides: [if (asks != null) ownerCheckProvider.overrideWithValue(asks)],
    child: AppLockBack(
      child: MaterialApp(
        theme: appTheme(Brightness.light),
        navigatorKey: navigator,
        builder: (context, child) => AppLockGate(child: NoticeHost(child: child!)),
        home: Material(child: home),
      ),
    ),
  ),
);

void main() {
  setUpAll(loadAppFont);

  var now = testNow;
  setUp(() => now = testNow);
  final locked = find.text('IMEI-HUB is locked');

  /// The account of the last time is restored, and the setting is on.
  Future<void> prepare(LiveScreen screen, {Object? settings = _on, bool signedIn = true}) async {
    if (settings != null) await screen.app.jsonStore.write(_settings, settings);
    if (signedIn) await screen.signIn(AccountFamily.store);
  }

  void away(LiveScreen screen, Duration time) {
    final activity = screen.container.read(appActiveProvider.notifier)..report(active: false);
    now = now.add(time);
    activity.report(active: true);
  }

  Future<void> start(LiveScreen screen, {Widget? home}) async {
    await screen.tester.pumpWidget(home == null ? _app(screen) : _app(screen, home: home));
    await screen.pass(1000);
  }

  void lockScreen(String description, Future<void> Function(LiveScreen screen) body) =>
      testScreen(description, body, clock: () => now);

  group('at the start', () {
    lockScreen('covers the account from the first frame and asks once by itself', (screen) async {
      await prepare(screen);
      screen.owner.answer = OwnerAnswer.dismissed;
      await screen.tester.pumpWidget(_app(screen));
      expect(find.byType(LockPage), findsOneWidget, reason: 'before the settings are read');
      expect(locked, findsNothing, reason: 'nobody knows yet whether it is');
      expect(screen.owner.asked, isEmpty);
      final cover = screen.tester.getRect(find.byType(LockPage));
      expect(cover, Offset.zero & designPhone);
      await screen.pass(2000);
      expect(locked, findsOneWidget);
      expect(screen.owner.asked, ['Unlock IMEI-HUB'], reason: 'the fingerprint does not come back by itself');
    });

    lockScreen('opens for the owner', (screen) async {
      await prepare(screen);
      await start(screen);
      expect(find.byType(LockPage), findsNothing);
      expect(_find(_private), findsOneWidget);
      expect(screen.container.read(appLockProvider), LockState.open);
    });

    lockScreen('closed by the person it stays locked, and the button asks again', (screen) async {
      await prepare(screen);
      screen.owner.answer = OwnerAnswer.dismissed;
      await start(screen);
      screen.owner.answer = OwnerAnswer.locked;
      await screen.tap(find.text('Unlock'));
      expect(find.text('Too many tries. Wait a moment, then try again.'), findsOneWidget);
      expect(locked, findsOneWidget);
      screen.owner.answer = OwnerAnswer.confirmed;
      await screen.tap(find.text('Unlock'));
      expect(locked, findsNothing);
      expect(screen.owner.asked, hasLength(3));
    });

    lockScreen('says so when the phone has no screen lock any more, and the account can be left', (screen) async {
      await prepare(screen);
      screen.owner.answer = OwnerAnswer.unavailable;
      await start(screen);
      expect(find.text('This phone has no screen lock. Set one in its settings first.'), findsOneWidget);
      expect(locked, findsOneWidget);
    });

    lockScreen('a phone without the setting is covered only until that is known', (screen) async {
      await prepare(screen, settings: null);
      await screen.tester.pumpWidget(_app(screen));
      expect(find.byType(LockPage), findsOneWidget);
      await screen.pass();
      expect(find.byType(LockPage), findsNothing);
      expect(screen.owner.asked, isEmpty);
    });

    lockScreen('a visitor is never covered', (screen) async {
      await prepare(screen, signedIn: false);
      screen.container.read(sessionControllerProvider);
      await screen.pass();
      await screen.tester.pumpWidget(_app(screen));
      expect(find.byType(LockPage), findsNothing);
      await screen.pass();
      expect(screen.owner.asked, isEmpty);
    });
  });

  group('after a while away', () {
    lockScreen('of less than a minute it stays open', (screen) async {
      await prepare(screen);
      await start(screen);
      away(screen, const Duration(seconds: 59));
      await screen.pass();
      expect(find.byType(LockPage), findsNothing);
      expect(screen.owner.asked, hasLength(1));
    });

    lockScreen('of a minute or more it asks again, in the first frame', (screen) async {
      await prepare(screen);
      await start(screen);
      screen.owner.answer = OwnerAnswer.dismissed;
      away(screen, const Duration(minutes: 1));
      await screen.tester.pump();
      expect(locked, findsOneWidget);
      await screen.pass();
      expect(screen.owner.asked, hasLength(2));
    });

    lockScreen('with a clock that was set back it asks again', (screen) async {
      await prepare(screen);
      await start(screen);
      away(screen, const Duration(hours: -1));
      await screen.pass();
      expect(screen.owner.asked, hasLength(2));
    });

    lockScreen('a short one that follows a long one does not count its time again', (screen) async {
      await prepare(screen);
      await start(screen);
      away(screen, const Duration(minutes: 5));
      await screen.pass(1000);
      expect(find.byType(LockPage), findsNothing);
      away(screen, const Duration(seconds: 5));
      await screen.pass();
      expect(screen.owner.asked, hasLength(2));
    });

    lockScreen('without the setting nothing is asked', (screen) async {
      await prepare(screen, settings: null);
      await start(screen);
      away(screen, const Duration(hours: 5));
      await screen.pass();
      expect(find.byType(LockPage), findsNothing);
      expect(screen.owner.asked, isEmpty);
    });

    lockScreen('turning the setting on does not lock whoever is there', (screen) async {
      await prepare(screen, settings: null);
      await start(screen);
      screen.container.read(phoneSettingsProvider.notifier).change((settings) => settings.copyWith(unlock: true));
      await screen.pass();
      expect(find.byType(LockPage), findsNothing);
      screen.owner.answer = OwnerAnswer.dismissed;
      away(screen, const Duration(minutes: 2));
      await screen.pass();
      expect(locked, findsOneWidget);
    });

    lockScreen('the recent apps show no page of a locked account', (screen) async {
      await prepare(screen, settings: null);
      await start(screen);
      expect(screen.phone.hiddenInRecents, isFalse);
      final settings = screen.container.read(phoneSettingsProvider.notifier)
        ..change((settings) => settings.copyWith(unlock: true));
      await screen.pass();
      expect(screen.phone.hiddenInRecents, isTrue);
      settings.change((settings) => settings.copyWith(unlock: false));
      await screen.pass();
      expect(screen.phone.hiddenInRecents, isFalse);
    });

    lockScreen('nor before the settings of the phone are read', (screen) async {
      await prepare(screen);
      await screen.tester.pumpWidget(_app(screen));
      expect(screen.phone.hiddenInRecents, isTrue);
    });
  });

  group('the question of the phone', () {
    late _OpenQuestion phone;
    setUp(() => phone = _OpenQuestion());

    Future<void> startAsking(LiveScreen screen) async {
      await prepare(screen);
      await screen.tester.pumpWidget(_app(screen, asks: phone));
      await screen.pass(1000);
    }

    lockScreen('can cover the app for longer than a minute', (screen) async {
      await startAsking(screen);
      expect(phone.questions, hasLength(1));
      // The PIN of the phone is a screen of its own; its answer comes before the app is back.
      final activity = screen.container.read(appActiveProvider.notifier)..report(active: false);
      now = now.add(const Duration(minutes: 2));
      phone.questions.single.complete(OwnerAnswer.confirmed);
      await screen.pass(100);
      activity.report(active: true);
      await screen.pass(1000);
      expect(find.byType(LockPage), findsNothing);
      expect(phone.questions, hasLength(1));
    });

    lockScreen('is not asked twice at once', (screen) async {
      await startAsking(screen);
      await screen.tester.tap(find.byType(AppButton).first);
      away(screen, const Duration(minutes: 3));
      await screen.pass();
      expect(phone.questions, hasLength(1));
    });

    lockScreen('is not asked by the page that is on its way out', (screen) async {
      await startAsking(screen);
      phone.questions.single.complete(OwnerAnswer.confirmed);
      await screen.tester.pump();
      await screen.tester.pump(const Duration(milliseconds: 20));
      expect(find.byType(LockPage), findsOneWidget, reason: 'it fades');
      await screen.tester.tap(find.byType(AppButton).first, warnIfMissed: false);
      await screen.pass(1000);
      expect(phone.questions, hasLength(1));
      expect(find.byType(LockPage), findsNothing);
    });
  });

  test('every failure of the phone becomes an answer', () async {
    Future<OwnerAnswer> ask(bool Function() answer) => DeviceOwnerCheck(_Plugin(answer)).ask('Pay');
    expect(await ask(() => true), OwnerAnswer.confirmed);
    expect(await ask(() => false), OwnerAnswer.dismissed);
    expect(await ask(() => throw PlatformException(code: 'channel-error')), OwnerAnswer.failed);
    const answers = {
      LocalAuthExceptionCode.userCanceled: OwnerAnswer.dismissed,
      LocalAuthExceptionCode.systemCanceled: OwnerAnswer.dismissed,
      LocalAuthExceptionCode.noCredentialsSet: OwnerAnswer.unavailable,
      LocalAuthExceptionCode.temporaryLockout: OwnerAnswer.locked,
      LocalAuthExceptionCode.biometricLockout: OwnerAnswer.locked,
      LocalAuthExceptionCode.deviceError: OwnerAnswer.failed,
      LocalAuthExceptionCode.uiUnavailable: OwnerAnswer.failed,
    };
    for (final MapEntry(key: code, value: answer) in answers.entries) {
      expect(await ask(() => throw LocalAuthException(code: code)), answer, reason: code.name);
    }
  });

  group('signing in and out', () {
    lockScreen('whoever signs in is not asked', (screen) async {
      await prepare(screen, signedIn: false);
      screen.container.read(sessionControllerProvider);
      await start(screen);
      await screen.tester.runAsync(() => screen.app.signIn(AccountFamily.store));
      await screen.pass();
      expect(screen.container.read(sessionControllerProvider), isA<SignedIn>());
      expect(find.byType(LockPage), findsNothing);
      expect(screen.owner.asked, isEmpty);
    });

    lockScreen('out from the lock page, once, with the button busy until the shop knows', (screen) async {
      await prepare(screen);
      screen.owner.answer = OwnerAnswer.dismissed;
      final answer = Completer<FakeReply>();
      screen.api.on('POST', '/client/auth/logout', (_) => answer.future);
      await start(screen);
      await screen.tap(find.text('Sign out'));
      await screen.tester.tap(find.byType(AppButton).last, warnIfMissed: false);
      await screen.tester.tap(find.byType(AppButton).first, warnIfMissed: false);
      await screen.pass();
      expect(locked, findsOneWidget);
      expect(screen.tester.widget<AppButton>(find.byType(AppButton).last).busy, isTrue);
      answer.complete(FakeReply(204, null));
      await screen.pass(1000);
      expect(screen.container.read(sessionControllerProvider), isA<SignedOut>());
      expect(find.byType(LockPage), findsNothing);
      expect(screen.api.sent('POST', '/client/auth/logout'), hasLength(1));
      expect(screen.owner.asked, hasLength(1));
    });
  });

  group('what is under the lock', () {
    lockScreen('cannot be read, touched or typed into, and is as it was afterwards', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      final text = TextEditingController();
      addTearDown(text.dispose);
      var taps = 0;
      await prepare(screen);
      await start(
        screen,
        home: ListView(
          children: [
            _private,
            AppField(controller: text, label: 'Email'),
            AppButton('Pay', onTap: () => taps++),
          ],
        ),
      );
      await screen.type(find.byType(EditableText), 'a@b.co');
      expect(screen.tester.testTextInput.isVisible, isTrue);
      expect(spoken(screen.tester).first, _private.data);
      final pay = screen.tester.getCenter(find.text('Pay'));

      screen.owner.answer = OwnerAnswer.dismissed;
      away(screen, const Duration(minutes: 1));
      await screen.pass(1000);
      expect(screen.tester.testTextInput.isVisible, isFalse);
      expect(spoken(screen.tester), [
        'IMEI-HUB is locked',
        'Use your fingerprint or screen lock to open it.',
        'Unlock',
        'Sign out',
      ]);
      await screen.tester.tapAt(pay);
      await screen.pass();
      expect(taps, 0);

      screen.owner.answer = OwnerAnswer.confirmed;
      await screen.tap(find.text('Unlock'));
      expect(text.text, 'a@b.co');
      await screen.tester.tapAt(pay);
      await screen.pass();
      expect(taps, 1);
      semantics.dispose();
    });

    lockScreen('gets every tap from the moment it is open, while the lock still fades', (screen) async {
      var taps = 0;
      await prepare(screen);
      screen.owner.answer = OwnerAnswer.dismissed;
      await start(
        screen,
        home: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++),
      );
      final signOut = screen.tester.getCenter(find.text('Sign out'));
      screen.container.read(appLockProvider.notifier).unlock();
      await screen.tester.pump();
      await screen.tester.pump(const Duration(milliseconds: 20));
      expect(find.byType(LockPage), findsOneWidget, reason: 'it fades');
      await screen.tester.tapAt(signOut);
      await screen.pass(1000);
      expect(taps, 1);
      expect(screen.container.read(sessionControllerProvider), isA<SignedIn>());
    });

    lockScreen('"back" leaves the app, and closes no page that nobody sees', (screen) async {
      final left = <Object?>[];
      final handles = <Object?>[];
      final messenger = screen.tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemNavigator.pop') left.add(null);
          if (call.method == 'SystemNavigator.setFrameworkHandlesBack') handles.add(call.arguments);
          return null;
        });
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final navigator = GlobalKey<NavigatorState>();
      await prepare(screen);
      await screen.tester.pumpWidget(_app(screen, navigator: navigator));
      // What Android tells at the start. Without it Flutter leaves "back" to the system.
      screen.tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await screen.pass(1000);
      navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Text('second'))).ignore();
      await screen.pass(1000);
      expect(handles.last, isTrue);

      screen.owner.answer = OwnerAnswer.dismissed;
      away(screen, const Duration(minutes: 1));
      await screen.pass();
      expect(handles.last, isFalse);
      // A page that comes in the meantime, such as one from a notification, changes nothing.
      navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Text('third'))).ignore();
      await screen.pass();
      expect(handles.last, isFalse);
      await screen.tester.binding.handlePopRoute();
      await screen.pass();
      expect(left, hasLength(1));
      expect(find.text('third'), findsOneWidget);

      screen.owner.answer = OwnerAnswer.confirmed;
      await screen.tap(find.text('Unlock'));
      expect(handles.last, isTrue);
      await screen.tester.binding.handlePopRoute();
      await screen.pass(1000);
      expect(find.text('second'), findsOneWidget);
      expect(left, hasLength(1));
    });
  });

  group('the fingerprint before a payment', () {
    late List<bool> answers;
    setUp(() => answers = []);
    Widget page() => Center(
      child: Consumer(
        builder: (context, ref, _) =>
            AppButton('Pay', onTap: () async => answers.add(await confirmPayment(context, ref, amount: '\$12.00'))),
      ),
    );

    lockScreen('is asked only when it was set so', (screen) async {
      await prepare(screen, settings: null);
      await start(screen, home: page());
      await screen.tap(find.text('Pay'));
      expect(answers, [true]);
      expect(screen.owner.asked, isEmpty);
    });

    lockScreen('names the amount, and pays only for the owner', (screen) async {
      await prepare(screen, settings: {'confirmPayments': true});
      await start(screen, home: page());
      await screen.tap(find.text('Pay'));
      expect(screen.owner.asked, ['Pay \$12.00']);
      screen.owner.answer = OwnerAnswer.dismissed;
      await screen.tap(find.text('Pay'));
      expect(find.byType(Notice), findsNothing, reason: 'who closes it knows that');
      screen.owner.answer = OwnerAnswer.unavailable;
      await screen.tap(find.text('Pay'));
      expect(find.text('This phone has no screen lock. Set one in its settings first.'), findsOneWidget);
      screen.owner.answer = OwnerAnswer.locked;
      await screen.tap(find.text('Pay'));
      expect(find.text('Too many tries. Wait a moment, then try again.'), findsOneWidget);
      expect(answers, [true, false, false, false]);
    });

    lockScreen('is asked too while the settings are not read yet', (screen) async {
      await screen.show(page());
      screen.container.invalidate(phoneSettingsProvider);
      await screen.tester.tap(find.text('Pay'));
      await screen.pass();
      expect(screen.owner.asked, ['Pay \$12.00']);
    });
  });

  group('the settings of the phone', () {
    lockScreen('a change before they are read loses none of the others', (screen) async {
      await screen.app.jsonStore.write(_settings, {'unlock': true, 'confirmPayments': true, 'hideBalance': false});
      final settings = screen.container.read(phoneSettingsProvider.notifier);
      expect(screen.container.read(phoneSettingsProvider), isNull);
      settings.change((settings) => settings.copyWith(hideBalance: true));
      await screen.pass();
      final read = screen.container.read(phoneSettingsProvider)!;
      expect((read.unlock, read.confirmPayments, read.hideBalance), (true, true, true));
      expect(await screen.app.jsonStore.read(_settings), {
        'unlock': true,
        'confirmPayments': true,
        'hideBalance': true,
      });
    });

    lockScreen('what cannot be read counts as nothing set', (screen) async {
      await screen.app.jsonStore.write(_settings, ['?']);
      screen.container.read(phoneSettingsProvider);
      await screen.pass();
      final read = screen.container.read(phoneSettingsProvider)!;
      expect((read.unlock, read.confirmPayments, read.hideBalance), (false, false, false));
    });
  });

  screenPictures(
    'parts_lock',
    prepare: (screen) async {
      await prepare(screen);
      screen.owner.answer = OwnerAnswer.dismissed;
    },
    page: () => const AppLockGate(child: Center(child: _private)),
  );
  screenPictures(
    'parts_lock_refused',
    prepare: (screen) async {
      await prepare(screen);
      screen.owner.answer = OwnerAnswer.locked;
    },
    page: () => const AppLockGate(child: Center(child: _private)),
  );
}

Finder _find(Text text) => find.text(text.data!);
