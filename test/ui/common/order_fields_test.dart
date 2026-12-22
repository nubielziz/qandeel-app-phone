import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/motion/drawn_icon.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/pop_in.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/imei_boxes.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:material_ui/material_ui.dart';

import '../support/live.dart';
import '../support/pump.dart';
import 'helpers.dart';

const _imei = '356938035643809';
const _other = '490154203237518';

OrderField _field(OrderFieldType type, {bool required = true, List<String> options = const []}) =>
    OrderField(key: type.name, label: 'Box', type: type, required: required, options: options);

final _box = find.byType(EditableText);

/// One box on a form that keeps its value.
final class _Form {
  _Form(this.field, [String value = '']) : value = ValueNotifier(value);

  final OrderField field;
  final ValueNotifier<String> value;
  final FocusNode focus = FocusNode();
  final List<String> sent = [];
  double above = 0;

  Widget get page => partsPage([
    SizedBox(height: above),
    changing(
      value,
      (now) => OrderFieldBox(
        field: field,
        value: now,
        focus: focus,
        onChanged: (typed) {
          sent.add(typed);
          value.value = typed;
        },
      ),
    ),
    const SizedBox(height: 900),
  ]);
}

void main() {
  setUpAll(loadAppFont);

  group('the box of an order field', () {
    testScreen('has the keyboard, the length and the lines of its type', (screen) async {
      const decimal = TextInputType.numberWithOptions(decimal: true);
      const none = TextCapitalization.none;
      const all = TextCapitalization.characters;
      final expected = <OrderFieldType, (TextInputType, TextCapitalization, int lines, int length)>{
        OrderFieldType.text: (TextInputType.text, none, 1, 500),
        OrderFieldType.number: (decimal, none, 1, 500),
        // Without choices it takes any text, as the shop's check does.
        OrderFieldType.select: (TextInputType.text, none, 1, 500),
        OrderFieldType.textarea: (TextInputType.multiline, none, 4, 500),
        OrderFieldType.imei: (TextInputType.number, none, 1, 24),
        OrderFieldType.imeiBulk: (TextInputType.multiline, none, 6, 1000),
        OrderFieldType.imeisv: (TextInputType.number, none, 1, 24),
        OrderFieldType.serial: (TextInputType.text, all, 1, 40),
        OrderFieldType.iccid: (TextInputType.number, none, 1, 32),
        OrderFieldType.eid: (TextInputType.number, none, 1, 48),
        OrderFieldType.meid: (TextInputType.text, all, 1, 32),
        OrderFieldType.ecid: (TextInputType.text, all, 1, 32),
        OrderFieldType.macAddress: (TextInputType.text, all, 1, 24),
        OrderFieldType.miLockCode: (TextInputType.text, none, 1, 80),
        OrderFieldType.boxSn: (TextInputType.text, all, 1, 48),
        OrderFieldType.unknown: (TextInputType.text, none, 1, 500),
      };
      expect(expected.keys, OrderFieldType.values);
      for (final MapEntry(key: type, value: (keyboard, capitals, lines, length)) in expected.entries) {
        final form = _Form(_field(type));
        await screen.tester.pumpWidget(const SizedBox());
        await screen.show(form.page);
        final text = screen.tester.widget<EditableText>(_box);
        expect(text.keyboardType, keyboard, reason: type.name);
        expect(text.textCapitalization, capitals, reason: type.name);
        expect(text.maxLines, lines, reason: type.name);
        expect(text.textInputAction, lines > 1 ? TextInputAction.newline : TextInputAction.next, reason: type.name);
        await screen.type(_box, 'A' * 1200);
        expect(form.sent.last, hasLength(length), reason: type.name);
      }
    });

    testScreen('says what to type', (screen) async {
      for (final (type, words) in [
        (OrderFieldType.imei, '15 digits'),
        (OrderFieldType.imei, 'Dial *#06# on the phone to see it.'),
        (OrderFieldType.serial, 'Serial number'),
        (OrderFieldType.eid, '32 digits. Spaces and dashes are removed.'),
        (OrderFieldType.macAddress, '12 hexadecimal characters, like AA:BB:CC:DD:EE:FF.'),
      ]) {
        await screen.show(_Form(_field(type)).page);
        expect(find.text(words), findsOneWidget);
      }
    });

    testScreen('says when it may stay empty', (screen) async {
      await screen.show(
        partsPage([OrderFieldBox(field: _field(OrderFieldType.imei, required: false), value: '', onChanged: (_) {})]),
      );
      expect(find.text('Box (optional)'), findsOneWidget);
    });

    testScreen('takes over a value from outside', (screen) async {
      final form = _Form(_field(OrderFieldType.serial), 'C8');
      await screen.show(form.page);
      await screen.type(_box, 'C8PW');
      form.value.value = '';
      await screen.pass();
      expect(screen.tester.widget<EditableText>(_box).controller.text, '');
      expect(form.sent, ['C8PW']);
    });
  });

  group('the box of an IMEI', () {
    late _Form form;

    void expectBoxed(String imei) {
      expect(find.byType(ImeiBoxes), findsOneWidget);
      expect(find.text('This IMEI is valid.'), findsOneWidget);
      expect(find.bySemanticsLabel('IMEI ${imei.split('').join(' ')}'), findsOneWidget);
    }

    testScreen('becomes fifteen boxes when it is complete, and closes the keyboard', (screen) async {
      form = _Form(_field(OrderFieldType.imei));
      await screen.show(form.page);
      await screen.type(_box, _imei.substring(0, 14));
      await screen.type(_box, '${_imei.substring(0, 14)}1');
      expect(find.byType(ImeiBoxes), findsNothing, reason: 'its check digit is wrong');
      expect(screen.tester.testTextInput.isVisible, isTrue);
      await screen.type(_box, '35-693803-564380-9');
      await screen.pass();
      expectBoxed(_imei);
      expect(form.sent.last, '35-693803-564380-9');
      expect(screen.tester.testTextInput.isVisible, isFalse);
    });

    /// How much of each digit and how much of the check under them is seen.
    (List<double>, double) shown(LiveScreen screen) => (
      [
        for (final digit in screen.tester.widgetList<FadeTransition>(
          find.descendant(of: find.byType(PopIn), matching: find.byType(FadeTransition)),
        ))
          digit.opacity.value,
      ],
      screen.tester
          .widget<AppIcon>(find.descendant(of: find.byType(DrawnIcon), matching: find.byType(AppIcon)).first)
          .progress!
          .value,
    );

    void expectAllThere(LiveScreen screen) {
      final (digits, check) = shown(screen);
      expect(digits, List.filled(15, 1.0));
      expect(check, 1);
    }

    testScreen('has the digits and the check of a number that was not typed simply there', (screen) async {
      form = _Form(_field(OrderFieldType.imei), _imei);
      // One frame only: nothing is on its way.
      await screen.tester.pumpWidget(themed(form.page));
      expectAllThere(screen);

      form.value.value = '';
      await screen.tester.pump();
      form.value.value = _other;
      await screen.tester.pump();
      expectAllThere(screen);
    });

    testScreen('lets the digits of a typed number come in within half a second', (screen) async {
      form = _Form(_field(OrderFieldType.imei));
      await screen.show(form.page);
      await screen.type(_box, _imei);
      await screen.tester.pump();
      expect(shown(screen).$1.last, 0);
      expect(shown(screen).$2, lessThan(1));
      for (var i = 0; i < 22; i++) {
        await screen.tester.pump(const Duration(milliseconds: 20));
      }
      expect(shown(screen).$1, List.filled(15, 1.0));
    });

    testScreen('can be typed again, with the keyboard open', (screen) async {
      form = _Form(_field(OrderFieldType.imei), _imei);
      await screen.show(form.page);
      expectBoxed(_imei);
      await screen.tap(find.text('Edit'));
      expect(_box, findsOneWidget);
      expect(form.focus.hasFocus, isTrue);
      expect(screen.tester.testTextInput.isVisible, isTrue);
      expect(form.value.value, _imei);
      await screen.type(_box, _other);
      await screen.pass();
      expectBoxed(_other);
    });

    testScreen('comes into view when the form moves the focus to it, and can still be edited', (screen) async {
      form = _Form(_field(OrderFieldType.imei), _imei)..above = 1100;
      await screen.show(BoxInView(child: form.page));
      expect(screen.tester.getRect(find.byType(ImeiBoxes)).top, greaterThan(designPhone.height));
      form.focus.requestFocus();
      await screen.pass();
      expect(screen.tester.getRect(find.byType(ImeiBoxes)).bottom, lessThan(designPhone.height));
      expect(screen.tester.testTextInput.isVisible, isFalse);
      await screen.tap(find.text('Edit'));
      expect(screen.tester.testTextInput.isVisible, isTrue);
    });

    testScreen('puts a number from outside into the boxes', (screen) async {
      form = _Form(_field(OrderFieldType.imei));
      await screen.show(form.page);
      form.value.value = _imei;
      await screen.pass();
      expectBoxed(_imei);
      form.value.value = '';
      await screen.pass();
      expect(find.byType(ImeiBoxes), findsNothing);
    });

    testScreen('a refused one says why in place of "valid", and shakes for every try', (screen) async {
      const why = 'This IMEI was ordered already.';
      final felt = recordHaptics(screen.tester);
      final attempt = ValueNotifier(0);
      await screen.show(
        partsPage([
          changing(
            attempt,
            (tries) => OrderFieldBox(
              field: _field(OrderFieldType.imei),
              value: _imei,
              error: tries == 0 ? null : why,
              attempt: tries,
              onChanged: (_) {},
            ),
          ),
        ]),
      );
      expect(find.text('This IMEI is valid.'), findsOneWidget);
      attempt.value = 1;
      await screen.pass();
      expect(find.text(why), findsOneWidget);
      expect(find.text('This IMEI is valid.'), findsNothing);
      expect(felt, [refused]);
      attempt.value = 2;
      await screen.pass();
      expect(felt, hasLength(2));
    });
  });

  testScreen('a list of IMEIs counts its lines', (screen) async {
    final form = _Form(_field(OrderFieldType.imeiBulk));
    await screen.show(form.page);
    expect(find.text('One IMEI per line, up to 30. 0 so far.'), findsOneWidget);
    await screen.type(_box, '$_imei\n$_other\n\n4901');
    await screen.pass();
    expect(find.text('One IMEI per line, up to 30. 3 so far.'), findsOneWidget);
  });

  testScreen('a compact button is as wide as its words', (screen) async {
    await screen.show(
      partsPage([
        Row(
          children: [
            const Expanded(child: Text('Result')),
            SoftButton('Copy', compact: true, onTap: () {}),
          ],
        ),
        SoftButton('Edit', onTap: () {}),
      ]),
    );
    final compact = screen.tester.getSize(find.byType(SoftButton).first).width;
    expect(compact, screen.tester.getSize(find.text('Copy')).width + 2 * 14);
    expect(screen.tester.getSize(find.byType(SoftButton).last).width, designPhone.width - 2 * AppPage.side);
  });

  group('a choice', () {
    testScreen('opens its options, with "None" only where it may stay empty', (screen) async {
      final form = _Form(_field(OrderFieldType.select, options: ['Black', 'Gold'], required: false));
      await screen.show(form.page);
      await screen.tap(find.byType(ChoiceField));
      expect(find.byType(RadioRow), findsNWidgets(3));
      expect(screen.tester.widgetList<RadioRow>(find.byType(RadioRow)).map((row) => row.on), [true, false, false]);
      await screen.tap(find.text('Gold'));
      expect(form.sent, ['Gold']);
      await screen.tap(find.byType(ChoiceField));
      await screen.tap(find.text('None'));
      expect(form.sent, ['Gold', '']);

      final required = _Form(_field(OrderFieldType.select, options: ['Black', 'Gold']));
      await screen.show(required.page);
      await screen.tap(find.byType(ChoiceField));
      expect(find.text('None'), findsNothing);
      // Closed without a choice.
      await screen.tester.tapAt(const Offset(200, 60));
      await screen.pass(1000);
      expect(find.byType(RadioRow), findsNothing);
      expect(required.sent, isEmpty);
    });

    testScreen('comes into view when its form leads to it', (screen) async {
      final boxes = FormBoxes(const []);
      addTearDown(boxes.dispose);
      await screen.show(
        partsPage([
          const SizedBox(height: 1100),
          boxes.box(
            'color',
            OrderFieldBox(
              field: _field(OrderFieldType.select, options: ['Black', 'Gold']),
              value: '',
              focus: boxes.focusOf('color'),
              onChanged: (_) {},
            ),
          ),
          const SizedBox(height: 900),
        ]),
      );
      expect(screen.tester.getRect(find.byType(ChoiceField)).top, greaterThan(designPhone.height));
      boxes.leadTo('color');
      await screen.pass();
      expect(screen.tester.getRect(find.byType(ChoiceField)).bottom, lessThan(designPhone.height));
    });

    testScreen('tells nobody when its form is gone by then', (screen) async {
      final form = _Form(_field(OrderFieldType.select, options: ['Black', 'Gold']));
      final shown = ValueNotifier(true);
      await screen.show(changing(shown, (on) => on ? form.page : const SizedBox()));
      await screen.tap(find.byType(ChoiceField));
      shown.value = false;
      await screen.pass();
      await screen.tap(find.text('Gold'));
      expect(form.sent, isEmpty);
    });
  });

  group('the sheet of a choice', () {
    final many = [for (var i = 1; i <= 40; i++) (value: i, label: i == 40 ? 'Last model' : 'Model $i')];
    int? answer;
    setUp(() => answer = null);

    Future<void> open(LiveScreen screen, List<({int value, String label})> choices, {int? chosen}) async {
      await screen.show(
        openerPage((context) async {
          answer = await showChoiceSheet(context, title: 'Model', choices: choices, chosen: chosen);
        }),
      );
      await screen.tap(find.text('Open'));
      await screen.settle();
    }

    testScreen('a short one needs no search', (screen) async {
      await open(screen, many.take(8).toList(), chosen: 2);
      expect(find.byType(TextField), findsNothing);
      await screen.tap(find.text('Model 8'));
      expect(answer, 8);
    });

    testScreen('a long one is searched, from the top of its answers', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      await open(screen, many, chosen: 2);
      final list = find.byType(ListView);
      await screen.tester.drag(list, const Offset(0, -900));
      await screen.pass();
      expect(find.text('Model 1'), findsNothing);
      await screen.type(find.byType(TextField), 'model');
      expect(find.text('Model 1').hitTestable(), findsOneWidget);
      await screen.type(find.byType(TextField), 'tablet');
      expect(find.semantics.byLabel('Nothing found.'), isSemantics(isLiveRegion: true));
      await screen.type(find.byType(TextField), ' LAST ');
      expect(find.byType(RadioRow), findsOneWidget);
      await screen.tap(find.text('Last model'));
      await screen.pass();
      expect(answer, 40);
      semantics.dispose();
    });

    testScreen('a pull closes it without an answer', (screen) async {
      await open(screen, many);
      await screen.tester.fling(find.text('Model').first, const Offset(0, 400), 2000);
      await screen.pass(Motion.enter.inMilliseconds * 2);
      expect(find.byType(RadioRow), findsNothing);
      expect(answer, isNull);
    });

    for (final (name, count) in [('short', 4), ('long', 40)]) {
      screenPictures(
        'parts_choice_$name',
        prepare: (_) async {},
        page: () => openerPage(
          (context) => showChoiceSheet(context, title: 'Model', choices: many.take(count).toList(), chosen: 2),
        ),
        after: (screen) async {
          await screen.tap(find.text('Open'));
          await screen.settle();
        },
      );
    }
  });

  screenPictures(
    'parts_order_fields',
    prepare: (_) async {},
    page: () => partsPage([
      for (final (type, value, error) in [
        (OrderFieldType.imei, '', null),
        (OrderFieldType.imei, _imei, null),
        (OrderFieldType.imeiBulk, '$_imei\n$_other', null),
        (OrderFieldType.serial, 'C8PW2', null),
        (OrderFieldType.textarea, '', 'This is required.'),
      ])
        OrderFieldBox(
          field: OrderField(
            key: type.name,
            label: switch (type) {
              OrderFieldType.imei => 'IMEI',
              OrderFieldType.imeiBulk => 'IMEI list',
              OrderFieldType.serial => 'Serial number',
              _ => 'Message',
            },
            type: type,
            required: type != OrderFieldType.serial,
          ),
          value: value,
          error: error,
          onChanged: (_) {},
        ),
      OrderFieldBox(
        field: _field(OrderFieldType.select, options: ['Black', 'Gold']),
        value: 'Gold',
        onChanged: (_) {},
      ),
    ]),
    height: 1180,
  );
}
