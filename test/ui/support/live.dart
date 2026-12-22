import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/media_image.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/device/file_choice.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/core/antibot/turnstile_check.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../support/fake_api.dart';
import '../../support/test_app.dart';
import 'golden.dart';
import 'pump.dart';

/// The moment every picture of a connected screen is taken at.
final DateTime testNow = DateTime.utc(2026, 11, 9, 17, 45);

/// Notes where a screen wanted to go, instead of going there.
final class RecordingRoutes implements AppRoutes {
  final List<AppDestination> visited = [];

  /// Those of [visited] that took the place of the page they were called from.
  final List<AppDestination> replaced = [];
  final List<({Service service, String? imei, Object? heroTag})> services = [];
  final List<({Service service, String? imei, int? quantity})> orders = [];
  final List<({int serviceId, String? imei, int? quantity})> ordersAgain = [];

  /// What each of [ordersAgain] brought back.
  final List<Map<String, String>> inputsAgain = [];
  final List<({PlacedOrder order, Rect? from})> placedOrders = [];
  final List<String> searches = [];

  @override
  void to(AppDestination destination, {bool replace = false}) {
    visited.add(destination);
    if (replace) replaced.add(destination);
  }

  @override
  void service(Service service, {String? imei, Object? heroTag}) =>
      services.add((service: service, imei: imei, heroTag: heroTag));

  @override
  void order(Service service, {String? imei, int? quantity}) =>
      orders.add((service: service, imei: imei, quantity: quantity));

  @override
  void orderAgain(
    int serviceId, {
    String? imei,
    int? quantity,
    Map<String, String> inputs = const {},
    bool replace = false,
  }) {
    ordersAgain.add((serviceId: serviceId, imei: imei, quantity: quantity));
    inputsAgain.add(inputs);
  }

  @override
  void placed(PlacedOrder order, {Rect? from}) => placedOrders.add((order: order, from: from));

  @override
  void search({String text = ''}) => searches.add(text);
}

final class FakePhone implements Phone {
  bool hasMailApp = true;
  bool opensFiles = true;

  /// The person closes the choice of the place.
  bool savesFiles = true;
  bool fails = false;
  int mailAppOpened = 0;
  int settingsOpened = 0;
  bool hiddenInRecents = false;
  final List<String> shared = [];
  final List<String> secrets = [];
  final List<DownloadedFile> saved = [];
  final List<SavedFile> opened = [];

  @override
  Future<bool> openMailApp() async {
    mailAppOpened++;
    return hasMailApp;
  }

  @override
  Future<void> shareText(String text) async => shared.add(text);

  @override
  Future<void> copySecret(String text) async => secrets.add(text);

  @override
  Future<SavedFile?> save(DownloadedFile file) async {
    if (fails) throw PlatformException(code: 'write_failed');
    if (!savesFiles) return null;
    saved.add(file);
    return (address: 'content://files/${saved.length}', name: file.name, mimeType: file.mimeType ?? '');
  }

  @override
  Future<bool> open(SavedFile file) async {
    opened.add(file);
    return opensFiles;
  }

  @override
  Future<void> hideInRecents(bool hide) async => hiddenInRecents = hide;

  @override
  Future<void> openSettings() async => settingsOpened++;
}

final class FakeOwnerCheck implements OwnerCheck {
  bool available = true;
  OwnerAnswer answer = OwnerAnswer.confirmed;

  /// The question stays open until this one is answered.
  Completer<OwnerAnswer>? later;
  final List<String> asked = [];

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<OwnerAnswer> ask(String reason) async {
    asked.add(reason);
    return later?.future ?? answer;
  }
}

final class FakeFileChoice implements FileChoice {
  UploadFile? photo;
  List<UploadFile> files = const [];
  ChoiceFailure? failure;

  T _give<T>(T value) => failure == null ? value : throw failure!;

  @override
  Future<UploadFile?> takePhoto() async => _give(photo);

  @override
  Future<UploadFile?> pickPhoto() async => _give(photo);

  @override
  Future<List<UploadFile>> pickFiles({List<String> mimeTypes = const [], bool several = false}) async => _give(files);
}

final class FakeSecurityWidget implements SecurityWidget {
  int prepared = 0;

  @override
  final ValueNotifier<TurnstileState> state = ValueNotifier(TurnstileState.solved);

  @override
  void prepare() => prepared++;

  @override
  Widget get view => const Placeholder();
}

/// One screen on the app's real controllers. Only what is outside the app is played: the API, the phone and the camera.
final class LiveScreen {
  LiveScreen(
    this.tester, {
    List<Override> overrides = const [],
    Map<String, String> environment = const {},
    DateTime Function()? clock,
  }) {
    app = TestApp(
      environment: environment,
      clock: clock ?? () => testNow,
      overrides: [
        mediaPicturesProvider.overrideWithValue((_) => const AssetImage('assets/images/brands/apple.webp')),
        phoneProvider.overrideWithValue(phone),
        ownerCheckProvider.overrideWithValue(owner),
        fileChoiceProvider.overrideWithValue(files),
        securityWidgetProvider.overrideWithValue(security),
        ...overrides,
      ],
    );
  }

