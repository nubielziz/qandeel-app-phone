import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:material_ui/material_ui.dart';

import '../support/live.dart';
import '../support/pump.dart';
import 'helpers.dart';

const _onItsSide = Size(640, 360);
const _names = ['name', 'email', 'country', 'phone'];
const _hint = 'Review your changes.';
const _last = 'We never share your details.';

/// The longest that stands over a button.
const _limited = ApiFailure(status: 429, code: 'RATE_LIMITED', requestId: 'req-1', retryAfter: Duration(seconds: 90));

Failure _wrong(List<String> fields, {String code = 'REQUIRED'}) =>
    ValidationFailure([for (final field in fields) FieldFailure(field: field, code: code)]);

/// Three boxes to type into and one that opens a choice.
class _Form extends StatefulWidget {
  const _Form({super.key, this.around = false});

  final bool around;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  final boxes = FormBoxes(_names, codes: {'WRONG_CREDENTIALS': 'email'});
  final _texts = {for (final name in _names) name: TextEditingController()};

  void answer(Failure? failure) => setState(() => boxes.follow(failure));
  void change(String name) => setState(() => boxes.changed(name));

  /// Whether there is something to send.
  bool _sends = true;
  void sends(bool now) => setState(() => _sends = now);

  @override
  void dispose() {
    boxes.dispose();
    for (final text in _texts.values) {
      text.dispose();
    }
    super.dispose();
  }

  Widget _box(String name) => boxes.box(
    name,
    name == 'country'
        ? ChoiceField(label: name, value: null, error: boxes[name], attempt: boxes.attempt, onTap: () {})
        : AppField(
            controller: _texts[name]!,
            focus: boxes.focusOf(name),
            label: name,
            error: boxes[name],
            attempt: boxes.attempt,
          ),
  );

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormHead('Your details', 'We need them for your orders.'),
        for (final name in _names) Padding(padding: const EdgeInsets.only(bottom: 14), child: _box(name)),
      ],
    );
    final button = _sends ? AppButton('Save', onTap: () {}) : null;
    final refusal = Refusal.of(boxes.refusal);
    return AppPage(
      bar: const TopBar('Profile'),
      child: widget.around
          ? FormFrame.around(
              refusal: refusal,
              hint: const Text(_hint),
              button: button,
              scroll: (end) => ListView(children: [content, ?end]),
            )
          : FormFrame(refusal: refusal, last: const Text(_last), button: button, child: content),
    );
  }
}

/// A form on screen, with what the test looks at.
final class _Shown {
  _Shown(this.screen);

  static Future<_Shown> open(LiveScreen screen, {bool around = false}) async {
    final shown = _Shown(screen);
    await screen.show(_Form(key: shown._key, around: around));
    return shown;
  }

  final LiveScreen screen;
  final _key = GlobalKey<_FormState>();

  _FormState get form => _key.currentState!;
  WidgetTester get tester => screen.tester;

  Future<void> answer(Failure? failure) async {
    form.answer(failure);
    await screen.pass(800);
  }

  Future<void> keyboard(double height) async {
    tester.view.viewInsets = FakeViewPadding(bottom: height);
    await screen.pass(400);
  }

  Rect of(Finder finder) => tester.getRect(finder);
  Finder box(String name) =>
      find.byWidgetPredicate((widget) => widget is AppField && widget.label == name || widget is ChoiceField);
  Rect get button => of(find.byType(AppButton));

  /// Where the boxes are seen: under the title and over what ends the page.
  Rect get room => of(find.byType(BoxInView));
  bool typesIn(String name) => form.boxes.focusOf(name).hasFocus;
}

