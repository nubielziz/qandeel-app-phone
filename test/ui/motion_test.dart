import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/loop.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/new_row.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/motion/rolling_text.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/orbit_shape.dart';
import 'package:imei_hub/app/ui/parts/imei_boxes.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/scan_frame.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:material_ui/material_ui.dart';

import 'support/pump.dart';

extension on WidgetTester {
  Future<void> play(int milliseconds) async {
    for (var i = 0; i < milliseconds; i += 20) {
      await pump(const Duration(milliseconds: 20));
    }
  }

  /// Long enough for every spring to stand still.
  Future<void> rest() => play(2000);

  /// How much of [part] is seen through every fade around it.
  double seen(Finder part) => [
    for (final fade in widgetList<FadeTransition>(find.ancestor(of: part, matching: find.byType(FadeTransition))))
      fade.opacity.value,
    for (final fade in widgetList<Opacity>(find.ancestor(of: part, matching: find.byType(Opacity)))) fade.opacity,
  ].fold(1, (all, one) => all * one);

  double top(String text) => getTopLeft(find.text(text)).dy;

  /// What the one picture inside [part] draws now.
  Iterable<Invocation> drawn(Type part) {
    final canvas = TestRecordingCanvas();
    renderObject<RenderBox>(find.descendant(of: find.byType(part), matching: find.byType(CustomPaint)))
        .paint(TestRecordingPaintingContext(canvas), Offset.zero);
    return canvas.invocations.map((call) => call.invocation);
  }

  /// The touches of the phone from here on.
  List<Object?> touches() {
    final touches = <Object?>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') touches.add(call.arguments);
      return null;
    });
    addTearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    return touches;
  }
}

