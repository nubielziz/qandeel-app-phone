import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/code_boxes.dart';
import 'package:imei_hub/app/ui/parts/keypad.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/search_box.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:material_ui/material_ui.dart';

import '../support/live.dart';
import '../support/pump.dart';
import 'helpers.dart';

const _refusal = ApiFailure(status: 409, code: 'CONFLICT', requestId: '7f3a-19c2');

/// The boxes of a code with the digits under them, as the page of the second step has them.
class _Code extends StatefulWidget {
  const _Code({this.code = '', this.error});

  final String code;
  final String? error;

  @override
  State<_Code> createState() => _CodeState();
}

class _CodeState extends State<_Code> {
  late String code = widget.code;
  late String? error = widget.error;
  int attempt = 0;

  void refuse(String sentence) => setState(() {
    error = sentence;
    attempt++;
  });

  @override
  Widget build(BuildContext context) => partsPage([
    CodeBoxes(code: code, error: error, attempt: attempt, onPaste: (pasted) => setState(() => code = pasted)),
    Keypad(
      onDigit: (digit) => setState(() => code = CodeBoxes.typed(code, digit)),
      onDelete: () => setState(() => code = CodeBoxes.deleted(code)),
    ),
  ]);
}

void main() {
  setUpAll(loadAppFont);

  group('a refusal', () {
    late ValueNotifier<Failure?> failure;
    setUp(() => failure = ValueNotifier(null));
    Widget page() => partsPage([
      changing(failure, (failure) => Refusal.of(failure, padding: const EdgeInsets.only(bottom: 12))),
      const Text('below'),
    ]);

    testScreen('opens over the button, is felt once and stays until the next try', (screen) async {
      final felt = recordHaptics(screen.tester);
      await screen.show(page());
      final closed = screen.tester.getTopLeft(find.text('below')).dy;
      failure.value = _refusal;
      await screen.pass();
      expect(felt, [refused]);
      expect(find.text('Reference: 7f3a-19c2'), findsOneWidget);
      expect(screen.tester.getTopLeft(find.text('below')).dy, greaterThan(closed + 40));

      // The same one again, as when the page is built for another reason.
      failure.value = const ApiFailure(status: 409, code: 'CONFLICT', requestId: '7f3a-19c2');
      await screen.pass(20000);
      expect(felt, hasLength(1));
      expect(find.textContaining('Reference'), findsOneWidget);

      failure.value = null;
      await screen.pass();
      expect(find.textContaining('Reference'), findsNothing);
      expect(screen.tester.getTopLeft(find.text('below')).dy, closed);

      failure.value = const NetworkFailure();
      await screen.pass();
      expect(felt, hasLength(2));
      expect(find.textContaining('Reference'), findsNothing);
      // Another reason is news, also without a moment of silence between them.
      failure.value = _refusal;
      await screen.pass();
      expect(felt, hasLength(3));
    });

    testScreen('is silent when the page opens with it', (screen) async {
      final felt = recordHaptics(screen.tester);
      failure.value = _refusal;
      await screen.show(page());
      expect(felt, isEmpty);
    });

    testScreen('is read out by itself, with its button apart', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      await screen.show(
        partsPage([
          Refusal(
            'Your balance is too low.',
            reference: 'Reference: 1',
            action: LinkButton('Add funds', onTap: () {}),
          ),
        ]),
      );
      expect(spoken(screen.tester), ['Your balance is too low., Reference: 1', 'Add funds']);
      expect(find.semantics.byLabel(RegExp('^Your balance')), isSemantics(isLiveRegion: true));
      semantics.dispose();
    });
  });

  group('the boxes of a code', () {
    testScreen('take six digits and give the last one back', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      await screen.show(const _Code());
      String said() => spoken(screen.tester).first;
      expect(said(), '6-digit code, empty');
      for (final digit in '4829137'.split('')) {
        await screen.tap(find.descendant(of: find.byType(Keypad), matching: find.text(digit)));
      }
      expect(said(), '6-digit code, 4 8 2 9 1 3', reason: 'a full code takes no seventh digit');
      await screen.tap(find.bySemanticsLabel('Delete'));
      expect(said(), '6-digit code, 4 8 2 9 1');
      expect(find.semantics.byLabel(RegExp('^6-digit code')), isSemantics(isLiveRegion: true));
      semantics.dispose();
    });

    test('a digit that is deleted from nothing changes nothing', () => expect(CodeBoxes.deleted(''), ''));

    test('find the code in a copied text', () {
      for (final (text, code) in [
        ('482913', '482913'),
        (' 482 913\n', '482913'),
        ('Your IMEI-HUB code is 482-913. It is valid for 30 seconds.', '482913'),
        ('٤٨٢٩١٣', '482913'),
        ('IMEI 356938035643809', null),
        ('4829', null),
        ('4829131', null),
        ('', null),
      ]) {
        expect(CodeBoxes.codeIn(text), code, reason: text);
      }
    });

    testScreen('take a pasted code, and say when there is none', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      await screen.show(const _Code());
      const nothing = 'There is no 6-digit code to paste.';
      fillClipboard(screen.tester, null);
      await screen.tap(find.text('Paste the code'));
      expect(find.text(nothing), findsOneWidget);
      fillClipboard(screen.tester, 'Code: 482 913');
      await screen.tap(find.text('Paste the code'));
      await screen.pass();
      expect(find.text(nothing), findsNothing);
      expect(spoken(screen.tester).first, '6-digit code, 4 8 2 9 1 3');
      semantics.dispose();
    });

    testScreen('a wrong code shakes them for every try and is told', (screen) async {
      final felt = recordHaptics(screen.tester);
      await screen.show(const _Code(code: '482913'));
      final state = screen.tester.state<_CodeState>(find.byType(_Code));
      state.refuse('That code is not correct.');
      await screen.pass();
      expect(find.text('That code is not correct.'), findsOneWidget);
      expect(felt, [refused]);
      state.refuse('That code is not correct.');
      await screen.pass();
      expect(felt, hasLength(2));
    });
  });

  group('the search of a list', () {
    testScreen('has one name, and an x that empties it and keeps the keyboard', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      final text = TextEditingController();
      addTearDown(text.dispose);
      final searches = <String>[];
      await screen.show(partsPage([SearchBox(controller: text, hint: 'Search countries', onChanged: searches.add)]));
      expect(spoken(screen.tester), ['Search countries']);
      await screen.tester.showKeyboard(find.byType(TextField));
      await screen.type(find.byType(TextField), 'jo');
      expect(spoken(screen.tester), ['Search countries: jo', 'Clear']);
      await screen.tap(find.bySemanticsLabel('Clear'));
      expect(text.text, '');
      expect(searches, ['jo', '']);
      expect(screen.tester.testTextInput.isVisible, isTrue);
      expect(find.bySemanticsLabel('Clear'), findsNothing);
      semantics.dispose();
    });
  });

  group('a notice with an action', () {
    late int opened;
    setUp(() => opened = 0);
    Future<void> show(LiveScreen screen) async {
      await screen.show(
        openerPage((context) {
          NoticeHost.of(context).done('File saved', action: (label: 'Open', onTap: () => opened++));
        }),
      );
      await screen.tester.tap(find.byType(GestureDetector).first);
      await screen.pass(300);
      expect(find.text('File saved'), findsOneWidget);
    }

    testScreen('stays twice as long, and leaves by itself', (screen) async {
      await show(screen);
      await screen.pass(5000);
      expect(find.text('File saved'), findsOneWidget);
      await screen.pass(4000);
      expect(find.text('File saved'), findsNothing);
      expect(opened, 0);
    });

    testScreen('stays for a person who listens until it is used or dismissed', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      screen.tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        accessibleNavigation: true,
      );
      await show(screen);
      await screen.pass(60000);
      expect(find.text('File saved'), findsOneWidget);
      screen.tester.semantics.dismiss(find.semantics.byLabel('File saved'));
      await screen.pass();
      expect(find.text('File saved'), findsNothing);

      await show(screen);
      await screen.tap(find.text('Open').last);
      expect(find.text('File saved'), findsNothing);
      expect(opened, 1);
      semantics.dispose();
    });

    testScreen('leaves early when its reason is gone, also for a person who listens', (screen) async {
      screen.tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        accessibleNavigation: true,
      );
      late VoidCallback leave;
      await screen.show(
        openerPage((context) => leave = NoticeHost.of(context).done('New', action: (label: 'View', onTap: () {}))),
      );
      await screen.tester.tap(find.byType(GestureDetector).first);
      await screen.pass(10000);
      expect(find.text('New'), findsOneWidget);
      leave();
      await screen.pass();
      expect(find.text('New'), findsNothing);
    });

    testScreen('does it once and goes', (screen) async {
      await show(screen);
      final button = screen.tester.getCenter(find.text('Open').last);
      await screen.tester.tapAt(button);
      await screen.tester.pump(const Duration(milliseconds: 60));
      await screen.tester.tapAt(button);
      await screen.pass();
      expect(opened, 1);
      expect(find.text('File saved'), findsNothing);
    });

    testScreen('is read out, and its button is a stop of its own', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      await show(screen);
      expect(spoken(screen.tester).reversed.take(2), ['Open', 'File saved']);
      expect(find.semantics.byLabel('File saved'), isSemantics(isLiveRegion: true));
      semantics.dispose();
    });
  });

  screenPictures(
    'parts_code',
    prepare: (_) async {},
    page: () => const _Code(code: '482'),
  );
  screenPictures(
    'parts_code_wrong',
    prepare: (_) async {},
    page: () => const _Code(code: '482913', error: 'That code is not correct. Try the newest code.'),
  );
  screenPictures(
    'parts_form',
    prepare: (_) async {},
    page: () => partsPage([
      Refusal.of(_refusal),
      Refusal('Your balance is too low.', action: LinkButton('Add funds', onTap: () {})),
      SearchBox(controller: TextEditingController(), hint: 'Search countries', onChanged: (_) {}),
      SearchBox(
        controller: TextEditingController(text: 'jordan'),
        hint: 'Search countries',
        onChanged: (_) {},
      ),
    ]),
  );
  screenPictures(
    'parts_notices',
    prepare: (_) async {},
    page: () => partsPage([
      const Notice('Profile updated'),
      const Notice('The file could not be saved. Check the free space and try again.', icon: LucideIcons.triangleAlert),
      Notice('File saved', action: (label: 'Open', onTap: () {})),
      Notice(
        'IMEI-HUB may not use the camera.',
        icon: LucideIcons.triangleAlert,
        action: (label: 'Settings', onTap: () {}),
      ),
    ]),
  );
}
