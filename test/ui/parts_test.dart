import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/person_fields.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/icons/svg_path.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/cards.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/imei_boxes.dart';
import 'package:imei_hub/app/ui/parts/keypad.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/pay_guard.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/steps.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/theme_choice.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:material_ui/material_ui.dart';

import 'support/pump.dart';

const _imei = '353012345678901';
const _otherImei = '490154203237518';
const _problem = 'Enter a valid email address.';

Widget _column(List<Widget> children, {Brightness brightness = Brightness.light}) => themed(
  SafeArea(child: Column(children: children)),
  brightness: brightness,
);

/// Lets [time] pass frame by frame, as on a phone.
Future<void> _run(WidgetTester tester, Duration time) async {
  const frame = Duration(milliseconds: 16);
  for (var past = Duration.zero; past <= time; past += frame) {
    await tester.pump(frame);
  }
}

String _words(SemanticsNode node) => node.getSemanticsData().label.replaceAll('\n', ', ');

/// What TalkBack reads, one entry for every stop.
List<String> _spoken(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal()) _words(node),
];

/// The stop where TalkBack reads [words], with its state and what a double tap does.
SemanticsFinder _stop(String words) => find.semantics.byPredicate(
  (node) => !node.isMergedIntoParent && _words(node) == words,
  describeMatch: (_) => 'stop "$words"',
);

/// The movement that [part] gives to what it holds.
Matrix4 _movement(WidgetTester tester, Type part) =>
    tester.widget<Transform>(find.descendant(of: find.byType(part), matching: find.byType(Transform)).first).transform;

/// Whether no word of [text] goes on in the next line.
bool _isWhole(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  return paragraph.getMinIntrinsicWidth(double.infinity) <= paragraph.size.width;
}

/// Opens a page with a [NoticeHost]; the state shows its notices.
Future<NoticeHostState> _noticeHost(WidgetTester tester) async {
  await tester.pumpWidget(themed(const NoticeHost(child: SizedBox.expand())));
  return tester.state(find.byType(NoticeHost));
}