void main() {
  setUpAll(loadAppFont);

  group('a list', () {
    Widget list(int count, {Key? key, ScrollController? scroll}) => themed(
      Arrivals(
        count: count,
        child: ListView.builder(
          key: key,
          controller: scroll,
          itemCount: count,
          itemBuilder: (context, index) => Arrival(
            index: index,
            child: SizedBox(height: 40, child: Text('$index')),
          ),
        ),
      ),
    );

    testWidgets('opens with eight rising entries at most, one after another, and the rest fades in with the last', (
      tester,
    ) async {
      usePhone(tester);
      await tester.pumpWidget(list(12));
      expect([for (var i = 0; i < 12; i++) tester.seen(find.text('$i'))], everyElement(0));
      final low = tester.top('0');
      final later = tester.top('9');

      await tester.play(120);
      expect(tester.seen(find.text('0')), greaterThan(tester.seen(find.text('1'))));
      expect(tester.seen(find.text('1')), greaterThan(tester.seen(find.text('2'))));
      expect(tester.seen(find.text('7')), 0);

      await tester.play(460);
      expect([for (var i = 0; i < 12; i++) tester.seen(find.text('$i'))], everyElement(1));
      expect(low - tester.top('0'), Motion.rise);
      expect(tester.top('9'), later);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('only fades a later page in, and leaves the entries before it alone', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(list(3));
      await tester.play(600);
      await tester.pumpWidget(list(5));
      expect([for (var i = 0; i < 5; i++) tester.seen(find.text('$i'))], [1, 1, 1, 0, 0]);
      final place = tester.top('3');

      await tester.play(100);
      expect(tester.seen(find.text('3')), allOf(greaterThan(0), lessThan(1), tester.seen(find.text('4'))));
      expect(tester.top('3'), place);
      await tester.play(220);
      expect(tester.seen(find.text('4')), 1);
    });

    testWidgets('replays nothing when it is scrolled or read again', (tester) async {
      usePhone(tester);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(list(60, scroll: scroll));
      await tester.play(600);

      scroll.jumpTo(1400);
      await tester.pump();
      expect(find.text('0'), findsNothing);
      expect(tester.seen(find.text('40')), 1);
      scroll.jumpTo(0);
      await tester.pump();
      expect(tester.seen(find.text('0')), 1);

      await tester.pumpWidget(list(20, key: UniqueKey()));
      expect(tester.seen(find.text('0')), 1);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  testWidgets('what follows the ring waits for its word, then rises without starting again', (tester) async {
    usePhone(tester);
    Widget row({required bool play}) => themed(RiseIn(play: play, order: 2, child: const Text('Refunded')));
    await tester.pumpWidget(row(play: false));
    await tester.rest();
    expect(tester.seen(find.text('Refunded')), 0);

    await tester.pumpWidget(row(play: true));
    await tester.play(160);
    final before = tester.seen(find.text('Refunded'));
    await tester.pumpWidget(row(play: true));
    expect(tester.seen(find.text('Refunded')), allOf(before, greaterThan(0)));
    await tester.play(200);
    expect(tester.seen(find.text('Refunded')), 1);
  });

  group('loading', () {
    Widget page({required bool ready}) =>
        themed(LoadingSwap(ready: ready, waiting: const Text('Grey'), child: const Text('Content')));
    final grey = find.text('Grey');

    testWidgets('shows nothing grey for a fast answer', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(page(ready: false));
      await tester.pump(const Duration(milliseconds: 199));
      expect(tester.seen(grey), 0);
      await tester.pumpWidget(page(ready: true));
      for (var i = 0; i < 20; i++) {
        await tester.play(20);
        if (tester.any(grey)) expect(tester.seen(grey), 0);
      }
      expect(tester.seen(find.text('Content')), 1);
    });

    testWidgets('fades from grey into the content, and waits again the next time', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(page(ready: false));
      await tester.play(200);
      await tester.play(320);
      expect(tester.seen(grey), 1);

      await tester.pumpWidget(page(ready: true));
      expect((tester.seen(grey), tester.seen(find.text('Content'))), (1, 0));
      await tester.play(100);
      expect(tester.seen(grey), inExclusiveRange(0, 1));
      expect(tester.seen(find.text('Content')), inExclusiveRange(0, 1));
      await tester.play(220);
      expect(grey, findsNothing);

      await tester.pumpWidget(page(ready: false));
      await tester.play(180);
      expect(tester.seen(grey), 0);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('a new page covers the old one, which stays whole until then', (tester) async {
    usePhone(tester);
    Widget page(String name) => themed(PageSwap(child: Text(name, key: ValueKey(name))));
    await tester.pumpWidget(page('Old'));
    await tester.pumpWidget(page('New'));
    var before = tester.seen(find.text('New'));
    expect(before, 0);
    while (tester.any(find.text('Old'))) {
      expect(tester.seen(find.text('Old')), 1);
      await tester.play(20);
      expect(tester.seen(find.text('New')), greaterThanOrEqualTo(before));
      before = tester.seen(find.text('New'));
    }
    expect(before, 1);
  });

  group('an amount', () {
    Widget amount(String text) => themed(Center(child: RollingText(text, style: AppType.balance)));

    /// Where each digit is painted: two at one place where one digit turns into the next.
    List<Offset> digits(WidgetTester tester) => [
      for (final call in tester.drawn(RollingText))
        if (call.memberName == #drawParagraph) call.positionalArguments[1] as Offset,
    ];

    testWidgets('rolls the digits that change and ends as the exact text', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(amount(r'$3,193.85'));
      await tester.pumpWidget(amount(r'$3,193.85'));
      expect(tester.hasRunningAnimations, isFalse);

      await tester.pumpWidget(amount(r'$3,193.27'));
      expect(find.semantics.byLabel(r'$3,193.27'), findsOneWidget);
      await tester.play(100);
      final places = digits(tester);
      expect({for (final place in places) place.dx}, hasLength(r'$3,193.27'.length));
      expect({
        for (final place in places)
          if (place.dy != 0) place.dx,
      }, hasLength(2));

      await tester.play(520);
      expect(find.text(r'$3,193.27'), findsOneWidget);
      expect(find.descendant(of: find.byType(RollingText), matching: find.byType(CustomPaint)), findsNothing);
      expect(find.semantics.byLabel(r'$3,193.27'), findsOneWidget);
    });

    testWidgets('that changes again in the middle goes on from the digits on screen', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(amount(r'$10.00'));
      await tester.pumpWidget(amount(r'$90.00'));
      await tester.play(100);
      final before = digits(tester);
      expect(before.map((place) => place.dy), contains(isNot(0)));
      await tester.pumpWidget(amount(r'$40.00'));
      expect(digits(tester), before);
      await tester.play(620);
      expect(find.text(r'$40.00'), findsOneWidget);
    });
  });

  group('a loop', () {
    late Animation<double> loop;
    Widget part({bool running = true}) => Loop(
      period: const Duration(seconds: 1),
      rest: 0.5,
      running: running,
      builder: (context, animation) {
        loop = animation;
        return const SizedBox(height: 50);
      },
    );

    Future<void> expectStill(WidgetTester tester) async {
      final before = loop.value;
      await tester.play(200);
      expect(loop.value, before);
      expect(tester.hasRunningAnimations, isFalse);
    }

    testWidgets('stops out of sight and goes on from there', (tester) async {
      usePhone(tester);
      final scroll = ScrollController(initialScrollOffset: 1000);
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        themed(
          SingleChildScrollView(
            controller: scroll,
            child: Column(children: [part(), const SizedBox(height: 3000)]),
          ),
        ),
      );
      await tester.pump();
      await expectStill(tester);

      scroll.jumpTo(0);
      await tester.play(200);
      expect(loop.value, greaterThan(0.5));
      scroll.jumpTo(1000);
      await tester.pump();
      await expectStill(tester);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('goes on when it comes into sight without a scroll', (tester) async {
      usePhone(tester);
      Widget page({required double above}) => themed(
        SingleChildScrollView(
          child: Column(
            children: [
              SizedBox(height: above),
              part(),
              const SizedBox(height: 3000),
            ],
          ),
        ),
      );
      await tester.pumpWidget(page(above: 1500));
      await tester.pump();
      await expectStill(tester);

      await tester.pumpWidget(page(above: 20));
      final before = loop.value;
      await tester.play(200);
      expect(loop.value, greaterThan(before));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('stops under another page', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(themed(part()));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(navigator.push<void>(MaterialPageRoute(builder: (_) => const SizedBox())));
      await tester.rest();
      await expectStill(tester);

      navigator.pop();
      await tester.rest();
      final before = loop.value;
      await tester.play(100);
      expect(loop.value, isNot(before));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('stands at its rest when nothing is awaited or animations are turned off in the middle', (
      tester,
    ) async {
      usePhone(tester);
      await tester.pumpWidget(themed(part()));
      await tester.play(200);
      final before = loop.value;
      await tester.pumpWidget(themed(part(running: false)));
      expect(loop.value, before, reason: 'it goes to its rest and does not jump there');
      await tester.play(300);
      expect(loop.value, 0.5);
      await expectStill(tester);

      await tester.pumpWidget(themed(part()));
      await tester.play(200);
      expect(loop.value, isNot(0.5));
      usePhone(tester, stillMotion: true);
      await tester.pump();
      expect(loop.value, 0.5);
      await expectStill(tester);
    });
  });

  testWidgets('a field shakes once for every new error, not for one that was there before', (tester) async {
    usePhone(tester);
    Widget field(String? error) => themed(
      Center(
        child: Shake(signal: error, child: const Text('Password')),
      ),
    );
    double aside() => tester.getCenter(find.text('Password')).dx - designPhone.width / 2;
    Future<double> widest() async {
      var widest = 0.0;
      for (var i = 0; i < 20; i++) {
        await tester.play(20);
        if (aside().abs() > widest) widest = aside().abs();
      }
      expect(aside(), 0);
      return widest;
    }

    await tester.pumpWidget(field('Wrong'));
    expect(await widest(), 0);
    await tester.pumpWidget(field('Too short'));
    expect(await widest(), closeTo(Motion.shakeBy, 0.5));
    await tester.pumpWidget(field('Too short'));
    expect(await widest(), 0);
    await tester.pumpWidget(field(null));
    expect(await widest(), 0);
    await tester.pumpWidget(field('Too short'));
    expect(await widest(), closeTo(Motion.shakeBy, 0.5));
  });

  testWidgets('a live row pushes the others down, a known one is simply there', (tester) async {
    usePhone(tester);
    Widget rows({required bool live}) => themed(
      Column(
        children: [
          if (live) const NewRow(key: ValueKey(2), isNew: true, child: SizedBox(height: 60)),
          const NewRow(
            key: ValueKey(1),
            isNew: false,
            child: SizedBox(height: 60, child: Text('Known')),
          ),
        ],
      ),
    );
    await tester.pumpWidget(rows(live: false));
    expect((tester.top('Known'), tester.seen(find.text('Known'))), (0, 1));
    await tester.pumpWidget(rows(live: true));
    expect(tester.top('Known'), 0);
    await tester.play(100);
    expect(tester.top('Known'), inExclusiveRange(0, 60));
    await tester.play(220);
    expect(tester.top('Known'), 60);
  });

  testWidgets('a message that closes stays readable but silent, and opens again from where it is', (tester) async {
    usePhone(tester);
    Widget page(String? message) => themed(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Opening(child: message == null ? null : SizedBox(height: 40, child: Text(message))),
          const Text('Below'),
        ],
      ),
    );
    await tester.pumpWidget(page('Wrong'));
    expect(tester.top('Below'), 40);

    await tester.pumpWidget(page(null));
    await tester.play(80);
    final place = tester.top('Below');
    expect(place, inExclusiveRange(0, 40));
    expect(find.text('Wrong'), findsOneWidget);
    expect(find.semantics.byLabel('Wrong'), findsNothing);

    await tester.pumpWidget(page('Too short'));
    expect(tester.top('Below'), place);
    expect(find.semantics.byLabel('Too short'), findsOneWidget);
    await tester.play(260);
    expect(tester.top('Below'), 40);
  });

  testWidgets('a pill that is sent back in the middle turns around where it is', (tester) async {
    usePhone(tester);
    late double place;
    Widget pill(double target) => themed(
      SpringBetween(
        target: target,
        builder: (context, value) {
          place = value;
          return const SizedBox();
        },
      ),
    );
    await tester.pumpWidget(pill(0));
    await tester.pumpWidget(pill(1));
    await tester.play(80);
    final before = place;
    expect(before, inExclusiveRange(0, 1));
    await tester.pumpWidget(pill(0));
    expect(place, before);
    await tester.play(20);
    expect(place, greaterThan(before), reason: 'it keeps its speed');
    await tester.rest();
    expect((place, tester.hasRunningAnimations), (0, false));
  });

  group('a press', () {
    double scale(WidgetTester tester) => tester
        .widget<Transform>(find.descendant(of: find.byType(Pressable), matching: find.byType(Transform)))
        .transform
        .entry(0, 0);
    Widget button(VoidCallback? onTap) => themed(
      Center(
        child: Pressable(onTap: onTap, child: const SizedBox.square(dimension: 100)),
      ),
    );

    testWidgets('acts at once and still shows a quick tap whole', (tester) async {
      usePhone(tester);
      var taps = 0;
      await tester.pumpWidget(button(() => taps++));
      await tester.tap(find.byType(Pressable));
      expect(taps, 1);
      final scales = <double>[];
      for (var i = 0; i < 50; i++) {
        await tester.play(20);
        scales.add(scale(tester));
      }
      expect(scales.reduce((a, b) => a < b ? a : b), closeTo(Motion.pressed, 0.001));
      expect((scales.last, tester.hasRunningAnimations), (1, false));
    });

    testWidgets('lets go when the button is switched off under the finger', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(button(() {}));
      final finger = await tester.startGesture(tester.getCenter(find.byType(Pressable)));
      await tester.play(400);
      expect(scale(tester), closeTo(Motion.pressed, 0.001));
      await tester.pumpWidget(button(null));
      await tester.rest();
      expect(scale(tester), 1);
      await finger.up();
    });
  });

  testWidgets('fields that are refused together give one touch', (tester) async {
    final touches = tester.touches();
    Haptics.refusal();
    Haptics.refusal();
    expect(touches, hasLength(1));
    tester.binding.scheduleFrame();
    await tester.play(20);
    Haptics.refusal();
    expect(touches, hasLength(2));
  });

  group('pull to refresh', () {
    late List<Completer<void>> reads;
    setUp(() => reads = []);

    Future<void> open(WidgetTester tester, {bool stillMotion = false, Future<void> Function()? onRefresh}) async {
      usePhone(tester, stillMotion: stillMotion);
      await tester.pumpWidget(
        themed(
          PullToRefresh(
            onRefresh: onRefresh ?? () => (reads..add(Completer())).last.future,
            child: ListView(
              padding: EdgeInsets.zero,
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [Text('First')],
            ),
          ),
        ),
      );
    }

    Future<TestGesture> pull(WidgetTester tester, double by) async {
      final finger = await tester.startGesture(const Offset(200, 300));
      for (var moved = 0.0; moved < by; moved += 20) {
        await finger.moveBy(const Offset(0, 20));
      }
      await tester.pump();
      return finger;
    }

    OrbitValue ring(WidgetTester tester) => tester.widget<Orbit>(find.byType(Orbit)).value.value;

    testWidgets('moves the ball with the finger and forgets a short pull', (tester) async {
      await open(tester);
      final finger = await pull(tester, 60);
      final (place, ball) = (tester.top('First'), ring(tester).travelled);
      expect(place, greaterThan(0));
      await finger.moveBy(const Offset(0, 20));
      await tester.pump();
      expect(tester.top('First'), greaterThan(place));
      expect(ring(tester).travelled, greaterThan(ball));
      await finger.up();
      await tester.rest();
      expect((reads.length, tester.top('First'), tester.hasRunningAnimations), (0, 0, false));
    });

    testWidgets('reads once, keeps the ball in orbit meanwhile, then goes back', (tester) async {
      await open(tester);
      await (await pull(tester, 240)).up();
      await tester.rest();
      final (place, turn) = (tester.top('First'), ring(tester).turn);
      expect(place, greaterThan(0));
      await tester.play(100);
      expect(ring(tester).turn, isNot(turn));

      await (await pull(tester, 240)).up();
      await tester.play(100);
      expect((reads.length, tester.top('First')), (1, place));

      reads.single.complete();
      await tester.rest();
      expect((reads.length, tester.top('First'), tester.hasRunningAnimations), (1, 0, false));

      await (await pull(tester, 240)).up();
      expect(reads, hasLength(2));
      await tester.pumpWidget(const SizedBox());
      reads.last.complete();
      await tester.pump();
    });

    testWidgets('goes back also after an error', (tester) async {
      await open(tester, onRefresh: () => Future.delayed(Motion.enter, () => throw const FormatException()));
      final finger = await pull(tester, 240);
      final errors = <Object>[];
      await runZonedGuarded(finger.up, (error, _) => errors.add(error));
      await tester.play(200);
      expect(tester.top('First'), greaterThan(0));
      await tester.rest();
      expect(errors, [isFormatException]);
      expect((tester.top('First'), tester.hasRunningAnimations), (0, false));
    });

    testWidgets('works without animations and from a screen reader', (tester) async {
      await open(tester, stillMotion: true);
      await (await pull(tester, 240)).up();
      await tester.pump();
      expect(reads, hasLength(1));
      expect(tester.top('First'), greaterThan(0));
      expect(tester.hasRunningAnimations, isFalse);
      reads.last.complete();
      await tester.play(40);
      expect(tester.top('First'), 0);

      for (var i = 0; i < 2; i++) {
        tester.semantics.customAction(
          find.semantics.byAction(SemanticsAction.customAction),
          const CustomSemanticsAction(label: 'Refresh'),
        );
      }
      expect(reads, hasLength(2));
      reads.last.complete();
      await tester.play(40);
      expect((tester.top('First'), tester.hasRunningAnimations), (0, false));
    });
  });

  group('a sheet', () {
    late Future<String?> answer;

    Future<void> open(WidgetTester tester, {Widget? child, bool stillMotion = false}) async {
      usePhone(tester, stillMotion: stillMotion);
      await tester.pumpWidget(themed(const SizedBox.expand()));
      answer = showSheet<String>(
        tester.element(find.byType(SizedBox)),
        builder: (context) =>
            child ??
            GestureDetector(
              onTap: () => Navigator.pop(context, 'Yes'),
              child: const SizedBox(height: 400, width: double.infinity, child: Text('Sheet')),
            ),
      );
      await tester.pump();
    }

    /// A finger that already drags.
    Future<TestGesture> grab(WidgetTester tester, {String text = 'Sheet'}) async {
      final finger = await tester.startGesture(tester.getTopLeft(find.text(text)) + const Offset(40, 10));
      await finger.moveBy(const Offset(0, 20));
      await finger.moveBy(const Offset(0, 2));
      await tester.pump();
      return finger;
    }

    testWidgets('goes down and up with the finger and comes back after a short drag', (tester) async {
      await open(tester);
      await tester.rest();
      final rest = tester.top('Sheet');
      final finger = await grab(tester);
      await finger.moveBy(const Offset(0, 100));
      await tester.pump();
      final low = tester.top('Sheet');
      expect(low, greaterThan(rest));
      await finger.moveBy(const Offset(0, -40));
      await tester.pump();
      expect(tester.top('Sheet'), inExclusiveRange(rest, low));
      await finger.up();
      await tester.rest();
      expect((tester.top('Sheet'), tester.hasRunningAnimations), (rest, false));
    });

    testWidgets('is caught by a finger while it still opens', (tester) async {
      await open(tester);
      await tester.play(140);
      final finger = await grab(tester);
      final held = tester.top('Sheet');
      await tester.play(200);
      expect(tester.top('Sheet'), held);
      await finger.up();
      await tester.rest();
      expect(tester.top('Sheet'), lessThan(held));
    });

    testWidgets('closes on a short fling, and comes back when it is thrown up from low', (tester) async {
      await open(tester);
      await tester.rest();
      final rest = tester.top('Sheet');
      final finger = await grab(tester);
      await finger.moveBy(const Offset(0, 340));
      for (var i = 1; i <= 5; i++) {
        await finger.moveBy(const Offset(0, -12), timeStamp: Duration(milliseconds: 10 * i));
      }
      await finger.up(timeStamp: const Duration(milliseconds: 50));
      await tester.rest();
      expect(tester.top('Sheet'), rest);

      await tester.fling(find.text('Sheet'), const Offset(0, 60), 1500);
      await tester.rest();
      expect(find.text('Sheet'), findsNothing);
      expect(await answer, isNull);
    });

    testWidgets('closes when it is dragged past the half, tapped beside or gone back from', (tester) async {
      for (final close in <Future<void> Function()>[
        () async {
          final finger = await grab(tester);
          await finger.moveBy(const Offset(0, 260));
          await finger.up();
        },
        () => tester.tapAt(const Offset(200, 200)),
        tester.binding.handlePopRoute,
      ]) {
        await open(tester);
        await tester.rest();
        await close();
        await tester.rest();
        expect(find.text('Sheet'), findsNothing);
        expect(await answer, isNull);
      }
    });

    testWidgets('returns what was chosen, also without animations', (tester) async {
      for (final stillMotion in [false, true]) {
        await open(tester, stillMotion: stillMotion);
        await (stillMotion ? tester.play(160) : tester.rest());
        expect((tester.seen(find.text('Sheet')), tester.hasRunningAnimations), (1, false));
        await tester.tap(find.text('Sheet'));
        await tester.rest();
        expect(find.text('Sheet'), findsNothing);
        expect(await answer, 'Yes');
      }
    });

    testWidgets('scrolls its list first and moves only when the list is at its top', (tester) async {
      await open(
        tester,
        child: ListView(children: [for (var i = 0; i < 60; i++) SizedBox(height: 50, child: Text('Row $i'))]),
      );
      await tester.rest();
      final rest = tester.getTopLeft(find.byType(ListView)).dy;
      await tester.drag(find.byType(ListView), const Offset(0, -200));
      await tester.pump();
      expect(tester.getTopLeft(find.byType(ListView)).dy, rest);

      final finger = await grab(tester, text: 'Row 6');
      await finger.moveBy(const Offset(0, 100));
      await tester.pump();
      expect(tester.getTopLeft(find.byType(ListView)).dy, rest);
      await finger.moveBy(const Offset(0, 200));
      await finger.moveBy(const Offset(0, 100));
      await tester.pump();
      expect(tester.getTopLeft(find.byType(ListView)).dy, greaterThan(rest + 99));
      await finger.up();
      await tester.rest();
      expect(tester.getTopLeft(find.byType(ListView)).dy, rest);
    });
  });

  group('a scan', () {
    const waiting = Rect.fromLTWH(20, 20, 300, 160);
    const number = Rect.fromLTWH(60, 90, 220, 40);
    Widget frame(Rect? found) => themed(
      Center(
        child: SizedBox(
          width: 340,
          height: 200,
          child: ScanFrame(frame: waiting, found: found),
        ),
      ),
    );

    Rect window(WidgetTester tester) =>
        (tester.drawn(ScanFrame).firstWhere((call) => call.memberName == #drawDRRect).positionalArguments[1] as RRect)
            .outerRect;
    bool sweeps(WidgetTester tester) => tester.drawn(ScanFrame).any((call) => call.memberName == #drawRRect);

    testWidgets('snaps onto the number with one light touch and stops looking', (tester) async {
      usePhone(tester);
      final touches = tester.touches();
      await tester.pumpWidget(frame(null));
      await tester.play(200);
      expect((window(tester), sweeps(tester), tester.hasRunningAnimations), (waiting, true, true));

      await tester.pumpWidget(frame(number));
      expect((window(tester), sweeps(tester)), (waiting, false));
      await tester.play(60);
      final moved = window(tester);
      expect(moved.left, inExclusiveRange(waiting.left, number.left));
      await tester.pumpWidget(frame(number.translate(4, 0)));
      expect(window(tester), moved);
      await tester.rest();
      expect((window(tester), tester.hasRunningAnimations), (number.translate(4, 0), false));
      expect(touches, ['HapticFeedbackType.lightImpact']);
    });

    testWidgets('that loses the number in the middle goes back from where the frame is', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(frame(null));
      await tester.pumpWidget(frame(number));
      await tester.play(60);
      final before = window(tester);
      await tester.pumpWidget(frame(null));
      expect((window(tester), sweeps(tester)), (before, true));
      await tester.rest();
      expect(window(tester), waiting);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('lets the digits land from left to right, and tells the whole number at once', (tester) async {
      usePhone(tester);
      Widget boxes(String imei) => themed(ImeiBoxes(imei, lands: true));
      double shown(int index) => tester
          .widgetList<Opacity>(find.descendant(of: find.byType(ImeiBoxes), matching: find.byType(Opacity)))
          .elementAt(index)
          .opacity;
      await tester.pumpWidget(boxes('353012345678901'));
      expect(find.semantics.byLabel('IMEI 3 5 3 0 1 2 3 4 5 6 7 8 9 0 1'), findsOneWidget);
      await tester.play(200);
      expect(shown(0), greaterThan(shown(3)));
      expect(shown(3), greaterThan(shown(6)));
      expect(shown(14), 0);
      await tester.play(520);
      expect([for (var i = 0; i < 15; i++) shown(i)], everyElement(1));

      await tester.pumpWidget(boxes('353012345678901'));
      expect(shown(14), 1);
      await tester.pumpWidget(boxes('490154203237518'));
      expect(shown(14), 0);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('without animations every part shows its end at once', (tester) async {
    usePhone(tester, stillMotion: true);
    late double pill;
    Widget page({required bool after}) => themed(
      SingleChildScrollView(
        child: Column(
          children: [
            SizedBox(
              height: 20,
              child: PageSwap(child: Text(after ? 'New page' : 'Old page', key: ValueKey(after))),
            ),
            RiseIn(play: after, child: const Text('Risen')),
            SizedBox(
              child: after ? const NewRow(isNew: true, child: SizedBox(height: 60, child: Text('New row'))) : null,
            ),
            Opening(child: after ? const SizedBox(height: 40, child: Text('Message')) : null),
            RollingText(after ? r'$9.80' : r'$3.10', style: AppType.balance),
            SpringBetween(
              target: after ? 1 : 0,
              builder: (context, value) {
                pill = value;
                return const SizedBox();
              },
            ),
            Shake(signal: after, child: const Text('Field')),
            Swing(signal: after, child: const Text('Bell')),
            const Breathing(label: 'Loading orders', child: RowBones(count: 1)),
            SizedBox(
              width: 300,
              height: 100,
              child: ScanFrame(
                frame: const Rect.fromLTWH(0, 0, 300, 100),
                found: after ? const Rect.fromLTWH(50, 50, 200, 30) : null,
              ),
            ),
            SizedBox(child: after ? const ImeiBoxes('353012345678901', lands: true) : null),
          ],
        ),
      ),
    );
    await tester.pumpWidget(page(after: false));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(page(after: true));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.text('Old page'), findsNothing);
    for (final text in ['New page', 'Risen', 'New row', 'Message', r'$9.80']) {
      expect(tester.seen(find.text(text)), 1, reason: text);
    }
    expect(tester.seen(find.text('3').first), 1);
    expect(tester.getSize(find.byType(NewRow)).height, 60);
    expect(tester.getSize(find.byType(Opening)).height, 40);
    expect(pill, 1);
  });
}
