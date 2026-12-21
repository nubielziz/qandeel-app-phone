import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/format/phone/phone_number.dart';

void main() {
  group('internationalDigits', () {
    test('reads + and 00 numbers, whatever separates the digits', () {
      expect(internationalDigits('+962 79 123-4567'), '962791234567');
      expect(internationalDigits('00962 (79) 1234567'), '962791234567');
      expect(internationalDigits('+'), '');
    });

    test('gives null for a local number and for nothing', () {
      expect(internationalDigits('0791234567'), isNull);
      expect(internationalDigits(''), isNull);
    });
  });

  group('phoneCountry', () {
    test('names the country of a calling code as soon as the code is typed', () {
      expect(phoneCountry('+962'), 'JO');
      expect(phoneCountry('+962 79 123 4567'), 'JO');
      expect(phoneCountry('0044 20 7946 0000'), 'GB');
      expect(phoneCountry('+20 12 10230575'), 'EG');
    });

    test('names none for a local number, an empty box, a lone + or a code no country has', () {
      for (final value in ['', '+', '0791234567', '791234567', '+0', '+9', '+999 1']) {
        expect(phoneCountry(value), isNull, reason: value);
      }
    });

    test('tells the countries of a shared code apart by the start of the number', () {
      expect(phoneCountry('+1 242 555 0100'), 'BS');
      expect(phoneCountry('+1 416 555 0100'), 'CA');
      expect(phoneCountry('+1 809 555 0100'), 'DO');
      expect(phoneCountry('+1 202 555 0100'), 'US');
      expect(phoneCountry('+7 701 000 0000'), 'KZ');
      expect(phoneCountry('+7 912 000 0000'), 'RU');
      expect(phoneCountry('+44 1481 000000'), 'GG');
      expect(phoneCountry('+44 20 7946 0000'), 'GB');
    });

    test('lets the hint decide only while the number cannot', () {
      expect(phoneCountry('+1', hint: 'CA'), 'CA');
      expect(phoneCountry('+1 20', hint: 'ca'), 'CA');
      // A full area code that is not Canada's is the main country's, whatever the hint.
      expect(phoneCountry('+1 202 555 0100', hint: 'CA'), 'US');
      expect(phoneCountry('+61 400 000 000', hint: 'CX'), 'CX');
      expect(phoneCountry('+61 400 000 000'), 'AU');
      // A hint that does not use the code is ignored.
      expect(phoneCountry('+962 79', hint: 'US'), 'JO');
      expect(phoneCountry('+7 912', hint: 'KZ'), 'RU');
    });

    test('reads digits typed on an Arabic keyboard', () {
      expect(phoneCountry('+\u0669\u0666\u0662 \u0667\u0669'), 'JO');
    });
  });

  test('dialLabel shows the code, with the area code of a country that has its own', () {
    expect(dialLabel('JO'), '+962');
    expect(dialLabel('jo'), '+962');
    expect(dialLabel('US'), '+1');
    expect(dialLabel('BS'), '+1 242');
    // A single leading digit is the start of a number, not an area code.
    expect(dialLabel('KZ'), '+7');
    expect(dialLabel('AQ'), isNull);
  });

  group('isOnlyDialCode', () {
    test('is true for nothing, a lone + and a calling code with no number', () {
      for (final value in ['', '  ', '+', '00', '+962', '+962 ', '+1', '+1 242 ']) {
        expect(isOnlyDialCode(value), isTrue, reason: value);
      }
    });

    test('is false as soon as a number follows, and for a local number', () {
      for (final value in ['+962 7', '+1 2', '0791234567', '7', '+999']) {
        expect(isOnlyDialCode(value), isFalse, reason: value);
      }
    });
  });

  group('withCountry', () {
    test('writes the code into an empty box', () {
      expect(withCountry('', 'JO'), '+962 ');
      expect(withCountry('+', 'jo'), '+962 ');
      expect(withCountry('', 'BS'), '+1 242 ');
      expect(withCountry('', 'KZ'), '+7 ');
    });

    test('replaces the calling code of a number and keeps the number', () {
      expect(withCountry('+1 202 555 0100', 'GB'), '+44 2025550100');
      expect(withCountry('00962 79 123 4567', 'EG'), '+20 791234567');
      expect(withCountry('+1 242 555 0100', 'JO'), '+962 5550100');
      expect(withCountry('+9', 'JO'), '+962 ');
    });

    test('does not write the area code twice', () {
      expect(withCountry('+1 242 555 0100', 'BS'), '+1 242 5550100');
      expect(withCountry('242 555 0100', 'BS'), '+1 242 5550100');
    });

    test('puts the code before a local number, dropping the leading 0 where numbers are dialled with one', () {
      expect(withCountry('079 123 4567', 'JO'), '+962 791234567');
      expect(withCountry('791234567', 'JO'), '+962 791234567');
      expect(withCountry('\u0660\u0667\u0669 123 4567', 'JO'), '+962 791234567');
      // Italy keeps its 0; the United States has no 0 to drop.
      expect(withCountry('06 1234 5678', 'IT'), '+39 0612345678');
      expect(withCountry('202 555 0100', 'US'), '+1 2025550100');
    });

    test('leaves the value alone for a country without a calling code', () {
      expect(withCountry('+962 79', 'AQ'), '+962 79');
    });

    test('gives a number the checks accept and whose country is the chosen one', () {
      final value = withCountry('0791234567', 'JO');
      expect(phoneCountry(value), 'JO');
      expect(checkPhone(value), isNull);
    });
  });

  group('typedPhone', () {
    test('lets a whole number replace a lone calling code the box already held', () {
      expect(typedPhone('+962 ', '+962 +962 79 123 4567'), '+962 79 123 4567');
      expect(typedPhone('+962 ', '+962 0044 20 7946 0000'), '0044 20 7946 0000');
      expect(typedPhone('+1 242 ', '+1 242 +1 242 555 0100'), '+1 242 555 0100');
    });

    test('keeps ordinary typing as it is', () {
      expect(typedPhone('+962 ', '+962 7'), '+962 7');
      expect(typedPhone('', '+962'), '+962');
      expect(typedPhone('+962 79', '+962 79 +1'), '+962 79 +1');
      expect(typedPhone('+962 ', '+96'), '+96');
    });
  });

  group('cleanPhone and isPhone', () {
    test('removes spaces, dashes, dots and brackets, and keeps the +', () {
      expect(cleanPhone(' +962 (79) 123-4567 '), '+962791234567');
      expect(cleanPhone('079.123.4567'), '0791234567');
    });

    test('turns Arabic-Indic and Persian digits into Latin ones', () {
      expect(cleanPhone('+\u0669\u0666\u0662\u0667\u0669\u0661\u0662\u0663\u0664\u0665\u0666\u0667'), '+962791234567');
      expect(cleanPhone('\u06f0\u06f7\u06f9\u06f1\u06f2\u06f3\u06f4\u06f5\u06f6\u06f7'), '0791234567');
      expect(cleanPhone(' +\u0669\u0666\u0662 (79) \u0661\u0662\u0663-\u0664\u0665\u0666\u0667 '), '+962791234567');
    });

    test('drops the invisible direction marks a pasted number carries', () {
      expect(cleanPhone('\u200e+962 79 123 4567\u200f'), '+962791234567');
      expect(cleanPhone('\u202a+962791234567\u202c'), '+962791234567');
      expect(cleanPhone('\u2066079 123 4567\u2069'), '0791234567');
      expect(isPhone('\u200e+962 79 123 4567'), isTrue);
    });

    test('accepts 7 to 15 digits, with or without the +', () {
      for (final value in ['1234567', '+1234567', '123456789012345', '+12 025 550 100']) {
        expect(isPhone(value), isTrue, reason: value);
      }
    });

    test('refuses other lengths, letters, a + that is not first and an empty value', () {
      for (final value in [
        '123456',
        '1234567890123456',
        '+1234567890123456',
        '12345ab67',
        '123+4567890',
        '++1234567',
        '',
        '   ',
      ]) {
        expect(isPhone(value), isFalse, reason: value);
      }
    });
  });

  group('phoneForCountry', () {
    test('writes the calling code into a box that holds no number yet', () {
      expect(phoneForCountry('', 'JO'), '+962 ');
      expect(phoneForCountry('  ', 'US'), '+1 ');
      expect(phoneForCountry('+', 'JO'), '+962 ');
    });

    test('replaces a calling code that no number follows', () {
      expect(phoneForCountry('+962 ', 'GB'), '+44 ');
      expect(phoneForCountry('+1 242 ', 'JO'), '+962 ');
    });

    test('never touches a number, whatever its calling code', () {
      expect(phoneForCountry('+962 79 123 4567', 'US'), isNull);
      expect(phoneForCountry('0791234567', 'JO'), isNull);
      expect(phoneForCountry('+962 7', 'US'), isNull);
    });

    test('gives null when there is nothing to change', () {
      expect(phoneForCountry('+962 ', 'JO'), isNull);
      // A country without a calling code writes nothing.
      expect(phoneForCountry('', 'AQ'), isNull);
    });

    test('gives a value that still counts as a missing number', () {
      final value = phoneForCountry('', 'JO')!;
      expect(checkPhone(value)?.code, 'required');
      expect(cleanPhone(value), '+962');
    });
  });

  group('checkPhone', () {
    test('accepts a number of the right shape', () {
      expect(checkPhone('+962 79 123 4567'), isNull);
      expect(checkPhone('0791234567'), isNull);
    });

    test('asks for a number when there is none, or only a calling code', () {
      for (final phone in ['', '  ', '+', '+962', '+962 ', '+1 242 ']) {
        expect(checkPhone(phone)?.code, 'required', reason: phone);
      }
    });

    test('refuses a number of the wrong shape', () {
      // One digit after the code makes it a number, not a missing one.
      for (final phone in ['12345', 'call me', '+962 7']) {
        expect(checkPhone(phone)?.code, 'phone_shape', reason: phone);
      }
    });
  });
}
