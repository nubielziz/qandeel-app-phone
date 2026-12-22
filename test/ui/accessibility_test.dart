import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

import 'support/pump.dart';
import 'support/screens.dart';

void main() {
  setUpAll(loadAppFont);

  final pages = {
    for (final MapEntry(key: name, value: page) in screens.entries) name: (Builder(builder: page), designPhone.height),
    for (final MapEntry(key: name, value: (page, height)) in parts.entries) 'parts: $name': (page, height),
  };
  for (final MapEntry(key: name, value: (page, height)) in pages.entries) {
    for (final brightness in Brightness.values) {
      testWidgets('$name, ${brightness.name}: targets of 48 dp with a name', (tester) async {
        final semantics = tester.ensureSemantics();
        usePhone(tester, size: Size(designPhone.width, height), stillMotion: true);
        await showScreen(tester, page, brightness);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        semantics.dispose();
      });
    }
  }

  // Computed from the colours themselves: Flutter's own guideline guesses them from the pixels, and an icon or the light of the
  // stage beside a text misleads it.
  for (final (name, colors) in [('light', AppColors.light), ('dark', AppColors.dark)]) {
    test('text is readable on its ground, $name', () {
      final pairs = {
        for (final ground in [colors.page, colors.surface, colors.over])
          for (final ink in [colors.ink, colors.inkSoft, colors.inkFaint, colors.accentInk, colors.danger])
            (ink, ground),
        (colors.ink, colors.sunken),
        (colors.inkSoft, colors.sunken),
        (colors.accentInk, colors.accentSoft),
        (colors.navigationInk, colors.over),
        (colors.disabledInk, colors.disabled),
        (colors.inkSoft, colors.segment),
        (colors.onSegmentChosen, colors.segmentChosen),
        (colors.onNotice, colors.notice),
        (colors.success, colors.successSoft),
        (colors.success, colors.surface),
        (colors.warning, colors.warningSoft),
        (colors.danger, colors.dangerSoft),
        (AppColors.onPrimary, colors.primary),
        (AppColors.onPrimary, colors.sendIdle),
        (colors.onStep, colors.step),
        (colors.ink, colors.reply),
        (colors.inkFaint, colors.reply),
        (AppColors.onStage, colors.logoGround),
        (AppColors.onStage, AppColors.done),
        (colors.onStageButton, colors.stageButton),
        for (final ground in [colors.stage, colors.stageRaised]) ...[
          (AppColors.onStage, ground),
          (colors.stageInkSoft, ground),
          (AppColors.gold, ground),
          (AppColors.stageLink, ground),
          (AppColors.stageWarning, ground),
          (AppColors.onStage, Color.alphaBlend(AppColors.stageQuiet, ground)),
          (AppColors.onStage, Color.alphaBlend(AppColors.stageMark, ground)),
        ],
        (AppColors.onStage, colors.welcome),
        (colors.welcomeInkSoft, colors.welcome),
        (AppColors.onBadge, AppColors.badge),
        (AppColors.onGold, AppColors.gold),
      };
      final weak = [
        for (final (ink, ground) in pairs)
          if (_contrast(ink, ground) < 4.5) '$ink on $ground: ${_contrast(ink, ground).toStringAsFixed(2)}',
      ];
      expect(weak, isEmpty);
    });

    test('the outline of a control is visible on its ground, $name', () {
      for (final ground in [colors.page, colors.surface, colors.over]) {
        for (final outline in [colors.control, colors.primary, colors.radio]) {
          expect(_contrast(outline, ground), greaterThanOrEqualTo(3), reason: '$outline on $ground');
        }
      }
    });
  }
}

double _contrast(Color a, Color b) {
  final (first, second) = (a.computeLuminance(), b.computeLuminance());
  final (light, dark) = first > second ? (first, second) : (second, first);
  return (light + 0.05) / (dark + 0.05);
}
