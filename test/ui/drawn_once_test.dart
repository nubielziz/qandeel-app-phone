import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/drawn_icon.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/pop_in.dart';
import 'package:imei_hub/app/ui/motion/seen.dart';
import 'package:imei_hub/app/ui/parts/shares_bar.dart';
import 'package:imei_hub/app/ui/parts/steps.dart';
import 'package:imei_hub/app/ui/parts/voice_wave.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

import 'support/pump.dart';

extension on WidgetTester {
  Future<void> play(int milliseconds) async {
    for (var i = 0; i < milliseconds; i += 20) {
      await pump(const Duration(milliseconds: 20));
    }
  }

  /// What the one picture inside [part] draws now.
  List<Invocation> drawn(Finder part) {
    final canvas = TestRecordingCanvas();
    renderObject<RenderBox>(find.descendant(of: part, matching: find.byType(CustomPaint)))
        .paint(TestRecordingPaintingContext(canvas), Offset.zero);
    return [for (final call in canvas.invocations) call.invocation];
  }
}

void main() {
  setUpAll(loadAppFont);

  group('a picture that plays once', () {
    late double way;
    Widget picture({bool play = true, Duration wait = Duration.zero, String? id}) => PlayOnce(
      duration: const Duration(milliseconds: 400),
      wait: wait,
      play: play,
      id: id,
      builder: (_, shown) => AnimatedBuilder(
        animation: shown,
        builder: (_, _) {
          way = shown.value;
          return const SizedBox(height: 100, child: Text('Picture'));
        },
      ),
    );

    testWidgets('waits until most of it is seen', (tester) async {
      usePhone(tester);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        themed(
          ListView(
            controller: scroll,
            padding: EdgeInsets.zero,
            children: [const SizedBox(height: 1000), picture(), const SizedBox(height: 1000)],
          ),
        ),
      );
      final screen = tester.getRect(find.byType(ListView)).height;
      await tester.play(600);
      expect(way, 0);

      scroll.jumpTo(1000 + 40 - screen);
      await tester.play(600);
      expect(way, 0, reason: 'only 40 of its 100 are seen');

      scroll.jumpTo(1000 + 70 - screen);
      await tester.play(200);
      expect(way, allOf(greaterThan(0), lessThan(1)));
      scroll.jumpTo(1000 - screen);
      await tester.play(400);
      expect(way, 1, reason: 'what has begun goes on to its end');
    });

    testWidgets('stands at its start first when it follows another one', (tester) async {
      await tester.pumpWidget(themed(picture(wait: const Duration(milliseconds: 200))));
      await tester.play(180);
      expect(way, 0);
      await tester.play(440);
      expect(way, 1);
    });

    testWidgets('waits for the word of the page and does not start again when it is built again', (tester) async {
      await tester.pumpWidget(themed(picture(play: false)));
      await tester.play(600);
      expect(way, 0);
      await tester.pumpWidget(themed(picture()));
      await tester.play(200);
      final before = way;
      await tester.pumpWidget(themed(picture()));
      expect(way, allOf(before, greaterThan(0)));
      await tester.play(300);
      await tester.pumpWidget(themed(picture()));
      expect(way, 1);
    });

    testWidgets('does not play again when a list builds it a second time, only on a new page', (tester) async {
      usePhone(tester);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      Widget page(String name) => themed(
        PageStorage(
          key: ValueKey(name),
          bucket: PageStorageBucket(),
          child: ListView.builder(
            controller: scroll,
            itemCount: 60,
            itemBuilder: (_, index) =>
                index == 0 ? picture(id: 'picture') : SizedBox(height: 100, child: Text('$index')),
          ),
        ),
      );
      await tester.pumpWidget(page('first'));
      await tester.play(600);
      expect(way, 1);

      scroll.jumpTo(4000);
      await tester.pump();
      expect(find.byType(PlayOnce, skipOffstage: false), findsNothing);
      way = 0;
      scroll.jumpTo(0);
      await tester.pump();
      expect(way, 1);

      await tester.pumpWidget(page('second'));
      expect(way, 0);
      await tester.play(600);
      expect(way, 1);
    });

    testWidgets('shows its end at once without animations, also when they are turned off in the middle', (
      tester,
    ) async {
      usePhone(tester, stillMotion: true);
      await tester.pumpWidget(themed(picture()));
      await tester.pump();
      expect(way, 1);
      expect(tester.hasRunningAnimations, isFalse);

      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await tester.pumpWidget(themed(KeyedSubtree(key: UniqueKey(), child: picture())));
      await tester.play(200);
      expect(way, lessThan(1));
      usePhone(tester, stillMotion: true);
      await tester.pump();
      await tester.pump();
      expect(way, 1);
    });

    testWidgets('shows its end at once with the Reduce Motion of an iPhone', (tester) async {
      usePhone(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(reduceMotion: true);
      await tester.pumpWidget(themed(picture()));
      await tester.pump();
      expect(way, 1);
      expect(tester.hasRunningAnimations, isFalse);
    });

    /// A part of [height] under [above] of other things, in a list of the whole screen.
    Widget inList(ScrollController scroll, {required double height, double above = 1000, double covered = 0}) => themed(
      ListView(
        controller: scroll,
        padding: EdgeInsets.zero,
        children: [
          SizedBox(height: above),
          PlayOnce(
            duration: const Duration(milliseconds: 400),
            covered: covered,
            builder: (_, shown) => AnimatedBuilder(
              animation: shown,
              builder: (_, _) {
                way = shown.value;
                return SizedBox(height: height);
              },
            ),
          ),
          const SizedBox(height: 1000),
        ],
      ),
    );

    testWidgets('that is higher than its window plays once most of the window shows it', (tester) async {
      usePhone(tester);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(inList(scroll, height: 2000));
      scroll.jumpTo(1000);
      await tester.play(600);
      expect(way, 1);
    });

    testWidgets('does not count what something floating covers at the lower edge', (tester) async {
      usePhone(tester);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(inList(scroll, height: 100, covered: 200));
      final screen = tester.getRect(find.byType(ListView)).height;
      scroll.jumpTo(1000 + 100 - screen);
      await tester.play(600);
      expect(way, 0, reason: 'all of it is behind what floats');

      scroll.jumpTo(1000 + 270 - screen);
      await tester.play(600);
      expect(way, 1);
    });
  });

  group('an icon that answers', () {
    double way(WidgetTester tester, [Finder? icon]) =>
        tester.widget<AppIcon>(icon ?? find.byType(AppIcon).last).progress!.value;
    Widget icon(LucideIcon icon, {bool first = true, bool? chosen}) =>
        themed(DrawnIcon(icon, first: first, chosen: chosen));

    testWidgets('draws itself, and so does the next one in its place', (tester) async {
      await tester.pumpWidget(icon(LucideIcons.check));
      expect(way(tester), 0);
      await tester.play(200);
      expect(way(tester), allOf(greaterThan(0), lessThan(1)));
      await tester.play(200);
      expect(way(tester), 1);

      await tester.pumpWidget(icon(LucideIcons.check));
      expect(way(tester), 1);
      await tester.pumpWidget(icon(LucideIcons.x));
      expect(way(tester), 0);
      await tester.play(400);
      expect(way(tester), 1);
    });

    testWidgets('is simply there where only another one is news', (tester) async {
      await tester.pumpWidget(icon(LucideIcons.eye, first: false));
      expect(way(tester), 1);
      await tester.pumpWidget(icon(LucideIcons.eyeOff, first: false));
      expect(way(tester), 0);
    });

    testWidgets('that was simply there is no news when it comes back', (tester) async {
      await tester.pumpWidget(icon(LucideIcons.copy, first: false));
      await tester.pumpWidget(icon(LucideIcons.check, first: false));
      await tester.play(100);
      // Also while the other one is still drawing itself.
      await tester.pumpWidget(icon(LucideIcons.copy, first: false));
      expect(way(tester), 1);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(icon(LucideIcons.check, first: false));
      expect(way(tester), 0);
      await tester.play(400);
    });

    testWidgets('that can be chosen draws itself over its faint shape, and never when it is let go', (tester) async {
      double shape() => tester
          .widget<FadeTransition>(find.descendant(of: find.byType(DrawnIcon), matching: find.byType(FadeTransition)))
          .opacity
          .value;
      await tester.pumpWidget(icon(LucideIcons.house, first: false, chosen: false));
      expect((way(tester), shape()), (1, 0));

      await tester.pumpWidget(icon(LucideIcons.house, first: false, chosen: true));
      await tester.play(100);
      expect(way(tester), lessThan(1));
      expect(shape(), greaterThan(0), reason: 'the place of the icon is never empty');
      await tester.play(400);
      expect((way(tester), shape()), (1, 0));

      await tester.pumpWidget(icon(LucideIcons.house, first: false, chosen: false));
      expect(way(tester), 1);
    });

    testWidgets('is there at once without animations', (tester) async {
      usePhone(tester, stillMotion: true);
      await tester.pumpWidget(icon(LucideIcons.check));
      expect(way(tester), 1);
      await tester.pumpWidget(icon(LucideIcons.x));
      expect(way(tester), 1);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('a digit', () {
    double shown(WidgetTester tester, String text) => tester
        .widget<FadeTransition>(find.ancestor(of: find.text(text), matching: find.byType(FadeTransition)).first)
        .opacity
        .value;

    testWidgets('grows into its place, one after the other', (tester) async {
      await tester.pumpWidget(
        themed(
          const Row(
            children: [
              PopIn(child: Text('1')),
              PopIn(order: 3, child: Text('2')),
            ],
          ),
        ),
      );
      await tester.play(80);
      expect(shown(tester, '1'), greaterThan(0));
      expect(shown(tester, '2'), 0);
      await tester.play(240);
      expect((shown(tester, '1'), shown(tester, '2')), (1, 1));
    });

    testWidgets('is simply there when it is no news, or without animations', (tester) async {
      await tester.pumpWidget(themed(const PopIn(play: false, child: Text('1'))));
      expect(shown(tester, '1'), 1);
      usePhone(tester, stillMotion: true);
      await tester.pumpWidget(themed(const PopIn(key: ValueKey(2), child: Text('2'))));
      expect(shown(tester, '2'), 1);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  testWidgets('a count swells for every new one and is back at its size, not for the one that was there', (
    tester,
  ) async {
    double size() => tester
        .widget<Transform>(find.descendant(of: find.byType(Pop), matching: find.byType(Transform)).first)
        .transform
        .getMaxScaleOnAxis();
    Widget count(int count) => themed(Pop(signal: count, child: Text('$count')));
    await tester.pumpWidget(count(2));
    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(count(3));
    await tester.play(100);
    expect(size(), allOf(greaterThan(1.15), lessThanOrEqualTo(1 + Motion.popBy + 0.001)));
    await tester.play(260);
    expect(tester.hasRunningAnimations, isFalse);
    if (tester.any(find.descendant(of: find.byType(Pop), matching: find.byType(Transform)))) expect(size(), 1);

    await tester.pumpWidget(count(2));
    await tester.play(100);
    expect(size(), 1, reason: 'a number that went down is no news');
    expect(tester.hasRunningAnimations, isFalse);
  });

  group('a bar of shares', () {
    Iterable<double> widths(WidgetTester tester) => [
      for (final part in tester.renderObjectList<RenderBox>(
        find.descendant(of: find.byType(SharesBar), matching: find.byType(DecoratedBox)),
      ))
        part.size.width,
    ];
    Widget bar(List<(int, Color)> parts) => themed(Center(child: SizedBox(width: 303, child: SharesBar(parts))));

    testWidgets('divides its length by what each part counts', (tester) async {
      await tester.pumpWidget(bar(const [(3, AppColors.gold), (1, AppColors.markRefused)]));
      expect(widths(tester), [225, 75]);
    });

    testWidgets('keeps the smallest part visible and leaves out what is nothing', (tester) async {
      await tester.pumpWidget(bar(const [(100000, AppColors.gold), (0, AppColors.stageTrack), (1, AppColors.onStage)]));
      expect(widths(tester), hasLength(2));
      expect(widths(tester).last, greaterThan(4));
    });

    testWidgets('is an empty track when there is nothing at all', (tester) async {
      await tester.pumpWidget(bar(const [(0, AppColors.gold), (0, AppColors.onStage)]));
      expect(widths(tester), [303]);
      final track = tester.widget<DecoratedBox>(
        find.descendant(of: find.byType(SharesBar), matching: find.byType(DecoratedBox)),
      );
      expect((track.decoration as BoxDecoration).color, AppColors.stageTrack);
    });

    testWidgets('is uncovered from its start', (tester) async {
      double uncovered() {
        final clip = tester.widget<ClipRect>(
          find.descendant(of: find.byType(SharesBar), matching: find.byType(ClipRect)),
        );
        return clip.clipper!.getClip(const Size(300, 10)).width;
      }

      await tester.pumpWidget(bar(const [(1, AppColors.gold), (1, AppColors.onStage)]));
      expect(uncovered(), 0);
      await tester.play(300);
      expect(uncovered(), allOf(greaterThan(0), lessThan(300)));
      await tester.play(700);
      expect(uncovered(), 300);
    });
  });

  testWidgets('a spoken order turns gold from its start, and is all gold when it was heard', (tester) async {
    Set<Color> colors() => {
      for (final call in tester.drawn(find.byType(VoiceWave)))
        if (call.memberName == #drawRRect) (call.positionalArguments[1] as Paint).color,
    };
    Widget wave(double way) => themed(SizedBox(width: 240, child: VoiceWave(AlwaysStoppedAnimation(way))));
    await tester.pumpWidget(wave(0));
    expect(colors(), {isSameColorAs(AppColors.stageTrack)});
    await tester.pumpWidget(wave(0.5));
    expect(colors(), containsAll([isSameColorAs(AppColors.stageTrack), isSameColorAs(AppColors.gold)]));
    await tester.pumpWidget(wave(1));
    expect(colors(), {isSameColorAs(AppColors.gold)});
  });

  group('the steps of an order', () {
    Widget steps(StepPhase last, {bool play = true}) => themed(
      StepList([
        const OrderStep('Order received', state: StepPhase.done),
        const OrderStep('Payment received', state: StepPhase.done),
        const OrderStep('Processing', state: StepPhase.now),
        OrderStep('Completed', state: last),
      ], play: play),
    );

    /// How much of each line between the steps is filled.
    List<double> filled(WidgetTester tester) => [
      for (final line in tester.renderObjectList<RenderBox>(
        find.descendant(of: find.byType(StepList), matching: find.byType(CustomPaint)),
      ))
        if (line.size.width == 2) _filled(line),
    ];

    testWidgets('are named from the first frame, and their lines fill one after another', (tester) async {
      await tester.pumpWidget(steps(StepPhase.next, play: false));
      for (final name in ['Order received', 'Payment received', 'Processing', 'Completed']) {
        expect(find.text(name), findsOneWidget);
      }
      expect(filled(tester), [0, 0, 0]);
      expect(tester.hasRunningAnimations, isFalse);

      await tester.pumpWidget(steps(StepPhase.next));
      await tester.play(300);
      expect(filled(tester), [1, allOf(greaterThan(0), lessThan(1)), 0]);
      await tester.play(660);
      expect(filled(tester), [1, 1, 0], reason: 'the last step was not reached');
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('fill the line to a step that is reached while the page is open', (tester) async {
      await tester.pumpWidget(steps(StepPhase.next));
      await tester.play(960);
      await tester.pumpWidget(steps(StepPhase.done));
      await tester.play(100);
      expect(filled(tester), [1, 1, allOf(greaterThan(0), lessThan(1))]);
      await tester.play(400);
      expect(filled(tester), [1, 1, 1]);
    });

    testWidgets('leave the line into a refusal as it was: it did not go well up to there', (tester) async {
      await tester.pumpWidget(steps(StepPhase.refused));
      await tester.play(960);
      expect(filled(tester), [1, 1, 0]);
    });
  });
}

/// How much of the height of [line] its second colour covers.
double _filled(RenderBox line) {
  final canvas = TestRecordingCanvas();
  line.paint(TestRecordingPaintingContext(canvas), Offset.zero);
  final rects = [
    for (final call in canvas.invocations)
      if (call.invocation.memberName == #drawRect) call.invocation.positionalArguments.first as Rect,
  ];
  return rects.length < 2 ? 0 : rects[1].height / rects[0].height;
}