void main() {
  setUpAll(loadAppFont);

  group('the boxes of a form', () {
    testScreen('tell what is wrong with each, and the first one gets the focus', (screen) async {
      final shown = await _Shown.open(screen);
      await shown.answer(_wrong(['phone', 'email']));
      expect(find.text('This field is required.'), findsNWidgets(2));
      expect(shown.typesIn('email'), isTrue, reason: 'it is drawn before the phone number');
      expect(shown.form.boxes.refusal, isNull);

      shown.form.change('email');
      await screen.pass();
      expect(find.text('This field is required.'), findsOneWidget);
      await shown.answer(null);
      expect(find.text('This field is required.'), findsNothing);
    });

    testScreen('leave to the whole form what none of them can say', (screen) async {
      final shown = await _Shown.open(screen);
      await screen.tester.showKeyboard(shown.box('name'));
      await shown.answer(_limited);
      expect(find.textContaining('Try again in 90 s'), findsOneWidget);
      expect(shown.typesIn('name'), isFalse, reason: 'the keyboard would cover it');

      await shown.answer(_wrong(['taxId', 'name']));
      expect(shown.form.boxes['name'], 'This field is required.');
      expect(shown.form.boxes.refusal, isNotNull, reason: 'no box has this name');
    });

    testScreen('can tell a refusal of the whole form', (screen) async {
      final shown = await _Shown.open(screen);
      await shown.answer(const ApiFailure(status: 401, code: 'WRONG_CREDENTIALS'));
      expect(shown.form.boxes['email'], isNotNull);
      expect(shown.form.boxes.refusal, isNull);
      expect(shown.typesIn('email'), isTrue);
    });

    testScreen('count the tries, so that the same sentence shakes again', (screen) async {
      final shown = await _Shown.open(screen);
      await shown.answer(_wrong(['name']));
      final first = shown.form.boxes.attempt;
      await shown.answer(_wrong(['name']));
      expect(shown.form.boxes.attempt, greaterThan(first));
    });

    testScreen('lead to one that opens a choice', (screen) async {
      final shown = await _Shown.open(screen);
      await shown.answer(_wrong(['country']));
      final focus = FocusManager.instance.primaryFocus!.context!;
      expect(focus.findAncestorWidgetOfExactType<ChoiceField>(), isNotNull);
      expect(screen.tester.testTextInput.isVisible, isFalse);
    });

    testScreen('come back into view with their name and their sentence', size: smallPhone, (screen) async {
      final shown = await _Shown.open(screen);
      await shown.answer(_wrong(['name']));
      await shown.keyboard(260);
      await screen.tester.drag(find.byType(BoxInView), const Offset(0, -400));
      await screen.pass();
      expect(shown.of(shown.box('name').first).top, lessThan(shown.room.top));
      // It has the focus already, so the focus alone would change nothing.
      expect(shown.typesIn('name'), isTrue);
      await shown.answer(_wrong(['name']));
      expect(shown.of(find.text('name')).top, greaterThanOrEqualTo(shown.room.top));
      expect(shown.of(find.text('This field is required.')).bottom, lessThanOrEqualTo(shown.room.bottom));
    });
  });

  group('a form', () {
    for (final (size, text, keyboard) in [
      (smallPhone, 1.0, 260.0),
      (smallPhone, 2.0, 260.0),
      (_onItsSide, 1.0, 200.0),
      (_onItsSide, 1.3, 200.0),
    ]) {
      final name = '${size.width.toInt()}x${size.height.toInt()} with text $text';
      for (final around in [false, true]) {
        testScreen('keeps the box that is typed in over the keyboard on $name', size: size, text: text, (screen) async {
          final shown = await _Shown.open(screen, around: around);
          await shown.answer(_limited);
          expect(screen.tester.takeException(), isNull);
          await screen.tap(find.byType(EditableText).last);
          await shown.keyboard(keyboard);
          expect(shown.typesIn('phone'), isTrue);
          final line = shown.of(find.byType(EditableText).last);
          expect(line.top, greaterThanOrEqualTo(shown.room.top));
          expect(line.bottom, lessThanOrEqualTo(shown.room.bottom));
          expect(shown.room.bottom, lessThanOrEqualTo(size.height - keyboard));
        });
      }
    }

    testScreen('keeps room for its boxes over a long refusal', size: smallPhone, text: 2, (screen) async {
      final shown = await _Shown.open(screen);
      await shown.answer(_limited);
      expect(shown.room.height, greaterThan(100));
      expect(shown.button.bottom, lessThan(smallPhone.height));
      // The rest of the refusal can be read.
      final reference = find.text('Reference: req-1');
      await screen.tester.ensureVisible(reference);
      await screen.pass();
      expect(shown.of(reference).bottom, lessThanOrEqualTo(shown.button.top));
    });

    testScreen('gives the room of the small words and of the refusal to the keyboard', (screen) async {
      final shown = await _Shown.open(screen);
      await shown.answer(_limited);
      await screen.tester.showKeyboard(find.byType(EditableText).first);
      await shown.keyboard(300);
      expect(find.byType(Refusal).hitTestable(), findsNothing);
      expect(find.text(_last), findsNothing);
      expect(shown.button.bottom, lessThanOrEqualTo(designPhone.height - 300));
      expect(shown.room.bottom, greaterThan(shown.button.top - 30));

      FocusManager.instance.primaryFocus!.unfocus();
      await shown.keyboard(0);
      expect(find.byType(Refusal).hitTestable(), findsOneWidget);
      expect(find.text(_last), findsOneWidget);
    });

    testScreen('answers a refusal with one touch, also when the keyboard comes and goes', (screen) async {
      final touches = recordHaptics(screen.tester);
      final shown = await _Shown.open(screen);
      // At the very moment of another test's refusal it would count as the same one.
      await screen.tester.pump(const Duration(milliseconds: 7));
      await shown.answer(_limited);
      await shown.keyboard(300);
      await shown.keyboard(0);
      expect(touches, [refused]);
    });

    testScreen('has a line over its button until it is refused', (screen) async {
      final shown = await _Shown.open(screen, around: true);
      expect(shown.of(find.text(_hint)).bottom, lessThan(shown.button.top));
      await shown.keyboard(300);
      expect(find.text(_hint), findsNothing);
      await shown.keyboard(0);
      await shown.answer(_limited);
      expect(find.text(_hint), findsNothing);
    });

    testScreen('opens and closes its bar with what there is to send', (screen) async {
      final shown = await _Shown.open(screen);
      final (open, page) = (shown.room.bottom, designPhone.height);
      shown.form.sends(false);
      await screen.pass(50);
      await screen.pass(50);
      expect(shown.room.bottom, inExclusiveRange(open, page), reason: 'the bar takes its time');
      await screen.pass();
      expect(shown.room.bottom, page);
      expect(find.byType(AppButton), findsNothing);
      shown.form.sends(true);
      await screen.pass();
      expect(shown.room.bottom, open);
    });

    testScreen('keeps a notice over its bar', (screen) async {
      final shown = await _Shown.open(screen);
      NoticeHost.of(shown._key.currentContext!).done('Profile updated');
      await screen.pass();
      expect(shown.of(find.byType(Notice)).bottom, lessThan(shown.of(find.byType(BottomBar)).top));
      await shown.keyboard(300);
      expect(shown.of(find.byType(Notice)).bottom, lessThan(shown.of(find.byType(BottomBar)).top));
      await screen.pass(8000);
    });

    testScreen('ends with its button on a phone that lies on its side', size: _onItsSide, (screen) async {
      for (final around in [false, true]) {
        final shown = await _Shown.open(screen, around: around);
        await shown.answer(_limited);
        expect(shown.room.bottom, _onItsSide.height, reason: 'no bar takes the room of the boxes');
        await screen.tester.drag(find.byType(BoxInView), const Offset(0, -900));
        await screen.pass();
        expect(shown.button.bottom, lessThanOrEqualTo(_onItsSide.height - 24));
        expect(shown.of(find.byType(Refusal)).bottom, lessThan(shown.button.top));
      }
    });

    testScreen('leaves somebody alone who scrolls while a box has the focus', size: smallPhone, (screen) async {
      final shown = await _Shown.open(screen);
      await screen.tester.showKeyboard(find.byType(EditableText).first);
      await shown.keyboard(260);
      final position = screen.tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      await screen.tester.drag(find.byType(BoxInView), const Offset(0, -150));
      await screen.pass(1000);
      expect(position.pixels, greaterThan(100));
    });
  });
}
