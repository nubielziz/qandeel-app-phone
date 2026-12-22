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
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../../support/test_app.dart';
import 'live.dart';
import 'pump.dart';

/// The app from its root on, with its own router, over the fake API and a stand-in for the phone.
final class WholeApp {
  WholeApp._(this.tester);

  final WidgetTester tester;
  final FakeOwnerCheck owner = FakeOwnerCheck();

  /// What the clock of the app shows.
  DateTime now = testNow;

  late final TestApp app = TestApp(
    clock: () => now,
    overrides: [
      mediaPicturesProvider.overrideWithValue((_) => const AssetImage('assets/images/brands/apple.webp')),
      phoneProvider.overrideWithValue(FakePhone()),
      ownerCheckProvider.overrideWithValue(owner),
      fileChoiceProvider.overrideWithValue(FakeFileChoice()),
      securityWidgetProvider.overrideWithValue(FakeSecurityWidget()),
    ],
  );

  FakeApi get api => app.api;
  ProviderContainer get container => app.container;
  AppRouter get router => container.read(appRouterProvider);
  SessionController get session => container.read(sessionControllerProvider.notifier);
  AppTab get tab => tester.widget<AppNavigationBar>(find.byType(AppNavigationBar)).tab;

  /// Lets answers arrive that are on their way, and the time go by frame by frame.
  Future<void> pass([int milliseconds = 700]) async {
    await tester.runAsync(pumpEventQueue);
    for (var i = 0; i < milliseconds; i += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Starts the app for an account of [family], or for nobody.
  Future<void> open({AccountFamily? family}) async {
    usePhone(tester);
    container.read(sessionControllerProvider);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const ImeiHubApp()));
    if (family != null) await tester.runAsync(() => app.signIn(family));
    await pass(1400);
  }

  /// Starts it for somebody who looks around without an account.
  Future<void> browse() async {
    await open();
    container.read(entranceProvider.notifier).browse();
    await pass();
  }

  Future<void> go(AppDestination destination) async {
    router.to(destination);
    await pass();
  }

  Future<void> signIn(AccountFamily family, {Map<String, Object?> account = const {}}) async {
    await tester.runAsync(() => app.signIn(family, account: account));
    await pass();
  }

  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await pass();
  }

  /// Presses the back key of the phone.
  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await pass();
  }
}

/// A test of the whole app. Every page can read: the contract's own examples answer what [answers] (by path) does not. The app is
/// closed at the end, so that nothing of it runs on.
void wholeAppTest(
  String description,
  Future<void> Function(WholeApp app) body, {
  Map<String, Object?> answers = const {},
}) => testWidgets(description, (tester) async {
  final whole = WholeApp._(tester);
  for (final route in contractRoutes) {
    // The account itself comes with the sign-in.
    if (route.method == 'GET' && route.example != null && !route.path.endsWith('/me')) {
      answers.containsKey(route.path)
          ? whole.api.reply('GET', route.path, answers[route.path])
          : whole.api.example('GET', route.path);
    }
  }
  await body(whole);
  await tester.pumpWidget(const SizedBox());
  whole.container.dispose();
  await tester.pump(const Duration(seconds: 1));
});
