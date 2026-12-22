import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/core/antibot/turnstile_check.dart';
import 'package:material_ui/material_ui.dart';

import '../support/live.dart';
import '../support/pump.dart';
import 'helpers.dart';

/// Where the web view of the check would be.
final _box = find.byType(Placeholder);

void main() {
  setUpAll(loadAppFont);

  double heightOf(LiveScreen screen) => screen.tester.getSize(find.byType(SecurityCheckCard)).height;

  testScreen('gets a token under way when the page has arrived, and tells how it stands', (screen) async {
    final semantics = screen.tester.ensureSemantics();
    screen.security.state.value = TurnstileState.idle;
    await screen.show(partsPage(const [SecurityCheckCard()]));
    expect(screen.security.prepared, 1);
    expect(_box, findsOneWidget);
    expect(heightOf(screen), 56);
    expect(spoken(screen.tester), ['Security check, Running']);

    screen.security.state.value = TurnstileState.solving;
    await screen.tester.pump();
    expect(find.byType(OrbitSpinner), findsOneWidget, reason: 'it goes on without a jump');

    screen.security.state.value = TurnstileState.solved;
    await screen.tester.pump(const Duration(milliseconds: 50));
    expect(spoken(screen.tester), ['Security check, Passed'], reason: 'what leaves is no longer read');
    await screen.pass();
    expect(find.byType(OrbitSpinner), findsNothing);
    expect(heightOf(screen), 56);
    semantics.dispose();
  });

  testScreen('asks for another token when the one it had is too old', (screen) async {
    await screen.show(partsPage(const [SecurityCheckCard()]));
    expect(screen.security.prepared, 1);
    screen.security.state.value = TurnstileState.idle;
    expect(screen.security.prepared, 2);
  });

  testScreen('opens the box when it needs a tap, and closes it again', (screen) async {
    await screen.show(partsPage(const [SecurityCheckCard()]));
    bool takesTaps() => !screen.tester
        .widget<IgnorePointer>(find.ancestor(of: _box, matching: find.byType(IgnorePointer)).first)
        .ignoring;
    expect(takesTaps(), isFalse, reason: 'the row covers it');

    screen.security.state.value = TurnstileState.needsPerson;
    await screen.pass();
    expect(find.text('Tap the box to show that you are a person'), findsOneWidget);
    expect(heightOf(screen), greaterThan(56 + 65));
    expect(takesTaps(), isTrue);
    final (card, box) = (screen.tester.getRect(find.byType(SecurityCheckCard)), screen.tester.getRect(_box));
    expect(card.contains(box.topLeft) && card.contains(box.bottomRight), isTrue);
    expect(box.top, greaterThanOrEqualTo(card.top + 56));

    screen.security.state.value = TurnstileState.solved;
    await screen.pass();
    expect(heightOf(screen), 56);
    expect(takesTaps(), isFalse);
  });

  testScreen('keeps the width the box asks for on a narrow phone, and shows all of it', size: const Size(320, 640), (
    screen,
  ) async {
    await screen.show(partsPage(const [SecurityCheckCard()]));
    screen.security.state.value = TurnstileState.needsPerson;
    await screen.pass();
    expect(screen.tester.getSize(_box), const Size(300, 70));
    final (card, box) = (screen.tester.getRect(find.byType(SecurityCheckCard)), screen.tester.getRect(_box));
    expect((box.left, box.right), (card.left + 6, card.right - 6));
  });

  group('a box that needs a tap out of sight', () {
    Future<ScrollPosition> showForm(LiveScreen screen) async {
      final text = TextEditingController();
      addTearDown(text.dispose);
      await screen.show(
        partsPage([
          AppField(controller: text, label: 'Email'),
          const SizedBox(height: 1200),
          const SecurityCheckCard(),
          const SizedBox(height: 400),
        ]),
      );
      expect(screen.tester.getRect(find.byType(SecurityCheckCard)).top, greaterThan(designPhone.height));
      return screen.tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    }

    testScreen('comes into view', (screen) async {
      await showForm(screen);
      screen.security.state.value = TurnstileState.needsPerson;
      await screen.pass(1000);
      expect(screen.tester.getRect(find.byType(SecurityCheckCard)).bottom, lessThanOrEqualTo(designPhone.height));
    });

    testScreen('leaves somebody who types where they are', (screen) async {
      final position = await showForm(screen);
      await screen.tester.showKeyboard(find.byType(EditableText));
      screen.security.state.value = TurnstileState.needsPerson;
      await screen.pass(1000);
      expect(position.pixels, 0);
    });
  });

  testScreen('a check that failed is tried again by a tap', (screen) async {
    final semantics = screen.tester.ensureSemantics();
    screen.security.state.value = TurnstileState.failed;
    await screen.show(partsPage(const [SecurityCheckCard()]));
    final before = screen.security.prepared;
    expect(spoken(screen.tester), ['The security check failed', 'Try again']);
    await screen.tap(find.text('Try again'));
    expect(screen.security.prepared, before + 1);
    semantics.dispose();
  });

  testScreen('lets go of the web view for another page, and takes it back', (screen) async {
    MaterialPageRoute<void> page(String name) =>
        MaterialPageRoute(builder: (_) => partsPage([Text(name), const SecurityCheckCard()]));

    /// Android can show the web view in one place only, also while one page goes and another one comes.
    Future<void> change(void Function(NavigatorState navigator) go) async {
      go(screen.tester.state<NavigatorState>(find.byType(Navigator)));
      for (var past = 0; past < 1200; past += 16) {
        await screen.tester.pump(const Duration(milliseconds: 16));
        expect(
          find.byType(Placeholder, skipOffstage: false).evaluate().length,
          lessThanOrEqualTo(1),
          reason: 'after $past ms',
        );
      }
      expect(_box, findsOneWidget);
    }

    await screen.show(partsPage(const [Text('first'), SecurityCheckCard()]));
    await change((navigator) => navigator.push(page('second')).ignore());
    expect(find.text('second'), findsOneWidget);
    expect(screen.security.prepared, 2);

    // An old token is the business of the page on top.
    screen.security.state.value = TurnstileState.idle;
    expect(screen.security.prepared, 3);

    await change((navigator) => navigator.pushReplacement(page('third')).ignore());
    expect(find.text('third'), findsOneWidget);
    await change((navigator) => navigator.pop());
    expect(find.text('first'), findsOneWidget);
    expect(screen.security.prepared, 5);
  });

  testScreen('a page that is closed at once leaves nothing behind', (screen) async {
    await screen.show(const SizedBox());
    await screen.tester.pumpWidget(const SizedBox());
    await screen.show(partsPage(const [SecurityCheckCard()]));
    screen.security.state.value = TurnstileState.needsPerson;
    await screen.tester.pump(Motion.touch);
    await screen.tester.pumpWidget(const SizedBox());
    await screen.tester.pump(const Duration(seconds: 1));
    screen.security.state.value = TurnstileState.idle;
    expect(screen.security.prepared, 1);
  });

  for (final state in TurnstileState.values) {
    if (state == TurnstileState.solving) continue;
    screenPictures(
      'parts_security_${state.name}',
      prepare: (screen) async => screen.security.state.value = state,
      page: () => partsPage(const [SecurityCheckCard()]),
      height: 240,
    );
  }
}
