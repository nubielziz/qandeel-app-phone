import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/gallery/motion_demos.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:material_ui/material_ui.dart';

import 'support/golden.dart';
import 'support/pump.dart';
import 'support/screens.dart';

void main() {
  setUpAll(loadAppFont);

  for (final MapEntry(key: name, value: page) in screens.entries) {
    for (final brightness in Brightness.values) {
      testWidgets('$name, ${brightness.name}', (tester) async {
        usePhone(tester, stillMotion: true);
        await showScreen(tester, Builder(builder: page), brightness);
        await shoot(tester, '${name}_${brightness.name}');
      });
    }
    for (final (size, text, end) in [
      (smallPhone, 1.0, 'small'),
      (designPhone, 1.3, 'text_1.3'),
      (smallPhone, 2.0, 'small_text_2.0'),
    ]) {
      testWidgets('$name, $end', (tester) async {
        usePhone(tester, size: size, text: text, stillMotion: true);
        await showScreen(tester, Builder(builder: page), Brightness.light);
        await shoot(tester, '${name}_$end');
      });
    }
  }

  for (final MapEntry(key: name, value: (page, height)) in parts.entries) {
    for (final brightness in Brightness.values) {
      testWidgets('parts: $name, ${brightness.name}', (tester) async {
        usePhone(tester, size: Size(designPhone.width, height), stillMotion: true);
        await showScreen(tester, page, brightness);
        await shoot(tester, 'parts_${name}_${brightness.name}');
      });
    }
    for (final text in [1.0, 1.3, 2.0]) {
      testWidgets('parts: $name fit a small phone with text $text', (tester) async {
        usePhone(tester, size: Size(smallPhone.width, 3 * height), text: text, stillMotion: true);
        await showScreen(tester, page, Brightness.light);
        if (text == 2) await shoot(tester, 'parts_${name}_small_text_2.0');
      });
    }
  }

  for (final stage in [OrbitStage.completed, OrbitStage.rejected]) {
    testWidgets('an order that is ${stage.name}', (tester) async {
      usePhone(tester, size: const Size(412, 420), stillMotion: true);
      await showScreen(
        tester,
        AppPage(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: OrderNews(stage: stage),
          ),
        ),
        Brightness.dark,
      );
      await shoot(tester, 'order_${stage.name}');
    });
  }
}
