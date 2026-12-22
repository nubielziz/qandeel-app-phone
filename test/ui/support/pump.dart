import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:material_ui/material_ui.dart';

/// The phone of the design, the smallest phone the app supports, and the text sizes every screen must bear.
const designPhone = Size(412, 915);
const smallPhone = Size(360, 640);
const textSizes = [1.0, 1.3, 2.0];

/// Loads the app's own font: without it a test draws every letter as a box.
Future<void> loadAppFont() => (FontLoader(AppType.family)..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();

/// The measures of the phone a test runs on. The bars are those of a phone with gestures.
void usePhone(WidgetTester tester, {Size size = designPhone, double text = 1, bool stillMotion = false}) {
  final view = tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..padding = const FakeViewPadding(top: 44, bottom: 24)
    ..viewPadding = const FakeViewPadding(top: 44, bottom: 24);
  addTearDown(view.reset);
  tester.platformDispatcher
    ..textScaleFactorTestValue = text
    ..accessibilityFeaturesTestValue = FakeAccessibilityFeatures(disableAnimations: stillMotion);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

/// Shows [child] in the app's theme, on the page or on the dark stage.
Widget themed(
  Widget child, {
  Brightness brightness = Brightness.light,
  bool stage = false,
  ProviderContainer? container,
}) {
  final app = MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: appTheme(brightness),
    home: Builder(
      builder: (context) => ColoredBox(
        color: stage ? context.colors.stage : context.colors.page,
        child: DefaultTextStyle(
          style: AppType.body.copyWith(color: stage ? AppColors.onStage : context.colors.ink),
          child: child,
        ),
      ),
    ),
  );
  return container == null ? ProviderScope(child: app) : UncontrolledProviderScope(container: container, child: app);
}

/// Decodes the pictures on screen. A widget test does not wait for them by itself.
Future<void> loadPictures(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage((element.widget as Image).image, element);
    }
  });
  await tester.pump();
}
