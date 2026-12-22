import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/rolling_text.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/orbit_shape.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:material_ui/material_ui.dart';

import 'support/pump.dart';

/// What goes wrong only at the edges: the largest text, no animations, a finger that turns round, a keyboard on its way.

const _frame = Duration(milliseconds: 16);

extension on WidgetTester {
  Future<void> pass(int milliseconds) async {
    for (var past = 0; past < milliseconds; past += _frame.inMilliseconds) {
      await pump(_frame);
    }
  }

  void keyboard(double height) => view.viewInsets = FakeViewPadding(bottom: height);
}

Widget _list({int count = 40}) => ListView(
  padding: EdgeInsets.zero,
  children: [for (var i = 0; i < count; i++) SizedBox(height: 50, child: Text('row $i'))],
);

void main() {
  setUpAll(loadAppFont);

  group('a sheet', () {
    Future<void> open(WidgetTester tester, Widget content) async {
      await tester.pumpWidget(themed(const SizedBox.expand()));
      unawaited(showSheet<void>(tester.element(find.byType(SizedBox).first), builder: (_) => content));
      await tester.pass(700);
    }

    testWidgets('is as high as its content without animations, and closes by a tap beside it', (tester) async {
      usePhone(tester, stillMotion: true);
      await open(tester, const SheetMessage(title: 'Sign out?', actions: [SizedBox(height: 50)]));
      final height = designPhone.height - tester.getTopLeft(find.text('Sign out?')).dy;
      expect(height, lessThan(220));
      await tester.tapAt(const Offset(200, 200));
      await tester.pass(300);
      expect(find.text('Sign out?'), findsNothing);
    });

    testWidgets('goes up with a finger that turns round on its list, and settles when the list flies on', (
      tester,
    ) async {
      usePhone(tester);
      await open(tester, _list());
      final rest = tester.getTopLeft(find.text('row 0')).dy;
      final finger = await tester.startGesture(tester.getCenter(find.text('row 3')));
      await finger.moveBy(const Offset(0, kTouchSlop + 1));
      for (var i = 0; i < 20; i++) {
        await finger.moveBy(const Offset(0, 10));
        await tester.pump(_frame);
      }
      final low = tester.getTopLeft(find.text('row 0')).dy;
      expect(low, closeTo(rest + 200, 25));

      await finger.moveBy(const Offset(0, -10));
      await tester.pump(_frame);
      expect(tester.getTopLeft(find.text('row 0')).dy, closeTo(low - 10, 0.01));
      for (var i = 0; i < 6; i++) {
        await finger.moveBy(const Offset(0, -10), timeStamp: _frame * i);
        await tester.pump(_frame);
      }
      await finger.up(timeStamp: _frame * 6);
      await tester.pass(900);
      expect(tester.getTopLeft(find.byType(ListView)).dy, closeTo(rest, 0.5));
    });

    testWidgets('stays open when it is touched while it comes', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(themed(const SizedBox.expand()));
      final page = tester.element(find.byType(SizedBox).first);
      unawaited(
        showSheet<void>(
          page,
          builder: (_) => const SheetMessage(title: 'Sign out?', actions: [SizedBox(height: 300)]),
        ),
      );
      await tester.pass(80);
      await tester.tapAt(Offset(200, designPhone.height - 4));
      await tester.pass(700);
      expect(find.text('Sign out?'), findsOneWidget);
    });
  });

  group('pull to refresh', () {
    Offset ball(WidgetTester tester) {
      final value = tester.widget<Orbit>(find.byType(Orbit)).value.value;
      return const OrbitShape(centre: Offset(20, 20), radius: 18).at(value.travelled, turn: value.turn);
    }

    testWidgets('never lets the ball jump, from the finger to the end', (tester) async {
      usePhone(tester);
      final answer = Completer<void>();
      await tester.pumpWidget(themed(PullToRefresh(onRefresh: () => answer.future, child: _list())));
      final finger = await tester.startGesture(const Offset(200, 200));
      for (var i = 0; i < 22; i++) {
        await finger.moveBy(const Offset(0, 10));
        await tester.pump(_frame);
      }
      var before = ball(tester);
      var widest = 0.0;
      Future<void> watch(int milliseconds) async {
        for (var past = 0; past < milliseconds; past += _frame.inMilliseconds) {
          await tester.pump(_frame);
          final now = ball(tester);
          widest = widest < (now - before).distance ? (now - before).distance : widest;
          before = now;
        }
      }

      await finger.up();
      await watch(900);
      answer.complete();
      await watch(40);
      expect(widest, lessThan(6));
      await tester.pass(1500);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('keeps the rows under a finger that turns round', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(themed(PullToRefresh(onRefresh: () async {}, child: _list())));
      final finger = await tester.startGesture(const Offset(200, 200));
      await finger.moveBy(const Offset(0, kTouchSlop + 1));
      await finger.moveBy(const Offset(0, 100));
      await tester.pump();
      double place() => tester.getTopLeft(find.text('row 2')).dy;
      final pulled = place();
      expect(pulled, closeTo(100 + (100 + kTouchSlop + 1) / 2, 1));
      await finger.moveBy(const Offset(0, -100 - kTouchSlop - 1));
      await tester.pump();
      expect(place(), closeTo(100, 0.01));
      await finger.moveBy(const Offset(0, -30));
      await tester.pump();
      expect(place(), closeTo(70, 0.01));
      await finger.up();
      await tester.pass(600);
    });
  });

  group('the keyboard', () {
    testWidgets('never lets the main button sink on its way up', (tester) async {
      usePhone(tester);
      tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 48);
      await tester.pumpWidget(
        themed(
          const AppPage(
            bottom: BottomBar(child: SizedBox(height: 50, child: Text('Save'))),
            child: SizedBox(),
          ),
        ),
      );
      double place() => tester.getTopLeft(find.text('Save')).dy;
      var before = place();
      for (final height in [2.0, 20.0, 44.0, 60.0, 300.0]) {
        tester.keyboard(height);
        await tester.pump();
        expect(place(), lessThanOrEqualTo(before));
        before = place();
      }
      expect(before, lessThan(designPhone.height - 350));
    });

    testWidgets('and the lower bar are counted once', (tester) async {
      usePhone(tester);
      late MediaQueryData inside;
      await tester.pumpWidget(
        themed(
          AppPage(
            bar: const TopBar('Security'),
            bottom: const BottomBar(child: SizedBox(height: 50)),
            child: Builder(
              builder: (context) {
                inside = MediaQuery.of(context);
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      expect(inside.padding, EdgeInsets.zero);
      tester.keyboard(300);
      await tester.pump();
      expect(inside.viewInsets, EdgeInsets.zero);
    });
  });

  testWidgets('a page that comes back after a refresh fades in again', (tester) async {
    usePhone(tester);
    Widget list(int count) => themed(
      Arrivals(
        count: count,
        child: Column(
          children: [for (var i = 0; i < count; i++) Arrival(index: i, child: Text('row $i'))],
        ),
      ),
    );
    double seen(String text) => tester
        .widget<FadeTransition>(find.ancestor(of: find.text(text), matching: find.byType(FadeTransition)).first)
        .opacity
        .value;
    await tester.pumpWidget(list(3));
    await tester.pass(600);
    await tester.pumpWidget(list(6));
    await tester.pass(600);
    await tester.pumpWidget(list(3));
    await tester.pass(600);
    await tester.pumpWidget(list(6));
    expect(seen('row 4'), 0);
    await tester.pass(600);
    expect(seen('row 4'), 1);
  });

  testWidgets('a loop goes on when it comes into sight without a scroll', (tester) async {
    usePhone(tester);
    Widget page({required double above}) => themed(
      SingleChildScrollView(
        child: Column(
          children: [
            SizedBox(height: above),
            const OrbitSpinner(size: 40),
            const SizedBox(height: 3000),
          ],
        ),
      ),
    );
    await tester.pumpWidget(page(above: 1500));
    await tester.pass(50);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(page(above: 20));
    await tester.pass(50);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a loop in a row that scrolls sideways rests when the row is out of sight', (tester) async {
    usePhone(tester);
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(
      themed(
        ListView(
          controller: page,
          children: [
            SizedBox(
              height: 60,
              child: ListView(scrollDirection: Axis.horizontal, children: const [OrbitSpinner(size: 40)]),
            ),
            const SizedBox(height: 3000),
          ],
        ),
      ),
    );
    await tester.pass(50);
    expect(tester.hasRunningAnimations, isTrue);
    page.jumpTo(150);
    await tester.pass(50);
    expect(tester.hasRunningAnimations, isFalse);
    page.jumpTo(0);
    await tester.pass(50);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a second problem in the middle of a shake does not make the field jump', (tester) async {
    usePhone(tester);
    Widget field(int signal) => themed(
      Center(
        child: Shake(signal: signal, child: const Text('Password')),
      ),
    );
    double place() => tester.getTopLeft(find.text('Password')).dx;
    await tester.pumpWidget(field(0));
    await tester.pumpWidget(field(1));
    await tester.pump(const Duration(milliseconds: 50));
    final before = place();
    await tester.pumpWidget(field(2));
    expect(place(), before);
    await tester.pass(400);
  });

  testWidgets('a balance in the largest text stays whole on the smallest phone', (tester) async {
    usePhone(tester, size: smallPhone, text: 2);
    Widget balance(String text) => themed(
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36),
        child: RollingText(text, style: AppType.balance),
      ),
    );
    await tester.pumpWidget(balance(r'$103,193.85'));
    void fits() {
      final box = tester.getRect(find.byType(FittedBox));
      expect(box.width, lessThanOrEqualTo(smallPhone.width - 72));
      final text = tester.getRect(find.text(r'$103,193.85'));
      expect(text.left, greaterThanOrEqualTo(box.left));
      expect(text.right, lessThanOrEqualTo(box.right + 0.1));
    }

    fits();
    await tester.pumpWidget(balance(r'$93,193.85'));
    await tester.pumpWidget(balance(r'$103,193.85'));
    await tester.pump(Motion.roll ~/ 2);
    fits();
    await tester.pass(400);
  });

  testWidgets('the page on its way out does not become see-through when a third one comes', (tester) async {
    usePhone(tester);
    Widget page(int number) => themed(
      PageSwap(
        child: SizedBox.expand(key: ValueKey(number), child: Text('page $number')),
      ),
    );
    double seen(String text) => tester
        .widget<FadeTransition>(find.ancestor(of: find.text(text), matching: find.byType(FadeTransition)).first)
        .opacity
        .value;
    await tester.pumpWidget(page(1));
    await tester.pumpWidget(page(2));
    await tester.pass(150);
    await tester.pumpWidget(page(3));
    await tester.pass(60);
    expect(seen('page 1'), 1);
    await tester.pass(400);
    expect(find.text('page 1'), findsNothing);
  });

  testWidgets('what follows a picture comes after it has landed', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(themed(const SizedBox.expand()));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(navigator.push<void>(MaterialPageRoute(builder: (_) => const AfterFlight(child: Text('Price')))));
    double seen() => tester
        .widget<FadeTransition>(find.ancestor(of: find.text('Price'), matching: find.byType(FadeTransition)).first)
        .opacity
        .value;
    await tester.pump();
    await tester.pump(_frame);
    while (!ModalRoute.of(tester.element(find.text('Price')))!.animation!.isCompleted) {
      expect(seen(), 0);
      await tester.pump(_frame);
    }
    await tester.pass(400);
    expect(seen(), 1);
  });

  testWidgets('a field takes the focus also from its icon, and nothing under it moves', (tester) async {
    usePhone(tester);
    final text = TextEditingController();
    addTearDown(text.dispose);
    Widget field({String? error}) => themed(
      Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            AppField(controller: text, label: 'Password', note: 'At least 12 characters', error: error, secret: true),
            const Text('Below'),
          ],
        ),
      ),
    );
    await tester.pumpWidget(field());
    final below = tester.getTopLeft(find.text('Below'));
    await tester.tapAt(tester.getTopLeft(find.byType(TextField)) + const Offset(-8, 10));
    await tester.pass(200);
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
    expect(tester.getTopLeft(find.text('Below')), below);

    await tester.pumpWidget(field(error: 'Too short'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(_frame);
      expect(tester.getTopLeft(find.text('Below')).dy, below.dy);
    }
    expect(find.text('At least 12 characters'), findsNothing);
  });

  testWidgets('the links in the sentence of a checkbox stay reachable beside it', (tester) async {
    usePhone(tester);
    final link = TapGestureRecognizer()..onTap = () {};
    addTearDown(link.dispose);
    await tester.pumpWidget(
      themed(
        CheckRow(
          sentence: TextSpan(
            text: 'I have read the ',
            children: [TextSpan(text: 'terms', recognizer: link)],
          ),
          on: false,
          onChanged: (_) {},
          error: 'Please accept the terms first.',
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('I have read the terms')),
      isSemantics(hasCheckedState: true, isChecked: false, hasTapAction: true),
    );
    expect(find.semantics.byLabel('terms'), findsOne);
    expect(find.semantics.byLabel('Please accept the terms first.').evaluate().single, isSemantics(isLiveRegion: true));
  });

  testWidgets('a lost connection is told, and its button is apart', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(themed(OfflineBanner(note: 'Prices from 10:43', onRetry: () {}), stage: true));
    expect(
      find.semantics.byLabel('You are offline\nPrices from 10:43').evaluate().single,
      isSemantics(isLiveRegion: true, isButton: false),
    );
    expect(find.semantics.byLabel('Try again').evaluate().single, isSemantics(isButton: true, hasTapAction: true));
  });

  testWidgets('a notice that was swiped away does not take the next one with it', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(themed(const NoticeHost(child: SizedBox.expand())));
    final host = tester.state<NoticeHostState>(find.byType(NoticeHost))..done('Profile updated');
    await tester.pass(400);
    await tester.fling(find.text('Profile updated'), const Offset(0, 80), 1000);
    await tester.pass(60);
    host.problem('You are offline');
    await tester.pass(1000);
    expect(find.text('You are offline'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a field that cannot be used looks like it', (tester) async {
    usePhone(tester);
    final text = TextEditingController(text: 'name@example.com');
    addTearDown(text.dispose);
    Future<Color?> ink({required bool enabled}) async {
      await tester.pumpWidget(themed(AppField(controller: text, label: 'Email address', enabled: enabled)));
      return tester.widget<EditableText>(find.byType(EditableText)).style.color;
    }

    expect(await ink(enabled: true), AppColors.light.ink);
    expect(await ink(enabled: false), AppColors.light.disabledInk);
  });

  testWidgets('the navigation bar outside the app has the colour of the page', (tester) async {
    usePhone(tester);
    Future<Color?> bar() async {
      await tester.pumpWidget(themed(const AppPage(child: SizedBox())));
      await tester.pump();
      return tester
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find
                .descendant(of: find.byType(AppPage), matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>))
                .first,
          )
          .value
          .systemNavigationBarColor;
    }

    expect(await bar(), Colors.transparent);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    expect(await bar(), AppColors.light.page);
  });
}
