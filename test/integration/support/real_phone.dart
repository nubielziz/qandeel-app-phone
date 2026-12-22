import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/app.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/device/file_choice.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/navigation/app_routes.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:imei_hub/core/storage/secure_store.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../ui/support/live.dart' show FakeFileChoice, FakeOwnerCheck, FakePhone, FakeSecurityWidget;
import '../../ui/support/pump.dart';
import 'local_backend.dart';
import 'real_app.dart';

/// The app with its screens in the hands of one person: the real root, router, controllers and network, in real time. Only the
/// phone around it is played: its files, its lock, its browser and the web view of the anti-bot check.
final class RealPhone {
  RealPhone._(this.tester);

  final WidgetTester tester;
  final FakePhone system = FakePhone();
  final FakeOwnerCheck owner = FakeOwnerCheck();
  final FakeFileChoice files = FakeFileChoice();
  final MemorySecureStore _secureStore = MemorySecureStore();
  final MemoryJsonStore _jsonStore = MemoryJsonStore();
  late RealApp app;
  int _starts = 0;

  ProviderContainer get container => app.container;

  /// Starts the app as `main` does. Called again, it is the next start on the same phone, with what the last one stored.
  Future<void> open() async {
    if (_starts++ > 0) await _close();
    app = RealApp(
      secureStore: _secureStore,
      jsonStore: _jsonStore,
      overrides: [
        phoneProvider.overrideWithValue(system),
        ownerCheckProvider.overrideWithValue(owner),
        fileChoiceProvider.overrideWithValue(files),
        securityWidgetProvider.overrideWithValue(FakeSecurityWidget()),
      ],
    );
    container
      ..read(sessionControllerProvider)
      ..listen(notificationFeedProvider, (_, _) {})
      ..listen(unfinishedCheckoutProvider, (_, _) {});
    await tester.pumpWidget(
      RepaintBoundary(
        key: _screen,
        child: UncontrolledProviderScope(key: ValueKey(_starts), container: container, child: const ImeiHubApp()),
      ),
    );
  }

  static final GlobalKey _screen = GlobalKey();

  Future<void> _close() async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    app.network.close(force: true);
  }

  /// Lets the app run for a while, as when somebody only looks.
  Future<void> look([int milliseconds = 500]) => tester.pump(Duration(milliseconds: milliseconds));

  /// Waits until [what] (a text or a finder) is on screen, and fails with everything that is there instead.
  Future<Finder> sees(Object what, {Duration within = const Duration(seconds: 10)}) async {
    final finder = _finderOf(what);
    final watch = Stopwatch()..start();
    while (finder.evaluate().isEmpty) {
      if (watch.elapsed > within) fail('$what is not on screen, but:\n${words.join('\n')}');
      await look(50);
    }
    return finder;
  }

  /// Waits until [what] is gone.
  Future<void> seesNoMore(Object what, {Duration within = const Duration(seconds: 10)}) async {
    final finder = _finderOf(what);
    final watch = Stopwatch()..start();
    while (finder.evaluate().isNotEmpty) {
      if (watch.elapsed > within) fail('$what is still on screen, with:\n${words.join('\n')}');
      await look(50);
    }
  }

  /// Every text on screen, from the top to the bottom of the widget tree.
  List<String> get words => [
    for (final element in find.byType(RichText).evaluate())
      if ((element.widget as RichText).text.toPlainText(includePlaceholders: false).trim() case final text
          when text.isNotEmpty)
        text,
  ];

  /// Brings [what] into view and taps it, once it is there and does not move any more. What follows takes a tap at the end.
  Future<void> tap(Object what) async {
    final finder = (await sees(what)).first;
    await tester.ensureVisible(finder);
    await _stands(finder);
    await tester.tap(finder);
    await look(600);
  }

  /// An impatient finger: two taps on the same place, [between] apart, whatever is there by then.
  Future<void> tapTwice(Object what, {Duration between = const Duration(milliseconds: 250)}) async {
    final finder = (await sees(what)).first;
    await tester.ensureVisible(finder);
    await _stands(finder);
    final place = tester.getCenter(finder);
    await tester.tapAt(place);
    await tester.pump(between);
    await tester.tapAt(place);
    await look(400);
  }

  Future<void> type(Object field, String text) async {
    final finder = (await sees(field)).first;
    await tester.ensureVisible(finder);
    await _stands(finder);
    await tester.enterText(finder, text);
    await look(100);
  }

  Future<void> _stands(Finder finder) async {
    for (var i = 0; i < 40; i++) {
      final before = tester.getRect(finder);
      await look(50);
      if (tester.getRect(finder) == before) return;
    }
  }

  /// The back key of the phone.
  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await look();
  }

  Future<void> pull() async {
    await tester.fling(find.byType(Scrollable).hitTestable().first, const Offset(0, 420), 1400);
    await look(1200);
  }

  /// Opens the page of a link or a notification.
  Future<void> follow(AppDestination destination) async {
    container.read(appRouterProvider).to(destination);
    await look();
  }

  /// Opens a link of a mail of the shop.
  Future<void> openMailed(String link) => follow(container.read(appLinksProvider).fromEmailedLink(link)!);

  /// The person goes to another app, for example the payment page, and comes back after [away].
  Future<void> leaveAndReturn({Duration away = const Duration(milliseconds: 300)}) async {
    final activity = container.read(appActiveProvider.notifier)..report(active: false);
    await look(away.inMilliseconds);
    activity.report(active: true);
    await look();
  }

  /// Signs in as a person does from the first page on.
  Future<void> signIn(TestAccount account) async {
    await tap('Sign in');
    await type(find.byType(EditableText).at(0), account.email);
    await type(find.byType(EditableText).at(1), account.password);
    await tap(find.widgetWithText(GestureDetector, 'Sign in').hitTestable());
  }

  /// Keeps a picture of the screen for whoever looks at the run. `PICTURES` names the folder; without it none is taken.
  Future<void> shoot(String name) async {
    final folder = Platform.environment['PICTURES'];
    if (folder == null) return;
    final screen = _screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await screen.toImage();
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    image.dispose();
    File('$folder/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
  }

  static Finder _finderOf(Object what) => switch (what) {
    final Finder finder => finder,
    final String text => find.text(text).hitTestable(),
    final Pattern pattern => find.textContaining(pattern).hitTestable(),
    _ => throw ArgumentError.value(what),
  };
}

/// A way through the app on a phone, against the backend on this machine.
@isTest
void phoneTest(String description, Future<void> Function(RealPhone phone) body, {Size size = designPhone}) {
  testWidgets(
    description,
    (tester) async {
      await tester.binding.setSurfaceSize(size);
      usePhone(tester, size: size);
      final phone = RealPhone._(tester);
      await phone.open();
      try {
        await body(phone);
      } on Object {
        await phone.shoot('failed ${description.replaceAll(RegExp('[^A-Za-z0-9]+'), '-')}');
        rethrow;
      } finally {
        await phone._close();
      }
    },
    skip: LocalBackend.skip != false,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

/// Prepares a file of [phoneTest]s: real time, the real network, the letters of the app and a folder for its pictures.
void usePhones() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized()
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  HttpOverrides.global = null;
  late final Directory folder;
  setUpAll(() async {
    await loadAppFont();
    folder = Directory.systemTemp.createTempSync('imei_hub');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => folder.path,
    );
  });
  tearDownAll(() => folder.deleteSync(recursive: true));
}
