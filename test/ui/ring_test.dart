import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/launch/launch_mark.dart';
import 'package:imei_hub/app/ui/launch/launch_page.dart';
import 'package:imei_hub/app/ui/launch/mark_shapes.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/orbit_shape.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/orbit/pay_handover.dart';
import 'package:material_ui/material_ui.dart';

import 'support/pump.dart';

void main() {
  test('each half of the band stays on its side of the picture, however far the ring is turned', () {
    final shape = OrbitShape.box(200);
    // At -35 the band starts exactly where the sides change; the turns beside it leave a rest of almost nothing.
    for (final turn in [0.0, -35.0, -35.0000001, -34.9999999, -120.0, -360.0, 500.0]) {
      for (final travelled in [72.0, 265.0, 360.0]) {
        final value = OrbitValue(travelled, turn: turn);
        final paths = {for (final half in OrbitHalf.values) half: shape.band(value, half)};
        for (var along = 0.5; along < travelled; along++) {
          final side = shape.halfAt(along, turn: turn);
          final change = shape.halfAt(along - 2, turn: turn) != shape.halfAt(along + 2, turn: turn);
          for (final MapEntry(key: half, value: path) in paths.entries) {
            // Where the sides change, the half behind reaches a little under the front one, so that no line shows between them.
            if (change && half == OrbitHalf.behind) continue;
            expect(path.contains(shape.at(along, turn: turn)), half == side, reason: '$half, $along of $value');
          }
        }
      }
    }
  });

  group('the ring of an order', () {
    testWidgets('moves on in 900 ms, fast at first, without building the picture again', (tester) async {
      var told = 0;
      var builds = 0;
      final picture = Builder(
        builder: (_) {
          builds++;
          return const SizedBox();
        },
      );
      await tester.pumpWidget(_order(OrbitStage.pending, picture: picture));
      expect(_onScreen(tester).travelled, 72);

      await tester.pumpWidget(_order(OrbitStage.paid, picture: picture, onOver: () => told++));
      expect(_onScreen(tester).travelled, 72);
      builds = 0;
      await tester.pump(const Duration(milliseconds: 450));
      expect(_onScreen(tester).travelled, greaterThan((72 + 151) / 2));
      await tester.pump(const Duration(milliseconds: 440));
      expect(_onScreen(tester).travelled, lessThan(151));
      await tester.pump(const Duration(milliseconds: 10));
      expect(_onScreen(tester).travelled, 151);
      await tester.pump(const Duration(seconds: 1));
      expect((builds, told), (0, 0));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('goes on from the angle on screen when a new stage comes in the middle of a move', (tester) async {
      await tester.pumpWidget(_order(OrbitStage.pending));
      await tester.pumpWidget(_order(OrbitStage.paid));
      await tester.pump(const Duration(milliseconds: 300));
      var before = _onScreen(tester).travelled;
      expect(before, allOf(greaterThan(72), lessThan(151)));

      await tester.pumpWidget(_order(OrbitStage.processing));
      expect(_onScreen(tester).travelled, before);
      for (var i = 0; i < 9; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(_onScreen(tester).travelled, greaterThan(before));
        before = _onScreen(tester).travelled;
      }
      expect(before, 265);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('closes for a completed order, then swells, checks and tells it once', (tester) async {
      final felt = _haptics(tester);
      var told = 0;
      Widget order(OrbitStage stage) => _order(stage, mark: true, onOver: () => told++);
      await tester.pumpWidget(order(OrbitStage.processing));
      expect(find.byType(AppIcon), findsNothing);

      double check() => tester.widget<AppIcon>(find.byType(AppIcon)).progress!.value;
      await tester.pumpWidget(order(OrbitStage.completed));
      await tester.pump(const Duration(milliseconds: 890));
      expect(_onScreen(tester).travelled, lessThan(360));
      expect((_onScreen(tester).light, check(), told, felt.length), (0, 0, 0, 0));

      final light = <double>[];
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        light.add(_onScreen(tester).light);
      }
      final brightest = light.indexOf(light.reduce(math.max));
      expect(light[brightest], greaterThan(0.9));
      expect(light.sublist(0, brightest), _sorted((a, b) => a.compareTo(b)));
      expect(light.sublist(brightest), _sorted((a, b) => b.compareTo(a)));
      expect(_onScreen(tester), const OrbitValue(360));
      expect(check(), 1);

      await tester.pumpWidget(order(OrbitStage.completed));
      await tester.pump(const Duration(seconds: 2));
      expect(told, 1);
      expect(felt, ['HapticFeedbackType.successNotification']);
      expect(tester.binding.hasScheduledFrame, isFalse, reason: 'nothing waits any more');
    });

    testWidgets('turns grey while it closes for a refused order, without light or haptic', (tester) async {
      final felt = _haptics(tester);
      var told = 0;
      await tester.pumpWidget(_order(OrbitStage.paid));
      await tester.pumpWidget(_order(OrbitStage.rejected, onOver: () => told++));
      await tester.pump(const Duration(milliseconds: 450));
      expect(_onScreen(tester).travelled, lessThan(360));
      expect(_onScreen(tester).spent, inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 450));
      expect(_onScreen(tester), const OrbitValue(360, spent: 1));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        expect(_onScreen(tester), const OrbitValue(360, spent: 1));
      }
      expect(told, 1);
      expect(felt, isEmpty);
    });

    testWidgets('draws a way that begins again from its start, and never runs backwards', (tester) async {
      for (final (from, to) in [
        (OrbitStage.processing, OrbitStage.pending),
        (OrbitStage.completed, OrbitStage.processing),
      ]) {
        await tester.pumpWidget(_order(from, key: ValueKey(from)));
        await tester.pumpWidget(_order(to, key: ValueKey(from)));
        var before = _onScreen(tester).travelled;
        expect(before, 0, reason: '$from to $to');
        for (var i = 0; i < 9; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          expect(_onScreen(tester).travelled, greaterThan(before), reason: '$from to $to');
          before = _onScreen(tester).travelled;
        }
        expect(before, to.travelled);
      }
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('shows the end at once when animations are turned off while it moves', (tester) async {
      final felt = _haptics(tester);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      // On its way, and already closed with its news on the way.
      for (final into in [300, 1000]) {
        tester.platformDispatcher.clearAllTestValues();
        felt.clear();
        var told = 0;
        Widget order(OrbitStage stage) => _order(stage, key: ValueKey(into), mark: true, onOver: () => told++);
        await tester.pumpWidget(order(OrbitStage.processing));
        await tester.pumpWidget(order(OrbitStage.completed));
        for (var i = 0; i < into; i += 100) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
          disableAnimations: true,
        );
        await tester.pump();
        expect(_onScreen(tester), const OrbitValue(360), reason: 'after $into ms');
        expect(tester.widget<AppIcon>(find.byType(AppIcon)).progress!.value, 1);
        await tester.pump(const Duration(seconds: 2));
        expect((told, felt.length), (1, 1), reason: 'after $into ms');
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
    });

    testWidgets('tells only the last news when the order changes while the ring closes', (tester) async {
      final felt = _haptics(tester);
      final told = <OrbitStage>[];
      Widget order(OrbitStage stage) => _order(stage, onOver: () => told.add(stage));
      await tester.pumpWidget(order(OrbitStage.processing));
      await tester.pumpWidget(order(OrbitStage.completed));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpWidget(order(OrbitStage.rejected));
      await tester.pump(const Duration(milliseconds: 700));
      expect(told, isEmpty);
      await tester.pumpAndSettle();
      expect(told, [OrbitStage.rejected]);
      expect(_onScreen(tester).spent, 1);
      expect(felt, isEmpty);
    });

    testWidgets('is simply there and tells no news when the order was over before', (tester) async {
      final felt = _haptics(tester);
      var told = 0;
      await tester.pumpWidget(_order(OrbitStage.rejected, mark: true, onOver: () => told++));
      expect(_onScreen(tester), const OrbitValue(360, spent: 1));
      expect(tester.widget<AppIcon>(find.byType(AppIcon)).progress!.value, 1);
      await tester.pumpWidget(_order(OrbitStage.completed, key: const ValueKey('other'), onOver: () => told++));
      expect(_onScreen(tester), const OrbitValue(360));
      await tester.pump(const Duration(seconds: 2));
      expect((told, felt.length), (0, 0));
    });

    testWidgets('shows neither band nor ball until it may play, then goes to the stage of that moment', (tester) async {
      await tester.pumpWidget(_order(OrbitStage.pending, from: 0, play: false));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(_order(OrbitStage.paid, from: 0, play: false));
      await tester.pump(const Duration(seconds: 1));
      expect(_onScreen(tester), OrbitValue.empty);
      expect(_circles(tester, Orbit), isEmpty);

      await tester.pumpWidget(_order(OrbitStage.paid, from: 0));
      expect(_onScreen(tester).travelled, 0);
      expect(_circles(tester, Orbit), isNotEmpty);
      await tester.pump(const Duration(milliseconds: 900));
      expect(_onScreen(tester).travelled, 151);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('shows every stage at once without animations, and still tells that the order is over', (tester) async {
      usePhone(tester, stillMotion: true);
      var told = 0;
      Widget order(OrbitStage stage, {bool play = true}) =>
          _order(stage, from: 0, play: play, mark: true, onOver: () => told++);
      await tester.pumpWidget(order(OrbitStage.paid, play: false));
      expect(_onScreen(tester), OrbitValue.empty);
      await tester.pumpWidget(order(OrbitStage.paid));
      expect(_onScreen(tester), const OrbitValue(151));
      await tester.pump();
      expect(told, 0);
      expect(tester.binding.hasScheduledFrame, isFalse, reason: 'the light around the ball does not breathe');

      await tester.pumpWidget(order(OrbitStage.completed));
      expect(_onScreen(tester), const OrbitValue(360));
      expect(tester.widget<AppIcon>(find.byType(AppIcon)).progress!.value, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(told, 1);

      await tester.pumpWidget(order(OrbitStage.rejected));
      expect(_onScreen(tester), const OrbitValue(360, spent: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(told, 2);
    });

    testWidgets('tells nothing when it leaves the screen in the middle of a move', (tester) async {
      final felt = _haptics(tester);
      var told = 0;
      await tester.pumpWidget(_order(OrbitStage.completed, from: 265, onOver: () => told++));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
      expect((told, felt.length), (0, 0));
    });

    testWidgets('lets a tap through to the picture', (tester) async {
      var taps = 0;
      final picture = GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++);
      await tester.pumpWidget(_order(OrbitStage.processing, picture: picture));
      await tester.tap(find.byWidget(picture));
      expect(taps, 1);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('the small ring', () {
    testWidgets('goes around evenly, also where a round ends', (tester) async {
      await tester.pumpWidget(themed(const Center(child: OrbitSpinner())));
      for (var i = 0; i < 40; i++) {
        final before = _onScreen(tester);
        await tester.pump(const Duration(milliseconds: 100));
        final now = _onScreen(tester);
        expect((before.turn - now.turn) % 360, moreOrLessEquals(360 / 14));
        expect(now.travelled, before.travelled);
      }
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('stands still without animations', (tester) async {
      usePhone(tester, stillMotion: true);
      await tester.pumpWidget(themed(const Center(child: OrbitSpinner())));
      await tester.pump();
      expect(_onScreen(tester).travelled, OrbitSpinner.tail);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('the Pay button', () {
    testWidgets('becomes the start of the ring, without a gap and never twice on screen', (tester) async {
      usePhone(tester);
      List<String> seen() => [
        if (_buttonIsThere(tester)) 'button',
        if (_shape(tester) != null) 'shape',
        if (_ringIsThere(tester)) 'ring',
      ];
      final from = await _pay(tester);
      expect(seen(), ['button']);
      await tester.pump();
      expect(_shape(tester)!.outerRect, from);

      late RRect last;
      for (var shape = _shape(tester); shape != null; shape = _shape(tester)) {
        expect(seen(), ['shape']);
        last = shape;
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(seen(), ['ring']);
      expect(_onScreen(tester).travelled, 0);

      final ring = tester.getRect(find.byType(OrderOrbit));
      final start = OrbitShape.box(ring.width);
      expect((last.center - ring.topLeft - start.at(0)).distance, lessThan(1));
      expect(last.width, moreOrLessEquals(2 * start.ballRadius(0), epsilon: 0.1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('is not needed: after a payment in the browser the ring starts at once', (tester) async {
      await tester.pumpWidget(themed(const _Placed(null)));
      expect(_shape(tester), isNull);
      expect(_onScreen(tester).travelled, 0);
      await tester.pump(const Duration(milliseconds: 900));
      expect(_onScreen(tester).travelled, 151);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('does not fly without animations: the ring shows the stage at once', (tester) async {
      usePhone(tester, stillMotion: true);
      await _pay(tester);
      await tester.pump();
      expect(_shape(tester), isNull);
      expect(_onScreen(tester), const OrbitValue(151));
    });

    testWidgets('may still be on its way when the order page is left', (tester) async {
      await _pay(tester);
      await tester.pump(const Duration(milliseconds: 200));
      expect(_shape(tester), isNotNull);
      expect(_strength(tester), 1);
      Navigator.pop(tester.element(find.byType(_Placed)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      // It fades with the page, because the button is back.
      expect(_buttonIsThere(tester), isTrue);
      expect(_strength(tester), lessThan(0.9));
      await tester.pumpAndSettle();
      expect(find.byType(_Placed), findsNothing);
    });
  });

  group('the launch', () {
    double way(WidgetTester tester) => tester.widget<LaunchMark>(find.byType(LaunchMark)).way.value;

    test('starts with the picture that Android has shown, at the same size and place', () {
      final splash = File('android/app/src/main/res/drawable/launch_mark.xml').readAsStringSync();
      final shapes = [for (final match in RegExp('pathData="([^"]*)"').allMatches(splash)) match[1]];
      expect(shapes.take(shapes.length - 1), [...MarkShapes.letters, ...MarkShapes.ring]);

      double number(String name) => double.parse(RegExp('android:$name="([0-9.]+)').firstMatch(splash)![1]!);
      final scale = number('scaleX');
      final middle = MarkShapes.box.center * scale + Offset(number('translateX'), number('translateY'));
      expect(MarkShapes.box.width * scale, moreOrLessEquals(LaunchMark.width, epsilon: 0.1));
      expect(middle.dx, moreOrLessEquals(number('width') / 2, epsilon: 0.1));
      expect(middle.dy, moreOrLessEquals(number('height') / 2, epsilon: 0.1));
    });

    testWidgets('lets the ball leave from its place and come back to it without a jump', (tester) async {
      final way = ValueNotifier<double>(0);
      addTearDown(way.dispose);
      await tester.pumpWidget(themed(Center(child: LaunchMark(way: way))));
      final (still, _) = _circles(tester, LaunchMark).single;
      for (final at in [0.001, 0.999, 1.0]) {
        way.value = at;
        final (ball, _) = _circles(tester, LaunchMark).single;
        expect((ball - still).distance, lessThan(4), reason: 'at $at');
      }
    });

    testWidgets('draws the ring once, says so once and keeps the ball going while the session is read', (tester) async {
      final semantics = tester.ensureSemantics();
      var drawn = 0;
      await tester.pumpWidget(themed(LaunchPage(onDrawn: () => drawn++)));
      expect(find.bySemanticsLabel('IMEI-HUB'), findsOneWidget);
      expect(way(tester), 0);
      await tester.pump();
      expect(way(tester), 0);

      await tester.pump(const Duration(milliseconds: 890));
      expect(way(tester), allOf(greaterThan(0.9), lessThan(1)));
      expect(drawn, 0);
      await tester.pump(const Duration(milliseconds: 20));
      expect(drawn, 1);

      await tester.pump(const Duration(milliseconds: 700));
      expect(way(tester), allOf(greaterThan(0), lessThan(1)));
      await tester.pump(const Duration(seconds: 5));
      expect(drawn, 1);
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });

    testWidgets('is over after one still picture without animations', (tester) async {
      usePhone(tester, stillMotion: true);
      var drawn = 0;
      await tester.pumpWidget(themed(LaunchPage(onDrawn: () => drawn++)));
      expect(drawn, 1);
      await tester.pump(const Duration(seconds: 2));
      expect((drawn, way(tester)), (1, 0));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('says nothing when it is taken away before the ring is drawn', (tester) async {
      var drawn = 0;
      await tester.pumpWidget(themed(LaunchPage(onDrawn: () => drawn++)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
      expect(drawn, 0);
    });
  });
}

Widget _order(
  OrbitStage stage, {
  Key? key,
  double? from,
  bool play = true,
  bool mark = false,
  VoidCallback? onOver,
  Widget picture = const SizedBox(),
}) => themed(
  Center(
    child: OrderOrbit(
      key: key,
      size: 214,
      stage: stage,
      from: from,
      play: play,
      mark: mark,
      onOver: onOver,
      child: picture,
    ),
  ),
);

OrbitValue _onScreen(WidgetTester tester) => tester.widget<Orbit>(find.byType(Orbit)).value.value;

Matcher _sorted(Comparator<double> order) =>
    predicate<List<double>>((values) => listEquals(values, [...values]..sort(order)), 'in one direction');

/// What the phone is asked to let the hand feel.
List<Object?> _haptics(WidgetTester tester) {
  final felt = <Object?>[];
  final messenger = tester.binding.defaultBinaryMessenger
    ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
      return null;
    });
  addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return felt;
}

/// The arguments of every call of [method] that the painters inside [part] make now.
Iterable<List<Object?>> _painted(WidgetTester tester, Type part, Symbol method) {
  final canvas = TestRecordingCanvas();
  final inside = find.descendant(of: find.byType(part), matching: find.byType(CustomPaint));
  for (final paint in tester.widgetList<CustomPaint>(inside)) {
    paint.painter?.paint(canvas, paint.size);
  }
  return [
    for (final call in canvas.invocations)
      if (call.invocation.memberName == method) call.invocation.positionalArguments,
  ];
}

List<(Offset, double)> _circles(WidgetTester tester, Type part) => [
  for (final circle in _painted(tester, part, #drawCircle)) (circle[0]! as Offset, circle[1]! as double),
];

/// The Pay button on its way to the ring.
RRect? _shape(WidgetTester tester) => _painted(tester, PayHandover, #drawRRect).firstOrNull?.first as RRect?;

bool _buttonIsThere(WidgetTester tester) {
  final source = find.byType(HandoverSource, skipOffstage: false);
  return tester
      .widget<Visibility>(find.descendant(of: source, matching: find.byType(Visibility, skipOffstage: false)))
      .visible;
}

bool _ringIsThere(WidgetTester tester) => find.byType(Orbit).evaluate().isNotEmpty && _onScreen(tester).travelled >= 0;

/// Opens the order page from a page with a Pay button, and gives the place of the button.
Future<Rect> _pay(WidgetTester tester) async {
  final button = GlobalKey<HandoverSourceState>();
  await tester.pumpWidget(
    themed(
      Align(
        alignment: Alignment.bottomCenter,
        child: HandoverSource(key: button, child: const SizedBox(width: 380, height: 56)),
      ),
    ),
  );
  final from = button.currentState!.leave()!;
  unawaited(Navigator.push(button.currentContext!, PayHandover.route<void>((_) => _Placed(from))));
  await tester.pump();
  return from;
}

double _strength(WidgetTester tester) =>
    tester.widget<Opacity>(find.descendant(of: find.byType(PayHandover), matching: find.byType(Opacity))).opacity;

class _Placed extends StatelessWidget {
  const _Placed(this.from);

  final Rect? from;

  @override
  Widget build(BuildContext context) => PayHandover(
    from: from,
    builder: (context, ringKey, {required landed}) => Align(
      alignment: const Alignment(0, -0.6),
      child: OrderOrbit(
        key: ringKey,
        size: 214,
        stage: OrbitStage.paid,
        from: 0,
        play: landed,
        child: const SizedBox(),
      ),
    ),
  );
}