void main() {
  setUpAll(loadAppFont);

  group('Buttons', () {
    var paid = 0;
    setUp(() => paid = 0);
    Widget pay({bool busy = false, Brightness brightness = Brightness.light}) =>
        _column([AppButton('Pay', busy: busy, onTap: () => paid++)], brightness: brightness);
    final button = find.byType(AppButton);

    testWidgets('a busy button takes no tap, keeps its size and asks to wait', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(pay());
      final size = tester.getSize(button);
      await tester.tap(button);
      expect(paid, 1);

      await tester.pumpWidget(pay(busy: true));
      await _run(tester, Motion.enter);
      expect(find.byType(OrbitSpinner), findsOneWidget);
      expect(tester.getSize(button), size);
      await tester.tap(button);
      expect(paid, 1);
      expect(_stop('Pay, in progress'), isSemantics(isButton: true, isEnabled: false, hasTapAction: false));

      await tester.pumpWidget(pay());
      await _run(tester, Motion.enter);
      expect(find.byType(OrbitSpinner), findsNothing);
      await tester.tap(button);
      expect(paid, 2);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a fast answer shows no ring', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(pay(busy: true));
      await tester.pump(Motion.touch - const Duration(milliseconds: 10));
      expect(find.byType(OrbitSpinner), findsNothing);
      await tester.pumpWidget(pay());
      await _run(tester, Motion.exit);
      expect(find.byType(OrbitSpinner), findsNothing);
    });

    testWidgets('a button that becomes busy under the finger does not stay pressed', (tester) async {
      usePhone(tester);
      double width() => tester.getRect(find.text('Pay')).width;
      await tester.pumpWidget(pay());
      final atRest = width();
      final finger = await tester.startGesture(tester.getCenter(button));
      await _run(tester, kPressTimeout + Motion.touch);
      expect(width(), closeTo(atRest * Motion.pressed, 0.01));

      await tester.pumpWidget(pay(busy: true));
      await finger.up();
      await _run(tester, const Duration(seconds: 1));
      expect(width(), closeTo(atRest, 0.01));
      expect(paid, 0);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a button has the height of its place, and an icon behind its text stands there', (tester) async {
      usePhone(tester);
      Future<double> height(Widget button) async {
        await tester.pumpWidget(_column([button]));
        return tester.getSize(find.byType(AppButton)).height;
      }

      expect(await height(const AppButton('Edit profile', small: true, onTap: null)), 48);
      expect(await height(const AppButton('Save', onTap: null)), 52);
      expect(await height(const AppButton(r'Pay $0.47', large: true, onTap: null)), 56);

      await height(const AppButton('Continue to payment', after: LucideIcons.arrowRight, onTap: null));
      final (text, icon) = (tester.getRect(find.byType(Text)), tester.getRect(find.byType(AppIcon)));
      expect(icon.left - text.right, 8);
      expect((text.left + icon.right) / 2, closeTo(designPhone.width / 2, 0.01));
    });

    testWidgets('a button without an action is announced as disabled', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_column(const [AppButton('Verify and sign in', onTap: null)]));
      expect(
        _stop('Verify and sign in'),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false, hasTapAction: false),
      );
    });

    testWidgets('a button has the colour of the theme in the middle of its fade', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(pay());
      await tester.pumpWidget(pay(brightness: Brightness.dark));
      await tester.pump(const Duration(milliseconds: 100));
      final ground = tester.widget<Container>(find.descendant(of: button, matching: find.byType(Container)));
      final colour = (ground.decoration! as BoxDecoration).color;
      expect(colour, tester.element(button).colors.primary);
      expect([AppColors.light.primary, AppColors.dark.primary], isNot(contains(colour)));
    });
  });

  group('A button that pays', () {
    var paid = 0;
    setUp(() => paid = 0);
    final button = find.byType(AppButton);
    Widget pay(String? amount) => Column(
      children: [
        PayGuard(
          amount: amount,
          onPay: () => paid++,
          builder: (pay) => AppButton('Pay ${amount ?? ''}', onTap: pay),
        ),
      ],
    );

    /// Opens a page over the one that is there.
    void push(WidgetTester tester, Widget page) => unawaited(
      tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => page)),
    );

    testWidgets('takes a tap only once it was seen, and looks the same until then', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(themed(pay(r'$5')));
      expect(_stop(r'Pay $5'), isSemantics(isButton: true, isEnabled: true, hasTapAction: true));
      Color? ground() =>
          (tester.widget<Container>(find.descendant(of: button, matching: find.byType(Container))).decoration!
                  as BoxDecoration)
              .color;
      final colour = ground();
      await tester.pump(PayGuard.quiet - const Duration(milliseconds: 1));
      tester.semantics.tap(_stop(r'Pay $5'));
      expect(paid, 0);
      // That tap was too early, so a second one in the same series is as well.
      await tester.pump(const Duration(milliseconds: 100));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(paid, 0);
      await tester.pump(PayGuard.quiet);
      expect(ground(), colour);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(paid, 1);
      await tester.tap(button);
      expect(paid, 2);
    });

    testWidgets('waits again for another amount, not for the same one', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(themed(pay(null)));
      await tester.pump(PayGuard.quiet);
      await tester.tap(button);
      expect(paid, 0);
      await tester.pumpWidget(themed(pay(r'$5')));
      await tester.pump(PayGuard.quiet);
      await tester.pumpWidget(themed(pay(r'$5')));
      await tester.tap(button);
      expect(paid, 1);
      await tester.pumpWidget(themed(pay(r'$6')));
      await tester.tap(button);
      expect(paid, 1);
      await tester.pump(PayGuard.quiet);
      await tester.tap(button);
      expect(paid, 2);
    });

    testWidgets('counts from the end of the way of its page, and again when a page over it closes', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(themed(const SizedBox()));
      push(tester, SafeArea(child: pay(r'$5')));
      await tester.pump();
      // The first frame of a page is out of sight.
      await tester.pump();
      final way = ModalRoute.of(tester.element(button))!.animation!;
      while (!way.isCompleted) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(PayGuard.quiet - const Duration(milliseconds: 20));
      await tester.tap(button);
      expect(paid, 0);
      await tester.pump(PayGuard.quiet);
      await tester.tap(button);
      expect(paid, 1);

      push(tester, const SizedBox());
      await tester.pumpAndSettle();
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(button, warnIfMissed: false);
      expect(paid, 1);
      await tester.pump(PayGuard.quiet);
      await tester.tap(button);
      expect(paid, 2);
    });
  });

  group('Fields', () {
    late TextEditingController text;
    setUp(() => text = TextEditingController());
    tearDown(() => text.dispose());

    Widget email({String? error, int attempt = 0}) =>
        _column([AppField(controller: text, label: 'Email address', error: error, attempt: attempt)]);

    /// How far the field goes from its place while a shake lasts.
    Future<double> widestMove(WidgetTester tester) async {
      var widest = 0.0;
      for (var past = Duration.zero; past < Motion.shake; past += const Duration(milliseconds: 10)) {
        await tester.pump(const Duration(milliseconds: 10));
        widest = math.max(widest, _movement(tester, Shake).getTranslation().x.abs());
      }
      return widest;
    }

    testWidgets('the name is read once, with the problem as long as there is one', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(email());
      expect(_spoken(tester), ['Email address']);

      await tester.pumpWidget(email(error: _problem));
      await _run(tester, Motion.change);
      expect(_spoken(tester), ['Email address, $_problem', _problem]);
      expect(_stop(_problem), isSemantics(isLiveRegion: true));

      await tester.pumpWidget(email());
      expect(
        tester.getSize(find.byType(AppField)).height,
        greaterThan(90),
        reason: 'the problem is still on its way out',
      );
      expect(_spoken(tester), ['Email address']);
    });

    testWidgets('what is wrong is read after its own box where two stand side by side', (tester) async {
      usePhone(tester);
      Widget box(String label, {String? error}) => Expanded(
        child: AppField(controller: text, label: label, error: error),
      );
      await tester.pumpWidget(
        _column([
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              box('First name', error: 'This field is required.'),
              box('Last name'),
            ],
          ),
        ]),
      );
      expect(_spoken(tester), ['First name, This field is required.', 'This field is required.', 'Last name']);
    });

    testWidgets('a wrong field shakes for every try, and not when it is only built again', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(email(error: _problem));
      expect(await widestMove(tester), 0, reason: 'it was wrong when the page opened');

      await tester.pumpWidget(email(error: _problem, attempt: 1));
      expect(await widestMove(tester), closeTo(Motion.shakeBy, 1));
      await tester.pumpWidget(email(error: _problem, attempt: 1));
      expect(await widestMove(tester), 0);
      await tester.pumpWidget(email(error: _problem, attempt: 2));
      expect(await widestMove(tester), closeTo(Motion.shakeBy, 1));

      await tester.pumpWidget(email(attempt: 3));
      expect(await widestMove(tester), 0, reason: 'nothing is wrong any more');
    });

    testWidgets('two fields that turn red at once are felt once', (tester) async {
      usePhone(tester);
      final felt = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
          return null;
        });
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      Future<void> show({String? error, int attempt = 0}) => tester.pumpWidget(
        _column([
          AppField(controller: text, label: 'Email address', error: error, attempt: attempt),
          AppField(controller: text, label: 'Password', error: error, attempt: attempt),
        ]),
        duration: const Duration(seconds: 1),
      );

      await show();
      await show(error: _problem);
      expect(felt, ['HapticFeedbackType.errorNotification']);
      await show(error: _problem, attempt: 1);
      expect(felt, hasLength(2));
      await show(attempt: 2);
      expect(felt, hasLength(2));
    });

    testWidgets('without animations the problem is there at once and nothing moves', (tester) async {
      usePhone(tester, stillMotion: true);
      await tester.pumpWidget(email());
      await tester.pumpWidget(email(error: _problem));
      final height = tester.getSize(find.byType(AppField)).height;
      expect(_spoken(tester), contains(_problem));
      expect(await widestMove(tester), 0);
      expect(tester.getSize(find.byType(AppField)).height, height);
    });

    testWidgets('the eye shows and hides the password, and the cursor stays', (tester) async {
      usePhone(tester);
      text.text = 'secret';
      await tester.pumpWidget(_column([AppField(controller: text, label: 'Password', secret: true)]));
      await tester.tap(find.byType(EditableText));
      await tester.pump();
      expect(_stop('Password'), isSemantics(isObscured: true, value: '••••••'));

      tester.semantics.tap(_stop('Show the password'));
      await tester.pump();
      expect(_stop('Password'), isSemantics(isObscured: false, isFocused: true, value: 'secret'));

      tester.semantics.tap(_stop('Hide the password'));
      await tester.pump();
      expect(_stop('Password'), isSemantics(isObscured: true, isFocused: true, value: '••••••'));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('one eye shows several passwords', (tester) async {
      usePhone(tester);
      text.text = 'secret';
      var shown = false;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _column([
            AppField(
              controller: text,
              label: 'New password',
              secret: true,
              shown: shown,
              end: SecretEye(shown: shown, several: true, onTap: () => setState(() => shown = !shown)),
            ),
            AppField(controller: text, label: 'Confirm new password', secret: true, shown: shown),
          ]),
        ),
      );
      expect(_spoken(tester), ['New password', 'Show the passwords', 'Confirm new password']);
      for (final box in ['New password', 'Confirm new password']) {
        expect(_stop(box), isSemantics(isObscured: true));
      }
      tester.semantics.tap(_stop('Show the passwords'));
      await tester.pump();
      for (final box in ['New password', 'Confirm new password']) {
        expect(_stop(box), isSemantics(isObscured: false, value: 'secret'));
      }
      expect(_stop('Hide the passwords'), findsOne);
    });

    testWidgets('"next" on the keyboard goes past the buttons of a box to the next box', (tester) async {
      usePhone(tester);
      const next = TextInputAction.next;
      final boxes = [for (var i = 0; i < 4; i++) FocusNode()];
      addTearDown(() {
        for (final box in boxes) {
          box.dispose();
        }
      });
      await tester.pumpWidget(
        ProviderScope(
          child: _column([
            AppField(controller: text, focus: boxes[0], label: 'Password', secret: true, action: next),
            PhoneField(value: '+962 7', focus: boxes[1], onChanged: (_) {}),
            AppField(
              controller: text,
              focus: boxes[2],
              label: 'Quantity',
              action: next,
              end: AppIconButton(LucideIcons.plus, label: 'One more', onTap: () {}),
            ),
            AppField(controller: text, focus: boxes[3], label: 'Email address'),
          ]),
        ),
      );
      await tester.showKeyboard(find.byType(EditableText).first);
      for (final box in boxes) {
        expect(box.hasFocus, isTrue);
        await tester.testTextInput.receiveAction(next);
        await tester.pump();
      }
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a box that may stay empty says so in a quieter ink', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        _column([
          AppField(controller: text, label: 'Company', optional: true, error: _problem),
          ChoiceField(label: 'Related order', optional: true, value: null, onTap: () {}),
          PhoneField(value: '', optional: true, onChanged: (_) {}),
        ]),
      );
      expect(_spoken(tester), [
        'Company (optional), $_problem',
        _problem,
        'Related order (optional), Choose',
        'Choose the calling code',
        'Phone number (optional), +962 7 9000 0000',
      ]);
      for (final label in ['Company (optional)', 'Related order (optional)', 'Phone number (optional)']) {
        final end = (tester.widget<Text>(find.text(label)).textSpan! as TextSpan).children!.single as TextSpan;
        expect(end.text, ' (optional)');
        expect(end.style!.color, AppColors.light.inkFaint);
      }
    });

    testWidgets('a field that cannot be used says so', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_column([AppField(controller: text, label: 'Email address', enabled: false)]));
      expect(_stop('Email address'), isSemantics(isTextField: true, hasEnabledState: true, isEnabled: false));
    });
  });

  group('Choices', () {
    const title = 'Hide my balance';
    final rows = <String, (Widget Function({required bool on, ValueChanged<bool>? onChanged}), Matcher Function(bool))>{
      'a switch': (
        ({required on, onChanged}) => SwitchRow(title: title, on: on, onChanged: onChanged),
        (on) => isSemantics(hasToggledState: true, isToggled: on),
      ),
      'a checkbox': (
        ({required on, onChanged}) => CheckRow(
          sentence: const TextSpan(text: title),
          on: on,
          onChanged: onChanged,
        ),
        (on) => isSemantics(hasCheckedState: true, isChecked: on, isInMutuallyExclusiveGroup: false),
      ),
      'a radio button': (
        ({required on, onChanged}) =>
            RadioRow(title: title, on: on, onTap: onChanged == null ? null : () => onChanged(true)),
        (on) => isSemantics(hasCheckedState: true, isChecked: on, isInMutuallyExclusiveGroup: true),
      ),
    };
    for (final MapEntry(key: name, value: (row, saysState)) in rows.entries) {
      testWidgets('$name says its state and reports the change', (tester) async {
        usePhone(tester);
        final changes = <bool>[];
        await tester.pumpWidget(_column([row(on: false, onChanged: changes.add)]));
        expect(_spoken(tester), [title]);
        expect(_stop(title), saysState(false));
        await tester.tap(find.text(title));
        tester.semantics.tap(_stop(title));
        expect(changes, [true, true]);

        await tester.pumpWidget(_column([row(on: true)]));
        expect(_stop(title), saysState(true));
        expect(_stop(title), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('a link in the sentence of a checkbox opens and does not tick it', (tester) async {
      usePhone(tester);
      final taps = <String>[];
      final link = TapGestureRecognizer()..onTap = () => taps.add('terms');
      addTearDown(link.dispose);
      final sentence = TextSpan(
        text: 'I have read the ',
        children: [TextSpan(text: 'terms', recognizer: link)],
      );
      await tester.pumpWidget(
        _column([CheckRow(sentence: sentence, on: false, onChanged: (on) => taps.add('ticked $on'))]),
      );
      await tester.tapOnText(find.textRange.ofSubstring('terms'));
      expect(taps, ['terms']);
      await tester.tapAt(tester.getTopLeft(find.text('terms')) + const Offset(-40, 10));
      expect(taps, ['terms', 'ticked true']);
    });

    testWidgets('a sentence with a link is read once, and a keyboard opens the link', (tester) async {
      usePhone(tester);
      final taps = <String>[];
      final link = TapGestureRecognizer()..onTap = () => taps.add('terms');
      addTearDown(link.dispose);
      final sentence = TextSpan(
        text: 'I have read the ',
        children: [
          TextSpan(text: 'terms', recognizer: link),
          const TextSpan(text: '.'),
        ],
      );
      await tester.pumpWidget(
        _column([CheckRow(sentence: sentence, on: false, onChanged: (on) => taps.add('ticked $on'))]),
      );
      expect(_spoken(tester), ['I have read the terms.', 'terms']);
      expect(_stop('terms'), isSemantics(isLink: true, hasTapAction: true));
      tester.semantics.tap(_stop('terms'));
      expect(taps, ['terms']);

      taps.clear();
      for (var stop = 0; stop < 2; stop++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      }
      expect(taps, ['ticked true', 'terms']);
    });

    for (final size in [1.0, 2.0]) {
      testWidgets('a link has the size of the words beside it, text $size', (tester) async {
        usePhone(tester, text: size);
        final link = TapGestureRecognizer()..onTap = () {};
        addTearDown(link.dispose);
        Widget page(TextSpan sentence) => _column([CheckRow(sentence: sentence, on: false, onChanged: (_) {})]);
        await tester.pumpWidget(page(const TextSpan(text: 'The terms')));
        final plain = tester.getSize(find.byType(CheckRow));
        final word = tester.getSize(find.text('The terms'));
        await tester.pumpWidget(
          page(
            TextSpan(
              text: 'The ',
              children: [TextSpan(text: 'terms', recognizer: link)],
            ),
          ),
        );
        expect(tester.getSize(find.byType(CheckRow)), plain);
        expect(tester.getRect(find.text('terms')).height, closeTo(word.height, 0.01));
      });
    }

    testWidgets('a choice that cannot be made keeps its note at full strength', (tester) async {
      usePhone(tester);
      const picture = AppIcon(LucideIcons.wallet);
      Widget row({VoidCallback? onTap}) =>
          _column([RadioRow(title: 'Store balance', note: 'Available', leading: picture, on: false, onTap: onTap)]);
      double strength(Finder part) => tester
          .widgetList<Opacity>(find.ancestor(of: part, matching: find.byType(Opacity)))
          .fold(1, (all, layer) => all * layer.opacity);
      List<double> strengths() => [
        for (final part in [find.byType(AppIcon), find.text('Store balance'), find.byType(RadioPicture)])
          strength(part),
      ];
      await tester.pumpWidget(row());
      expect(strengths(), [0.5, 0.5, 0.5]);
      expect(strength(find.text('Available')), 1);
      await tester.pumpWidget(row(onTap: () {}));
      expect(strengths(), [1, 1, 1]);
    });

    testWidgets('a checkbox that was left out turns red until it is ticked', (tester) async {
      usePhone(tester);
      Color outline() {
        final box = tester.widget<Container>(
          find.descendant(of: find.byType(CheckPicture), matching: find.byType(Container)),
        );
        return ((box.decoration! as BoxDecoration).border! as Border).top.color;
      }

      Color? ink() => tester.widget<Text>(find.text(title)).style!.color;
      Widget page({bool on = false, String? error}) => _column([
        CheckRow(
          sentence: const TextSpan(text: title),
          on: on,
          error: error,
          onChanged: (_) {},
        ),
      ]);
      final colors = AppColors.light;
      await tester.pumpWidget(page());
      expect((outline(), ink()), (colors.control, null));
      await tester.pumpWidget(page(error: 'Tick this box to continue.'));
      expect((outline(), ink()), (colors.danger, colors.danger));
      await tester.pumpWidget(page(on: true));
      await _run(tester, Motion.change);
      expect((outline(), ink()), (colors.primary, null));
    });

    testWidgets('the tick turns round where it is', (tester) async {
      usePhone(tester);
      double drawn() => tester.widget<AppIcon>(find.byType(AppIcon)).progress!.value;
      await tester.pumpWidget(_column(const [CheckPicture(on: false)]));
      await tester.pumpWidget(_column(const [CheckPicture(on: true)]));
      await _run(tester, Motion.tick ~/ 2);
      final half = drawn();
      expect(half, inExclusiveRange(0.2, 0.9));

      await tester.pumpWidget(_column(const [CheckPicture(on: false)]));
      expect(drawn(), half);
      await _run(tester, const Duration(milliseconds: 30));
      expect(drawn(), inExclusiveRange(0, half));
      await _run(tester, Motion.touch);
      expect(drawn(), 0);
    });

    testWidgets('without animations the tick is there at once', (tester) async {
      usePhone(tester, stillMotion: true);
      await tester.pumpWidget(_column(const [CheckPicture(on: false)]));
      await tester.pumpWidget(_column(const [CheckPicture(on: true)]));
      expect(tester.widget<AppIcon>(find.byType(AppIcon)).progress!.value, 1);
    });

    testWidgets('connected buttons say which one is chosen and report the other', (tester) async {
      usePhone(tester);
      final chosen = <String>[];
      await tester.pumpWidget(
        _column([
          ConnectedButtons(
            label: 'Notifications',
            choices: const [
              Choice('all', 'All'),
              Choice('unread', 'Unread', count: '99+'),
            ],
            value: 'all',
            onChanged: chosen.add,
          ),
        ]),
      );
      expect(_spoken(tester), ['Notifications', 'All', 'Unread, 99+']);
      expect(_stop('All'), isSemantics(isButton: true, isSelected: true));
      expect(_stop('Unread, 99+'), isSemantics(isButton: true, hasSelectedState: true, isSelected: false));
      await tester.tap(find.text('Unread'));
      expect(chosen, ['unread']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the pill turns round from where it is', (tester) async {
      usePhone(tester);
      Widget page(int value) => _column([
        ConnectedButtons(
          label: 'Invoices',
          choices: const [Choice(0, 'All'), Choice(1, 'Unpaid'), Choice(2, 'Paid')],
          value: value,
          onChanged: (_) {},
        ),
      ]);
      // A word has another colour while the pill lies under it, so the colours tell where the pill is.
      List<Color?> inks() => [
        for (final word in ['All', 'Unpaid', 'Paid']) tester.widget<Text>(find.text(word)).style!.color,
      ];
      final (chosen, other) = (AppColors.light.onSegmentChosen, AppColors.light.inkSoft);

      await tester.pumpWidget(page(0));
      expect(inks(), [chosen, other, other]);
      await tester.pumpWidget(page(2));
      await _run(tester, const Duration(milliseconds: 70));
      final onItsWay = inks();
      expect(onItsWay, isNot(contains(chosen)));
      await tester.pumpWidget(page(0));
      expect(inks(), onItsWay);
      await _run(tester, const Duration(seconds: 1));
      expect(inks(), [chosen, other, other]);
    });
  });

  testWidgets('the number pad reports its keys, and has no point where none is asked for', (tester) async {
    usePhone(tester);
    final keys = <String>[];
    Widget pad({VoidCallback? onPoint}) =>
        _column([Keypad(onDigit: keys.add, onDelete: () => keys.add('<'), onPoint: onPoint)]);

    await tester.pumpWidget(pad(onPoint: () => keys.add('.')));
    for (final key in ['1', '0', 'Decimal point', '5', 'Delete']) {
      await tester.tap(find.bySemanticsLabel(key));
    }
    expect(keys, ['1', '0', '.', '5', '<']);

    await tester.pumpWidget(pad());
    expect(_spoken(tester), ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0', 'Delete']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a hardware keyboard types on the number pad', (tester) async {
    usePhone(tester);
    final keys = <String>[];
    Widget pad({VoidCallback? onPoint}) =>
        _column([Keypad(onDigit: keys.add, onDelete: () => keys.add('<'), onPoint: onPoint)]);

    await tester.pumpWidget(pad(onPoint: () => keys.add('.')));
    await tester.pump();
    for (final key in [
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.period,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.keyA,
      LogicalKeyboardKey.backspace,
    ]) {
      await tester.sendKeyEvent(key);
    }
    expect(keys, ['4', '.', '2', '<']);

    // The drawn keys stay within reach, and digits go on from there.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
    expect(keys.skip(4), ['1', '7']);

    await tester.pumpWidget(pad());
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    expect(keys, hasLength(6));
    expect(_spoken(tester), hasLength(11), reason: 'what listens to the keyboard is no stop of its own');
    await tester.pumpWidget(const SizedBox());
  });

  group('Headings', () {
    SemanticsData data(String words) => _stop(words).evaluate().single.getSemanticsData();

    testWidgets('have the level that Android needs, and are a stop of their own', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        themed(
          AppPage(
            bar: const TopBar('Orders'),
            child: ListView(
              children: const [
                SectionTitle('Open'),
                Column(children: [Heading(Text('Best sellers')), Text('Of this week')]),
              ],
            ),
          ),
        ),
      );
      expect(
        [
          for (final title in ['Orders', 'Open', 'Best sellers']) data(title).headingLevel,
        ],
        [1, 2, 2],
      );
      expect(_stop('Orders'), isSemantics(isHeader: true, namesRoute: true));
      expect(data('Of this week').headingLevel, 0);
    });

    testWidgets('are the whole block among words that are read out together', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        _column([
          Semantics(
            container: true,
            liveRegion: true,
            child: const Column(children: [Heading(Text('Completed'), apart: false), Text('Today')]),
          ),
        ]),
      );
      expect(_spoken(tester), ['Completed, Today']);
      expect(data('Completed, Today').headingLevel, 2);
    });

    testWidgets('a message that takes the place of a form is read out whole', (tester) async {
      usePhone(tester);
      Widget message({required bool live}) => _column([
        StageMessage(
          icon: LucideIcons.mail,
          title: 'Request sent',
          text: 'We answer today.',
          actions: [AppButton('Done', onTap: () {})],
          live: live,
        ),
      ]);
      await tester.pumpWidget(message(live: true));
      expect(_spoken(tester), ['Request sent, We answer today.', 'Done']);
      expect(_stop('Request sent, We answer today.'), isSemantics(isLiveRegion: true));
      await tester.pumpWidget(message(live: false));
      expect(_spoken(tester), ['Request sent', 'We answer today.', 'Done']);
    });

    testWidgets('a page can say another name than it shows', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_column(const [TopBar('Services', spokenTitle: 'Services, IMEI')]));
      expect(_spoken(tester), ['Back', 'Services, IMEI']);
      expect(find.text('Services'), findsOneWidget);
    });

    testWidgets('a page without a title in its bar has no empty stop there', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_column(const [TopBar('')]));
      expect(_spoken(tester), ['Back']);
    });

    testWidgets('the title of a page offers the refresh of its list while there is one', (tester) async {
      usePhone(tester, stillMotion: true);
      const refresh = CustomSemanticsAction(label: 'Refresh');
      final reads = <Completer<void>>[];
      Widget page({required bool list}) => themed(
        AppPage(
          bar: const TopBar('Orders'),
          child: list
              ? PullToRefresh(
                  onRefresh: () => (reads..add(Completer())).last.future,
                  child: ListView(children: const [Text('First')]),
                )
              : const Text('Empty'),
        ),
      );
      await tester.pumpWidget(page(list: true));
      await tester.pump();
      tester.semantics
        ..customAction(_stop('Orders'), refresh)
        ..customAction(_stop('Orders'), refresh);
      expect(reads, hasLength(1), reason: 'it runs already');
      reads.single.complete();
      await _run(tester, Motion.change);

      await tester.pumpWidget(page(list: false));
      await tester.pump();
      expect(_stop('Orders'), isSemantics(hasTapAction: false));
      expect(data('Orders').customSemanticsActionIds, anyOf(isNull, isEmpty));
    });

    testWidgets('the title of a sheet offers to close it', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(themed(const SizedBox.expand()));
      unawaited(
        showSheet<void>(
          tester.element(find.byType(SizedBox)),
          label: 'Sign out',
          builder: (_) => const SheetMessage(title: 'Sign out?', actions: []),
        ),
      );
      await tester.pumpAndSettle();
      expect(data('Sign out?').headingLevel, 1);
      tester.semantics.customAction(_stop('Sign out?'), const CustomSemanticsAction(label: 'Close'));
      await tester.pumpAndSettle();
      expect(find.text('Sign out?'), findsNothing);
    });
  });

  group('Notices', () {
    testWidgets('a notice is announced and leaves by itself', (tester) async {
      usePhone(tester);
      (await _noticeHost(tester)).done('Profile updated');
      await _run(tester, Motion.enter);
      expect(_stop('Profile updated'), isSemantics(isLiveRegion: true));
      await _run(tester, Motion.notice);
      expect(find.byType(Notice), findsNothing);
    });

    testWidgets('a new notice takes the place of the old one and stays its whole time', (tester) async {
      usePhone(tester);
      final host = await _noticeHost(tester)
        ..done('Profile updated');
      await _run(tester, const Duration(seconds: 3));
      host.problem('You are offline');
      await _run(tester, Motion.enter);
      expect(find.text('Profile updated'), findsNothing);
      await _run(tester, const Duration(seconds: 3));
      expect(find.text('You are offline'), findsOneWidget, reason: 'only the time of the first one is over');
      await _run(tester, const Duration(seconds: 1));
      expect(find.byType(Notice), findsNothing);
    });

    testWidgets('a notice stays longer for a person who listens', (tester) async {
      usePhone(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        accessibleNavigation: true,
      );
      (await _noticeHost(tester)).done('Profile updated');
      await _run(tester, Motion.notice * 1.5);
      expect(find.byType(Notice), findsOneWidget);
      await _run(tester, Motion.notice);
      expect(find.byType(Notice), findsNothing);
    });

    testWidgets('a swipe down takes a notice away, and the next one is shown', (tester) async {
      usePhone(tester);
      final host = await _noticeHost(tester)
        ..done('Profile updated');
      await _run(tester, Motion.enter);
      await tester.fling(find.byType(Notice), const Offset(0, 80), 1000);
      await _run(tester, const Duration(milliseconds: 600));
      expect(find.byType(Notice), findsNothing);

      host.done('Address saved');
      await _run(tester, const Duration(seconds: 3));
      expect(find.text('Address saved'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a notice stands over the lower bar of the page, however high it is', (tester) async {
      usePhone(tester);
      final navigator = GlobalKey<NavigatorState>();
      Widget page(List<Widget> buttons) => AppPage(
        bottom: BottomBar(
          child: Column(mainAxisSize: MainAxisSize.min, spacing: 10, children: buttons),
        ),
        child: const SizedBox(),
      );
      const button = AppButton('Save', onTap: null);
      final buttons = ValueNotifier(const [button]);
      addTearDown(buttons.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light),
          navigatorKey: navigator,
          builder: (_, child) => NoticeHost(child: child!),
          home: ValueListenableBuilder(valueListenable: buttons, builder: (_, buttons, _) => page(buttons)),
        ),
      );
      double gap() => tester.getRect(find.byType(BottomBar)).top - tester.getRect(find.byType(Notice)).bottom;
      tester.state<NoticeHostState>(find.byType(NoticeHost)).done('Profile updated');
      await _run(tester, Motion.enter);
      expect(gap(), closeTo(16, 0.1));
      buttons.value = const [button, button];
      await _run(tester, Motion.enter * 1.5);
      expect(gap(), closeTo(16, 0.1));

      // A page without a bar lies over it, and goes.
      unawaited(
        navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => const AppPage(child: SizedBox()))),
      );
      await _run(tester, Motion.enter * 1.5);
      expect(designPhone.height - tester.getRect(find.byType(Notice)).bottom, closeTo(24 + 80, 0.1));
      navigator.currentState!.pop();
      await _run(tester, Motion.enter * 1.5);
      expect(gap(), closeTo(16, 0.1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a long notice at a large text leaves room for the page', (tester) async {
      usePhone(tester, size: smallPhone, text: 2);
      (await _noticeHost(tester)).problem('The shop could not be reached. ' * 8);
      await _run(tester, Motion.enter);
      expect(tester.getSize(find.byType(Notice)).height, lessThan(smallPhone.height * 0.4));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a notice lies over the keyboard', (tester) async {
      usePhone(tester, size: smallPhone);
      (await _noticeHost(tester)).problem('You are offline');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await _run(tester, Motion.enter);
      expect(tester.getRect(find.byType(Notice)).bottom, inInclusiveRange(300, 640 - 300));
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Pages', () {
    testWidgets('the main button stays over the bar of the gestures and over the keyboard', (tester) async {
      usePhone(tester, size: smallPhone, text: 2);
      const content = Key('content');
      await tester.pumpWidget(
        themed(
          AppPage(
            bar: const TopBar('Add funds'),
            bottom: BottomBar(child: AppButton(r'Pay $9.80', onTap: () {})),
            child: const SizedBox.expand(key: content),
          ),
        ),
      );
      Rect button() => tester.getRect(find.byType(AppButton));
      Rect middle() => tester.getRect(find.byKey(content));
      expect(button().bottom, lessThanOrEqualTo(640 - 24));
      expect(middle().bottom, lessThan(button().top));

      tester.view
        ..viewInsets = const FakeViewPadding(bottom: 300)
        ..padding = const FakeViewPadding(top: 44);
      await tester.pump();
      expect(button().bottom, inInclusiveRange(320, 640 - 300));
      expect(middle().bottom, lessThan(button().top));
      expect(middle().height, greaterThan(100));
    });

    testWidgets('the arrow goes back to the page before', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(themed(const Text('Home')));
      const security = AppPage(bar: TopBar('Security'), child: SizedBox());
      unawaited(
        tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => security)),
      );
      await tester.pumpAndSettle();
      expect(_spoken(tester), ['Back', 'Security']);
      tester.semantics.tap(_stop('Back'));
      await tester.pumpAndSettle();
      expect(_spoken(tester), ['Home']);
    });

    testWidgets('the signs of the system bars are light over a dark page', (tester) async {
      usePhone(tester);
      Future<Brightness?> signs(Widget page, Brightness theme) async {
        await tester.pumpWidget(themed(page, brightness: theme));
        await tester.pumpAndSettle();
        return SystemChrome.latestStyle?.statusBarIconBrightness;
      }

      expect(await signs(const AppPage(child: SizedBox()), Brightness.light), Brightness.dark);
      expect(await signs(const AppPage(overDark: true, child: SizedBox()), Brightness.light), Brightness.light);
      expect(await signs(const AppPage(child: SizedBox()), Brightness.dark), Brightness.light);
    });

    testWidgets('each bar of the system has the signs of what lies under it', (tester) async {
      usePhone(tester);
      Future<(Brightness?, Brightness?)> signs(Widget page) async {
        await tester.pumpWidget(themed(page));
        await tester.pumpAndSettle();
        final style = SystemChrome.latestStyle;
        return (style?.statusBarIconBrightness, style?.systemNavigationBarIconBrightness);
      }

      const head = Align(
        alignment: Alignment.topCenter,
        child: Stage(child: SizedBox(height: 200, width: double.infinity)),
      );
      expect(await signs(const AppPage(child: head)), (Brightness.light, Brightness.dark));
      const bar = BottomBar(child: SizedBox(height: 52));
      expect(await signs(const AppPage(overDark: true, bottom: bar, child: head)), (Brightness.light, Brightness.dark));
    });

    testWidgets('the title of a bar breaks no word between two buttons', (tester) async {
      usePhone(tester, size: smallPhone, text: 2);
      double letters() => tester.renderObject<RenderParagraph>(find.byType(Text)).textScaler.scale(10);
      const button = AppIconButton(LucideIcons.settings, label: 'Settings', onTap: null);
      await tester.pumpWidget(themed(const TopBar('Notifications', actions: [button, button])));
      expect(_isWhole(tester, 'Notifications'), isTrue);
      expect(letters(), inExclusiveRange(10, 20));
      await tester.pumpWidget(themed(const TopBar('Wallet', actions: [button, button])));
      expect(letters(), 20, reason: 'it has room for the whole size');
    });

    testWidgets('the title of a tab stands on one line with its bell, and the page begins under it', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        _column(const [TabHeader('Orders', end: BellButton(unread: 3, onTap: null)), Text('First')]),
      );
      // The status bar of the test phone is 44 high; [SafeArea] took it away.
      expect(tester.getCenter(find.text('Orders')).dy, 44 + 34);
      expect(tester.getCenter(find.byType(BellButton)).dy, 44 + 34);
      expect(tester.getRect(find.byType(BellButton)).right, designPhone.width - 8);
      expect(tester.getRect(find.text('First')).top, 44 + 56);
    });

    testWidgets('the bell says its number and swings only for news', (tester) async {
      usePhone(tester);
      Future<bool> swings({required int unread, required int news}) async {
        await tester.pumpWidget(_column([BellButton(unread: unread, news: news, onTap: () {})]));
        await _run(tester, Motion.swing ~/ 8);
        final angle = _movement(tester, Swing).entry(1, 0).abs();
        await _run(tester, Motion.swing);
        return angle > 0.05;
      }

      expect(await swings(unread: 1, news: 0), isFalse, reason: 'it was unread when the page opened');
      expect(_spoken(tester), ['Notifications, 1 unread']);
      expect(await swings(unread: 120, news: 1), isTrue);
      expect(_spoken(tester), ['Notifications, 120 unread']);
      expect(await swings(unread: 0, news: 1), isFalse);
      expect(_spoken(tester), ['Notifications']);
      expect(await swings(unread: 1, news: 2), isTrue);
    });

    testWidgets('the number of the bell swells also when it is the first one', (tester) async {
      usePhone(tester);
      Future<void> bell(int unread, int news) =>
          tester.pumpWidget(_column([BellButton(unread: unread, news: news, onTap: () {})]));
      await bell(0, 0);
      await bell(1, 1);
      await _run(tester, Motion.pop ~/ 3);
      expect(_movement(tester, Pop).getMaxScaleOnAxis(), greaterThan(1.15));
      await _run(tester, Motion.pop);
    });

    testWidgets('the first running order makes the number on Orders swell, the first number read does not', (
      tester,
    ) async {
      usePhone(tester);
      Future<double> size(int? running) async {
        await tester.pumpWidget(_column([AppNavigationBar(tab: AppTab.home, onTab: (_) {}, runningOrders: running)]));
        await _run(tester, Motion.pop ~/ 3);
        final size = _movement(tester, Pop).getMaxScaleOnAxis();
        await _run(tester, Motion.pop);
        return size;
      }

      await tester.pumpWidget(_column([AppNavigationBar(tab: AppTab.home, onTab: (_) {}, runningOrders: null)]));
      expect(await size(2), 1, reason: 'it was so when the app started');
      expect(await size(1), 1);
      expect(await size(0), 1);
      expect(_spoken(tester), isNot(contains(contains('running'))));
      expect(await size(1), greaterThan(1.15));
    });
  });

  group('Pulling a page whose head is a stage', () {
    late Completer<void> read;
    Future<void> open(WidgetTester tester) async {
      usePhone(tester);
      read = Completer();
      await tester.pumpWidget(
        themed(
          AppPage(
            child: PullToRefresh(
              top: 44,
              onStage: true,
              onRefresh: () => read.future,
              child: ListView(
                padding: EdgeInsets.zero,
                children: const [
                  Stage(child: SizedBox(height: 300, width: double.infinity)),
                  SizedBox(height: 1200),
                ],
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('the stage fills the gap, and the ring is in it and never larger', (tester) async {
      await open(tester);
      expect(tester.getSize(find.byType(StageAbove)).height, 0);
      final finger = await tester.startGesture(const Offset(200, 200));
      await finger.moveBy(const Offset(0, kTouchSlop + 1));
      final start = tester.getTopLeft(find.byType(Stage)).dy;
      for (var step = 0; step < 16; step++) {
        await finger.moveBy(const Offset(0, 10));
        await tester.pump();
        final head = tester.getTopLeft(find.byType(Stage)).dy;
        expect(head, greaterThan(start));
        expect(tester.getSize(find.byType(StageAbove)).height, greaterThanOrEqualTo(head));
        final ring = tester.getRect(find.byType(Orbit));
        expect(ring.top, greaterThanOrEqualTo(44 - 0.01));
        expect(ring.bottom, lessThanOrEqualTo(44 + head + 0.01));
      }
      expect(tester.getRect(find.byType(Orbit)).height, 40);
      expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.light);

      await finger.up();
      read.complete();
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(StageAbove)).height, 0);
    });

    testWidgets('the signs of the status bar keep a dark ground once the head was scrolled away', (tester) async {
      await open(tester);
      Color ground() => tester
          .widget<ColoredBox>(find.descendant(of: find.byType(PullToRefresh), matching: find.byType(ColoredBox)).last)
          .color;
      expect(ground().a, 0);
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(ground(), AppColors.light.stage);
      expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.light);
    });
  });

  group('Rows', () {
    testWidgets('the line between two rows takes no height of its own', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        _column([
          RowGroup(
            children: [
              for (final title in const ['Orders', 'Wallet', 'Invoices']) LinkRow(title: title, onTap: () {}),
            ],
          ),
        ]),
      );
      expect(tester.getSize(find.byType(RowGroup)).height, 3 * 56);
      await tester.pumpWidget(_column(const [RowBones(count: 3)]));
      expect(tester.getSize(find.byType(RowBones)).height, 3 * 62);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a large value stands under its name and neither breaks inside a word', (tester) async {
      Rect place(String text) => tester.getRect(find.text(text));
      const name = 'Member since';
      const value = 'November 9, 2026';
      Widget row() => _column(const [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 32),
          child: ValueRow(name, value, icon: LucideIcons.clock),
        ),
      ]);
      usePhone(tester, size: smallPhone);
      await tester.pumpWidget(row());
      expect(place(value).center.dy, place(name).center.dy);
      expect(place(value).right, 360 - 32);

      usePhone(tester, size: smallPhone, text: 2);
      await tester.pumpWidget(row());
      expect(place(value).top, greaterThanOrEqualTo(place(name).bottom));
      expect(place(name).left, 32);
      expect([_isWhole(tester, name), _isWhole(tester, value)], [true, true]);
    });

    testWidgets('a quiet title brings its own room', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_column(const [Text('Above'), SectionTitle('Settings', quiet: true), Text('Below')]));
      Rect place(String text) => tester.getRect(find.text(text));
      expect(place('Settings').top - place('Above').bottom, 22);
      expect(place('Below').top - place('Settings').bottom, 9);
      expect(_stop('Settings'), isSemantics(isHeader: true));
    });
  });

  testWidgets('the message of a sheet can have an icon over its title and more than one paragraph', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      themed(
        const SheetMessage(
          icon: IconTile(LucideIcons.trash2, tone: Tone.danger, size: 52, round: false),
          title: 'Delete your personal data?',
          text: 'We erase your name.\nOur team follows up.',
          actions: [],
        ),
      ),
    );
    Rect place(Finder part) => tester.getRect(part);
    expect(place(find.byType(IconTile)).size, const Size.square(52));
    expect(place(find.text('Delete your personal data?')).top - place(find.byType(IconTile)).bottom, 16);
    expect(place(find.text('Our team follows up.')).top - place(find.text('We erase your name.')).bottom, 10);
  });

  testWidgets('an IMEI is read as one number, digit by digit', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_column(const [ImeiBoxes(_imei)]));
    expect(_spoken(tester), ['IMEI 3 5 3 0 1 2 3 4 5 6 7 8 9 0 1']);
  });

  group('Cards and messages', () {
    testWidgets('a card is one stop with all its texts', (tester) async {
      usePhone(tester);
      final opened = <String>[];
      await tester.pumpWidget(
        _column([
          ServiceCard(
            name: 'Clean check',
            time: '5 min',
            price: r'$0.47',
            picture: const SizedBox(),
            onTap: () => opened.add('service'),
          ),
          RunningOrderCard(
            stage: OrbitStage.processing,
            status: 'Processing',
            title: 'iPhone unlock',
            note: 'Delivered within 2 days',
            picture: const SizedBox(),
            onTap: () => opened.add('order'),
          ),
          const ValueRow('SIM lock', 'Locked'),
        ]),
      );
      const service = r'Clean check, 5 min, $0.47';
      const order = 'Processing, iPhone unlock, Delivered within 2 days';
      expect(_spoken(tester), [service, order, 'SIM lock, Locked']);
      tester.semantics.tap(_stop(service));
      tester.semantics.tap(_stop(order));
      expect(opened, ['service', 'order']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a message reads its words before its buttons', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        _column([
          StageMessage(
            icon: LucideIcons.listOrdered,
            title: 'No orders yet',
            text: 'Pick a service.',
            reference: 'Reference 4f1c',
            actions: [AppButton('Browse services', onTap: () {})],
          ),
        ]),
      );
      expect(_spoken(tester), ['No orders yet', 'Pick a service.', 'Reference 4f1c', 'Browse services']);
      expect(_stop('No orders yet'), isSemantics(isHeader: true));
    });

    testWidgets('the badge of a card is read with it and gives way with it under the finger', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        _column([
          ServiceCard(
            name: 'Clean check',
            price: r'$0.47',
            picture: const SizedBox(),
            badge: 'Best match',
            onTap: () {},
          ),
        ]),
      );
      expect(_spoken(tester), [r'Best match, Clean check, $0.47']);
      final rest = tester.getTopLeft(find.text('Best match'));
      final finger = await tester.press(find.text('Best match'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.getTopLeft(find.text('Best match')).dx, greaterThan(rest.dx));
      await finger.up();
      await tester.pumpAndSettle();
    });

    for (final (text, tall) in [(1.0, false), (1.3, false), (1.0, true)]) {
      testWidgets('the skeleton of a service card has the height of the card, text $text, tall $tall', (tester) async {
        usePhone(tester, size: smallPhone, text: text);
        final card = ServiceCard(
          name: 'Griffin-Unlocker Create New Account 12 Months',
          time: '5 min',
          price: r'$43.30',
          picture: const SizedBox(),
          tall: tall,
          onTap: () {},
        );
        await tester.pumpWidget(themed(ServiceRow([card, ServiceCardBones(tall: tall)])));
        final height = tester.getSize(find.byType(ServiceCard)).height;
        expect(tester.getSize(find.byType(ServiceCardBones)).height, closeTo(height, 0.5));
      });
    }

    testWidgets('a step says how it went, and its time goes under it when there is no room beside it', (tester) async {
      const steps = [
        OrderStep('Payment confirmed', state: StepPhase.done, end: '10:42 AM UTC'),
        OrderStep('Rejected', state: StepPhase.refused, end: '10:44 AM UTC'),
        OrderStep('Delivered', state: StepPhase.next, end: 'Usually within one to three business days'),
      ];
      usePhone(tester, size: smallPhone);
      await tester.pumpWidget(_column(const [Padding(padding: EdgeInsets.all(16), child: StepList(steps))]));
      Rect of(String words) => tester.getRect(find.text(words));
      expect(of('10:42 AM UTC').center.dy, of('Payment confirmed').center.dy);
      expect(of('Rejected').top - of('Payment confirmed').top, 38);
      expect(of(steps.last.end!).top, greaterThanOrEqualTo(of('Delivered').bottom));
      expect(
        [for (final step in steps) tester.getSemantics(find.text(step.title)).value],
        ['Done', 'Refused', 'Not yet'],
      );

      // The boards of the dark stage give a row more room.
      await tester.pumpWidget(_column(const [StepList(steps, onStage: true)]));
      expect(of('Rejected').top - of('Payment confirmed').top, 42);

      usePhone(tester, size: smallPhone, text: 2);
      await tester.pumpWidget(_column(const [Padding(padding: EdgeInsets.all(16), child: StepList(steps))]));
      expect(of('10:42 AM UTC').topLeft, of('Payment confirmed').bottomLeft);
      expect(tester.takeException(), isNull);
    });

    for (final text in [1.0, 1.3]) {
      testWidgets('the skeleton of rows has the height of the rows, text $text', (tester) async {
        usePhone(tester, text: text);
        for (final switches in [false, true]) {
          Widget row(int _) => switches
              ? SwitchRow(icon: LucideIcons.bell, title: 'Bell', note: 'Note', on: true, onChanged: (_) {})
              : LinkRow(icon: LucideIcons.bell, title: 'Bell', note: 'Note', onTap: () {});
          await tester.pumpWidget(
            _column([RowGroup(children: List.generate(3, row)), RowBones(count: 3, switches: switches)]),
          );
          final height = tester.getSize(find.byType(RowGroup)).height;
          // The lines of a scaled text are rounded up to whole pixels.
          expect(tester.getSize(find.byType(RowBones)).height, closeTo(height, 3));
        }
      });
    }

    testWidgets('a skeleton is one word for TalkBack and rests without animations', (tester) async {
      usePhone(tester, stillMotion: true);
      await tester.pumpWidget(_column(const [Breathing(label: 'Loading services', child: RowBones())]));
      expect(_spoken(tester), ['Loading services']);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  // A timer or a ticker that is left fails the test by itself.
  testWidgets('a page can go in the middle of every motion', (tester) async {
    usePhone(tester);
    final text = TextEditingController();
    addTearDown(text.dispose);
    Widget page({required bool changed}) => _column([
      AppButton('Pay', busy: changed, onTap: () {}),
      AppField(controller: text, label: 'Email address', error: changed ? _problem : null),
      SwitchRow(title: 'Hide my balance', on: changed, onChanged: (_) {}),
      BellButton(unread: changed ? 1 : 0, news: changed, onTap: () {}),
      ImeiBoxes(changed ? _imei : _otherImei),
      const Breathing(label: 'Loading', child: Bone()),
      const Expanded(child: NoticeHost(child: SizedBox.expand())),
    ]);
    await tester.pumpWidget(page(changed: false));
    tester.state<NoticeHostState>(find.byType(NoticeHost)).done('Profile updated');
    await tester.pumpWidget(page(changed: true));
    await _run(tester, const Duration(milliseconds: 50));
    await tester.pumpWidget(const SizedBox());
    expect(tester.hasRunningAnimations, isFalse);
  });

  group('Icons', () {
    test('every icon can be drawn and stays on its grid of 24', () {
      final grid = const Rect.fromLTWH(0, 0, 24, 24).inflate(0.01);
      for (final icon in LucideIcons.all) {
        for (final data in icon.paths) {
          final lines = parseSvgPath(data).computeMetrics().toList();
          expect(lines, isNotEmpty, reason: '${icon.name}: $data');
          for (final line in lines) {
            for (var i = 0; i <= 20; i++) {
              final point = line.getTangentForOffset(line.length * i / 20)!.position;
              expect(grid.contains(point), isTrue, reason: '${icon.name}: $point of $data');
            }
          }
        }
      }
    });

    testWidgets('an icon has the colour of the words around it and is silent without a label', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        _column(const [
          DefaultTextStyle(
            style: TextStyle(color: AppColors.gold),
            child: AppIcon(LucideIcons.x),
          ),
          AppIcon(LucideIcons.lock, label: 'Locked'),
        ]),
      );
      expect(find.byType(AppIcon).first, paints..path(color: AppColors.gold));
      expect(_spoken(tester), ['Locked']);
    });
  });

  group('Theme choice', () {
    ProviderContainer app(JsonStore store) =>
        ProviderContainer.test(overrides: [jsonStoreProvider.overrideWithValue(store)]);

    test('the choice is there again after a restart', () async {
      final store = MemoryJsonStore();
      app(store).read(themeChoiceProvider.notifier).choose(ThemeMode.dark);
      final restarted = app(store);
      expect(restarted.read(themeChoiceProvider), ThemeMode.system);
      await pumpEventQueue();
      expect(restarted.read(themeChoiceProvider), ThemeMode.dark);
    });

    test('a stored value nobody knows counts as no choice', () async {
      for (final stored in ['"sepia"', '7', '{}']) {
        final container = app(MemoryJsonStore()..values['theme'] = stored)..read(themeChoiceProvider);
        await pumpEventQueue();
        expect(container.read(themeChoiceProvider), ThemeMode.system, reason: stored);
      }
    });

    test('a choice made while the stored one is read wins', () async {
      final store = _SlowStore();
      final container = app(store);
      container.read(themeChoiceProvider.notifier).choose(ThemeMode.light);
      store.stored.complete('dark');
      await pumpEventQueue();
      expect(container.read(themeChoiceProvider), ThemeMode.light);
    });

    test('a stored choice that arrives after the app is gone does nothing', () async {
      final store = _SlowStore();
      app(store)
        ..read(themeChoiceProvider)
        ..dispose();
      store.stored.complete('dark');
      await pumpEventQueue();
    });
  });
}

/// A disk that answers when the test says so.
final class _SlowStore implements JsonStore {
  final Completer<Object?> stored = Completer();

  @override
  Future<Object?> read(String key) => stored.future;

  @override
  Future<void> write(String key, Object? value) async {}

  @override
  Future<void> delete(String key) async {}
}
