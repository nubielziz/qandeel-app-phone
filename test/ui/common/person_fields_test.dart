import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/country_sheet.dart';
import 'package:imei_hub/app/ui/common/person_fields.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/search_box.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/format/phone/country_search.dart';
import 'package:material_ui/material_ui.dart';

import '../support/live.dart';
import '../support/pump.dart';
import 'helpers.dart';

/// The countries of the design's board.
final _shop = [
  for (final country in countries)
    if ('DZ BH EG DE IQ JO KW LB LY MA OM PS QA SA TR AE GB US'.split(' ').contains(country.code)) country,
];

final _box = find.byType(EditableText);

/// A phone field on a form that keeps what it gets, as a controller does.
final class _Form {
  _Form(String phone, {String? country}) : phone = ValueNotifier(phone), country = ValueNotifier(country);

  final ValueNotifier<String> phone;
  final ValueNotifier<String?> country;
  final List<String> sent = [];

  Widget get page => partsPage([
    changing(
      country,
      (country) => changing(
        phone,
        (value) => PhoneField(
          value: value,
          country: country,
          onChanged: (value) {
            sent.add(value);
            phone.value = value;
          },
        ),
      ),
    ),
  ]);
}

void main() {
  setUpAll(loadAppFont);

  group('the phone field', () {
    /// What stands in the box and at its start.
    void expectShown(WidgetTester tester, {required String? country, String? code, required String number}) {
      expect(tester.widget<Flag>(find.byType(Flag)).country, country);
      expect(tester.widget<EditableText>(_box).controller.text, number);
      final start = find.ancestor(of: find.byType(Flag), matching: find.byType(Pressable));
      final texts = tester.widgetList<Text>(find.descendant(of: start, matching: find.byType(Text)));
      expect(texts.map((text) => text.data), [?code]);
    }

    Future<void> choose(LiveScreen screen, String search, String name) async {
      await screen.tap(find.byType(Flag));
      await screen.type(find.widgetWithText(SearchBox, 'Search countries'), search);
      await screen.tap(find.text(name));
      await screen.pass();
    }

    testScreen('keeps the calling code out of what is typed, and gives the whole number', (screen) async {
      final form = _Form('+962 ');
      await screen.show(form.page);
      expectShown(screen.tester, country: 'JO', code: '+962', number: '');
      expect(find.text('7 9000 0000'), findsOneWidget, reason: 'the hint of the country');

      await screen.type(_box, '7 9123 4567');
      expect(form.sent.single, '+962 791234567');
      expectShown(screen.tester, country: 'JO', code: '+962', number: '7 9123 4567');

      // A local number is typed with its 0 and sent without it.
      await screen.type(_box, '0791234567');
      expect(form.sent.last, '+962 791234567');
      expectShown(screen.tester, country: 'JO', code: '+962', number: '0791234567');
    });

    testScreen('a pasted whole number brings its own country', (screen) async {
      final form = _Form('+962 7 9000 0000');
      await screen.show(form.page);
      for (final (pasted, country, code, number) in [
        ('+20 100 123 4567', 'EG', '+20', '100 123 4567'),
        ('00966 50 123 4567', 'SA', '+966', '50 123 4567'),
        ('+44 (0) 7700-900123', 'GB', '+44', '(0) 7700-900123'),
        ('+1-242-555-0100', 'BS', '+1 242', '555-0100'),
        ('(+962) 79 000 0000', 'JO', '+962', '79 000 0000'),
        // From an Arabic keyboard.
        ('+٩٦٢ ٧٩٠٠٠٠٠٠٠', 'JO', '+962', '٧٩٠٠٠٠٠٠٠'),
        ('٠٠٢٠١٠٠١٢٣٤٥٦٧', 'EG', '+20', '١٠٠١٢٣٤٥٦٧'),
      ]) {
        await screen.type(_box, pasted);
        expect(form.sent.last, pasted);
        expectShown(screen.tester, country: country, code: code, number: number);
      }
    });

    testScreen('takes only what a number is made of', (screen) async {
      final form = _Form('');
      await screen.show(form.page);
      await screen.type(_box, '\u202A+962 7 9000 0000\u202C call me');
      expect(form.sent.last.trim(), '+962 7 9000 0000');
    });

    testScreen('a calling code can be typed digit by digit', (screen) async {
      final form = _Form('');
      await screen.show(form.page);
      expectShown(screen.tester, country: null, number: '');
      expect(find.text('+962 7 9000 0000'), findsOneWidget, reason: 'the hint shows how');
      for (final typed in ['+', '+9', '+96']) {
        await screen.type(_box, typed);
        expect(tester(screen).controller.text, typed);
      }
      await screen.type(_box, '+962');
      expectShown(screen.tester, country: 'JO', code: '+962', number: '');
      expect(form.sent, ['+', '+9', '+96', '+962']);
    });

    testScreen('a local number without a country stays as it is until one is chosen', (screen) async {
      final form = _Form('');
      await screen.show(form.page);
      await screen.type(_box, '0791234567');
      expect(form.sent.last, '0791234567');
      expectShown(screen.tester, country: null, number: '0791234567');

      await choose(screen, 'jord', 'Jordan');
      expect(form.sent.last, '+962 791234567');
      expectShown(screen.tester, country: 'JO', code: '+962', number: '791234567');
    });

    testScreen('another country keeps the digits, and the number has the focus', (screen) async {
      final form = _Form('+962 7 9123 4567');
      await screen.show(form.page);
      await choose(screen, '+20', 'Egypt');
      expect(form.sent.single, '+20 791234567');
      expectShown(screen.tester, country: 'EG', code: '+20', number: '791234567');
      expect(tester(screen).focusNode.hasFocus, isTrue);
      expect(tester(screen).controller.selection, const TextSelection.collapsed(offset: 9));

      // Closed without a choice, nothing changes.
      await screen.tap(find.byType(Flag));
      await screen.tap(find.bySemanticsLabel('Close').last);
      await screen.pass();
      expect(form.sent, hasLength(1));
    });

    testScreen('behind a shared code the digits tell the country, and stay in the box', (screen) async {
      final form = _Form('+1 ');
      await screen.show(form.page);
      for (final (typed, country) in [
        ('2', 'US'),
        ('24', 'US'),
        ('242', 'BS'),
        ('24', 'US'),
        ('416', 'CA'),
        ('4165550100', 'CA'),
        ('2125550100', 'US'),
      ]) {
        await screen.type(_box, typed);
        expectShown(screen.tester, country: country, code: '+1', number: typed);
        expect(form.sent.last, '+1 $typed');
      }
    });

    testScreen('a country chosen behind a shared code stays until the digits say another one', (screen) async {
      final form = _Form('+1 ');
      await screen.show(form.page);
      await choose(screen, 'canada', 'Canada');
      expectShown(screen.tester, country: 'CA', code: '+1', number: '');
      await screen.type(_box, '4');
      expectShown(screen.tester, country: 'CA', code: '+1', number: '4');
      await screen.type(_box, '416');
      expectShown(screen.tester, country: 'CA', code: '+1', number: '416');
      await screen.type(_box, '212');
      expectShown(screen.tester, country: 'US', code: '+1', number: '212');
    });

    testScreen('the country of the form decides at the start', (screen) async {
      final form = _Form('+44 ', country: 'JE');
      await screen.show(form.page);
      expectShown(screen.tester, country: 'JE', code: '+44 1534', number: '');
    });

    testScreen('follows the form from one country to another', (screen) async {
      final form = _Form('+20 ', country: 'EG');
      await screen.show(form.page);
      // Two values of the form change at once: `phoneForCountry` writes the new code.
      form
        ..country.value = 'CA'
        ..phone.value = '+1 ';
      await screen.pass();
      expectShown(screen.tester, country: 'CA', code: '+1', number: '');
      // The same code: only the flag is another one.
      form.country.value = 'US';
      await screen.pass();
      expectShown(screen.tester, country: 'US', code: '+1', number: '');
      // A number that is there already does not follow.
      await screen.type(_box, '4165550100');
      form.country.value = 'JO';
      await screen.pass();
      expectShown(screen.tester, country: 'CA', code: '+1', number: '4165550100');
      expect(form.sent, ['+1 4165550100']);
    });

    testScreen('deleting everything keeps the country and leaves no number', (screen) async {
      final form = _Form('+962 7 9123 4567');
      await screen.show(form.page);
      await screen.type(_box, '');
      expect(form.sent.single, '+962 ');
      expectShown(screen.tester, country: 'JO', code: '+962', number: '');
    });

    testScreen('a value from outside is shown, also one that was typed before', (screen) async {
      final form = _Form('+962 7 9123 4567');
      await screen.show(form.page);
      await screen.type(_box, '78');
      // The person takes the changes back.
      form.phone.value = '+962 7 9123 4567';
      await screen.pass();
      expectShown(screen.tester, country: 'JO', code: '+962', number: '7 9123 4567');
      form.phone.value = '+962 78';
      await screen.pass();
      expectShown(screen.tester, country: 'JO', code: '+962', number: '78');
      form.phone.value = '';
      await screen.pass();
      expectShown(screen.tester, country: null, number: '');
      expect(form.sent, ['+962 78'], reason: 'what comes from outside is not sent back');
    });

    testScreen('a value from outside forgets the country that was picked', (screen) async {
      final form = _Form('+1 ');
      await screen.show(form.page);
      await choose(screen, 'canada', 'Canada');
      await screen.type(_box, '4');
      expectShown(screen.tester, country: 'CA', code: '+1', number: '4');
      // The person takes the changes back.
      form.phone.value = '+1 ';
      await screen.pass();
      expectShown(screen.tester, country: 'US', code: '+1', number: '');

      await choose(screen, 'jord', 'Jordan');
      form.phone.value = '';
      await screen.pass();
      expectShown(screen.tester, country: null, number: '');
      await screen.type(_box, '0791234567');
      expect(form.sent.last, '0791234567', reason: 'no calling code is left from before');
    });

    testScreen('typing in the middle leaves the cursor where it is', (screen) async {
      final form = _Form('+962 7 9123 4567');
      await screen.show(form.page);
      await screen.tester.showKeyboard(_box);
      screen.tester.testTextInput.updateEditingValue(
        const TextEditingValue(text: '7 99123 4567', selection: TextSelection.collapsed(offset: 3)),
      );
      await screen.pass();
      expect(tester(screen).controller.value.selection.baseOffset, 3);
      expect(tester(screen).controller.text, '7 99123 4567');
      expect(form.sent.last, '+962 7991234567');
    });

    testScreen('one that cannot be changed opens nothing', (screen) async {
      await screen.show(partsPage([PhoneField(value: '+962 7', enabled: false, onChanged: (_) => fail('changed'))]));
      await screen.tap(find.byType(Flag));
      expect(find.byType(CountryList), findsNothing);
    });

    testScreen('is one field and one button for a screen reader', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      await screen.show(partsPage([PhoneField(value: '+1 242 5550100', error: 'Wrong.', onChanged: (_) {})]));
      expect(spoken(screen.tester), ['Calling code +1 242, Bahamas', 'Phone number, Wrong.: 5550100', 'Wrong.']);
      semantics.dispose();
    });
  });

  group('the country field', () {
    testScreen('says what is chosen, and nothing opens while the list is on its way', (screen) async {
      final offered = ValueNotifier<List<Country>?>(null);
      final chosen = ValueNotifier('');
      await screen.show(
        partsPage([
          changing(
            offered,
            (list) => changing(
              chosen,
              (country) => CountryField(country: country, offered: list, onChanged: (code) => chosen.value = code),
            ),
          ),
        ]),
      );
      expect(find.text('Select your country'), findsOneWidget);
      await screen.tap(find.text('Select your country'));
      expect(find.byType(CountryList), findsNothing);

      offered.value = _shop;
      await screen.pass();
      await screen.tap(find.text('Select your country'));
      await screen.pass();
      expect(find.text('+962'), findsNothing, reason: 'a country of the shop has no calling code beside it');
      await screen.tap(find.text('Kuwait'));
      await screen.pass();
      expect(chosen.value, 'KW');
      expect(find.byType(CountryList), findsNothing);
      expect(find.text('Kuwait'), findsOneWidget);
    });

    testScreen('tells nobody when its form is gone by then', (screen) async {
      final sent = <String>[];
      final shown = ValueNotifier(true);
      await screen.show(
        partsPage([
          changing(
            shown,
            (on) => on ? CountryField(country: '', offered: _shop, onChanged: sent.add) : const SizedBox(),
          ),
        ]),
      );
      await screen.tap(find.byType(CountryField));
      shown.value = false;
      await screen.pass();
      await screen.tap(find.text('Kuwait'));
      await screen.pass();
      expect(find.byType(CountryList), findsNothing);
      expect(sent, isEmpty);
    });
  });

  group('the country sheet', () {
    Future<void> open(LiveScreen screen, List<Country> list, {String? chosen, void Function(String?)? then}) async {
      await screen.show(
        openerPage((context) async {
          final answer = await showCountrySheet(context, countries: list, chosen: chosen);
          then?.call(answer);
        }),
      );
      await screen.tap(find.text('Open'));
      await screen.settle();
    }

    ScrollPosition position(LiveScreen screen) => screen.tester
        .state<ScrollableState>(find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)))
        .position;

    testScreen('opens at the chosen country, a few rows above it', (screen) async {
      await open(screen, dialCountries, chosen: 'JO');
      final list = screen.tester.getRect(find.byType(ListView));
      final row = screen.tester.getRect(find.text('Jordan'));
      expect(row.top - list.top, inInclusiveRange(3 * 56, 4 * 56));
    });

    testScreen('opens without an empty end at the last ones', (screen) async {
      await screen.show(openerPage((context) => showCountrySheet(context, countries: _shop, chosen: 'US')));
      await screen.tester.tap(find.text('Open'));
      await screen.tester.pump();
      await screen.tester.pump();
      expect(position(screen).pixels, position(screen).maxScrollExtent, reason: 'from its first frame');
      await screen.pass();
      expect(find.text('United States'), findsOneWidget);
      expect(find.text('Algeria').hitTestable(), findsNothing);
    });

    testScreen('a list that fits stands at its top', (screen) async {
      await open(screen, _shop.take(6).toList(), chosen: _shop[5].code);
      expect(position(screen).pixels, 0);
      expect(find.text('Algeria'), findsOneWidget);
    });

    testScreen('finds a country by its name, its code and its calling code, the best one first', (screen) async {
      String? answer;
      await open(screen, dialCountries, chosen: 'JO', then: (code) => answer = code);
      final search = find.byType(TextField);
      String first() => screen.tester.widget<Flag>(find.byType(Flag).first).country!;

      await screen.type(search, 'türk');
      expect(first(), 'TR');
      await screen.type(search, 'ae');
      expect(first(), 'AE');
      await screen.type(search, '+1');
      expect(first(), 'US');
      expect(position(screen).pixels, 0);
      await screen.type(search, '962');
      expect(find.byType(Flag), findsOneWidget);

      await screen.type(search, 'xyz');
      expect(find.text('No country found.'), findsOneWidget);
      await screen.type(search, 'united');
      expect(position(screen).pixels, 0, reason: 'the answers stand at the top again');
      expect(find.text('United Arab Emirates').hitTestable(), findsOneWidget);

      await screen.tap(find.bySemanticsLabel('Clear'));
      expect(find.text('Jordan').hitTestable(), findsOneWidget, reason: 'the whole list is back at the chosen one');

      await screen.type(search, 'kuw');
      await screen.tap(find.text('Kuwait'));
      await screen.pass();
      expect(answer, 'KW');
    });

    testScreen('answers nothing when it is closed', (screen) async {
      var answered = false;
      await open(
        screen,
        _shop,
        chosen: 'JO',
        then: (code) {
          expect(code, isNull);
          answered = true;
        },
      );
      await screen.tap(find.bySemanticsLabel('Close').last);
      await screen.pass();
      expect(answered, isTrue);
    });

    testScreen('reads the name, the code and which one is chosen', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      await open(screen, dialCountries, chosen: 'JO');
      await screen.type(find.byType(TextField), 'jor');
      expect(spoken(screen.tester), [
        'Country / Region',
        'Close',
        'Search countries: jor',
        'Clear',
        'Jordan, +962',
        'Close',
      ]);
      expect(
        find.semantics.byLabel(RegExp('^Jordan')),
        isSemantics(isButton: true, hasSelectedState: true, isSelected: true, hasTapAction: true),
      );
      semantics.dispose();
    });
  });

  Future<void> openSheet(LiveScreen screen) async {
    await screen.tap(find.text('Open'));
    await screen.settle();
  }

  screenPictures(
    'parts_country',
    prepare: (_) async {},
    page: () => openerPage((context) => showCountrySheet(context, countries: _shop, chosen: 'JO')),
    after: openSheet,
  );

  screenPictures(
    'parts_calling_codes',
    prepare: (_) async {},
    page: () => openerPage((context) => showCountrySheet(context, countries: dialCountries, chosen: 'BA')),
    after: openSheet,
  );

  screenPictures(
    'parts_country_none',
    prepare: (_) async {},
    page: () => openerPage((context) => showCountrySheet(context, countries: _shop, chosen: 'JO')),
    after: (screen) async {
      await openSheet(screen);
      await screen.type(find.byType(TextField), 'atlantis');
    },
  );

  screenPictures(
    'parts_country_field',
    prepare: (_) async {},
    page: () => partsPage([
      CountryField(country: '', offered: _shop, onChanged: (_) {}),
      CountryField(country: 'JO', offered: _shop, note: 'Your country decides the tax.', onChanged: (_) {}),
      CountryField(country: '', offered: _shop, error: 'Choose your country from the list.', onChanged: (_) {}),
    ]),
  );

  screenPictures(
    'parts_phone',
    prepare: (_) async {},
    page: () => partsPage([
      PhoneField(value: '', onChanged: (_) {}),
      PhoneField(value: '+962 7 9000 0000', onChanged: (_) {}),
      PhoneField(value: '+1 242 555 0100', onChanged: (_) {}),
      PhoneField(value: '+962 7', error: 'Enter a phone number with 7 to 15 digits.', onChanged: (_) {}),
      PhoneField(value: '+962 7 9000 0000', enabled: false, onChanged: (_) {}),
    ]),
  );
}

EditableText tester(LiveScreen screen) => screen.tester.widget<EditableText>(_box);
