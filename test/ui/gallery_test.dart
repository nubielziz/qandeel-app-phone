import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/gallery/demo.dart';
import 'package:imei_hub/app/ui/gallery/gallery.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:material_ui/material_ui.dart';

import 'support/golden.dart';
import 'support/pump.dart';

Future<void> _open(WidgetTester tester, {Size size = const Size(412, 1500)}) async {
  usePhone(tester, size: size);
  addTearDown(() => timeDilation = 1);
  await tester.pumpWidget(
    ProviderScope(overrides: [jsonStoreProvider.overrideWithValue(MemoryJsonStore())], child: const GalleryApp()),
  );
  await tester.pump();
}

Future<void> _wait(WidgetTester tester, [int milliseconds = 1500]) async {
  for (var i = 0; i < milliseconds; i += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _pages = [
  'Cold start',
  'Ring',
  'Payment',
  'Page and picture',
  'Tabs',
  'Touch',
  'Lists and loading',
  'Drawn once',
  'Pull to refresh',
  'Buttons and fields',
  'Cards and rows',
  'Bars and messages',
  'Ring, type and icons',
];

void main() {
  setUpAll(loadAppFont);

  for (final page in _pages) {
    testWidgets('"$page" opens, plays every demo again and closes in the middle', (tester) async {
      await _open(tester);
      await tester.tap(find.text(page));
      await _wait(tester);
      expect(find.text('Gallery'), findsNothing);
      final replays = find.bySemanticsLabel(RegExp('^Replay '));
      for (var i = 0; i < replays.evaluate().length; i++) {
        await tester.ensureVisible(replays.at(i));
        await tester.tap(replays.at(i));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpWidget(const SizedBox());
      await _wait(tester, 5000);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the theme, the text size and the switches reach every page', (tester) async {
    await _open(tester);
    await tester.tap(find.text('Dark'));
    await tester.tap(find.text('1.3'));
    await tester.tap(find.widgetWithText(SwitchRow, 'Remove animations'));
    await _wait(tester);
    await tester.tap(find.text('Cards and rows'));
    await _wait(tester);
    final context = tester.element(find.byType(DemoPage));
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(MediaQuery.textScalerOf(context).scale(10), 13);
    expect(MediaQuery.disableAnimationsOf(context), isTrue);
  });

  for (final theme in ['Light', 'Dark']) {
    testWidgets('its contents, ${theme.toLowerCase()}', (tester) async {
      await _open(tester);
      await tester.tap(find.text(theme));
      await _wait(tester);
      await expectScreenshot(tester, find.byType(MaterialApp), 'gallery_${theme.toLowerCase()}');
    });
  }
}