  final WidgetTester tester;
  late final TestApp app;
  final RecordingRoutes routes = RecordingRoutes();
  final FakePhone phone = FakePhone();
  final FakeOwnerCheck owner = FakeOwnerCheck();
  final FakeFileChoice files = FakeFileChoice();
  final FakeSecurityWidget security = FakeSecurityWidget();

  FakeApi get api => app.api;
  ProviderContainer get container => app.container;

  /// Signs in an account. Its first read is part of the test's own time, so that what it starts keeps to that time.
  Future<void> signIn(AccountFamily family, {Map<String, Object?> account = const {}}) async {
    container.read(sessionControllerProvider);
    await tester.pump();
    await tester.runAsync(() => app.signIn(family, account: account));
  }

  /// Shows [page] as the app does, and lets everything arrive that arrives once.
  Future<void> show(Widget page, {Brightness brightness = Brightness.light}) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(brightness),
          builder: (context, child) => Go(
            routes: routes,
            child: NoticeHost(child: child!),
          ),
          home: page,
        ),
      ),
    );
    await settle();
  }

  /// Lets answers arrive that are on their way, and the time go by frame by frame: without [milliseconds] until what is new on
  /// screen takes a tap.
  Future<void> pass([int? milliseconds]) async {
    await tester.runAsync(pumpEventQueue);
    for (var i = 0; i < (milliseconds ?? Motion.calm.inMilliseconds + 100); i += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> settle() async {
    for (var i = 0; i < 3; i++) {
      await pass();
      await loadPictures(tester);
    }
  }

  /// Taps and waits until what follows takes a tap itself. The target is scrolled into view first.
  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await pass();
  }

  Future<void> type(Finder finder, String text) async {
    await tester.enterText(finder, text);
    await tester.pump();
  }

  /// What the page of [cover] shows.
  Finder get coveringPage => find.text('Another page');

  /// Opens another page over the one on screen, as the button of a notice does.
  Future<void> cover() async {
    final page = MaterialPageRoute<void>(builder: (_) => const Center(child: Text('Another page')));
    tester.state<NavigatorState>(find.byType(Navigator)).push(page).ignore();
    await settle();
  }

  /// Presses the back key of the phone.
  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await settle();
  }
}

/// A test of a connected screen. What still runs at its end (a poll, a stream) ends with it.
@isTest
void testScreen(
  String description,
  Future<void> Function(LiveScreen screen) body, {
  List<Override> overrides = const [],
  Map<String, String> environment = const {},
  DateTime Function()? clock,
  Size size = designPhone,
  double text = 1,
  bool stillMotion = false,
}) => testWidgets(description, (tester) async {
  usePhone(tester, size: size, text: text, stillMotion: stillMotion);
  final screen = LiveScreen(tester, overrides: overrides, environment: environment, clock: clock);
  try {
    await body(screen);
  } finally {
    await tester.pumpWidget(const SizedBox());
    screen.container.dispose();
    await tester.pump(const Duration(seconds: 1));
  }
});

/// The pictures of one state of a connected screen: light and dark on the phone of the design, then a small phone and large text,
/// where Flutter itself reports what does not fit. The two of the design are also checked for targets of 48 dp with a name.
///
/// [prepare] gives the answers of the API and signs in; [page] is the screen; [after] does what leads to the state, such as a tap.
/// [height] shows more than fits on the phone, for a long page.
@isTestGroup
void screenPictures(
  String name, {
  required Future<void> Function(LiveScreen screen) prepare,
  required Widget Function() page,
  Future<void> Function(LiveScreen screen)? after,
  List<Override> overrides = const [],
  Map<String, String> environment = const {},
  double? height,
}) {
  Future<void> show(LiveScreen screen, Brightness brightness) async {
    await prepare(screen);
    await screen.show(page(), brightness: brightness);
    if (after != null) {
      await after(screen);
      await screen.settle();
    }
  }

  group(name, () {
    for (final brightness in Brightness.values) {
      testScreen(
        brightness.name,
        (screen) async {
          final semantics = screen.tester.ensureSemantics();
          await show(screen, brightness);
          await shoot(screen.tester, '${name}_${brightness.name}');
          await expectLater(screen.tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(screen.tester, meetsGuideline(labeledTapTargetGuideline));
          semantics.dispose();
        },
        overrides: overrides,
        environment: environment,
        size: Size(designPhone.width, height ?? designPhone.height),
        stillMotion: true,
      );
    }
    for (final (size, text, end) in [
      (smallPhone, 1.0, 'small'),
      (designPhone, 1.3, 'text_1.3'),
      (smallPhone, 2.0, 'small_text_2.0'),
    ]) {
      testScreen(
        end,
        (screen) async {
          await show(screen, Brightness.light);
          await shoot(screen.tester, '${name}_$end');
        },
        overrides: overrides,
        environment: environment,
        size: size,
        text: text,
        stillMotion: true,
      );
    }
  });
}
