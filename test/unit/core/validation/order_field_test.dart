import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/core/validation/order_field.dart';

const _imeiA = '490154203237518';
const _imeiB = '356938035643809';
const _imeiC = '352099001761481';

/// A valid IMEI for any number: 14 digits and their Luhn check digit.
String _imeiNumber(int n) {
  final body = '${10000000000000 + n}';
  var sum = 0;
  for (var i = 0; i < 14; i++) {
    var digit = int.parse(body[i]);
    if (i.isOdd) digit *= 2;
    sum += digit > 9 ? digit - 9 : digit;
  }
  return '$body${(10 - sum % 10) % 10}';
}

OrderField _field(
  OrderFieldType type, {
  String key = 'k',
  bool required = true,
  List<String> options = const [],
  String? pattern,
}) => OrderField(key: key, label: 'K', type: type, required: required, options: options, pattern: pattern);

typedef _Sample = ({List<(String typed, String stored)> good, List<String> bad});

/// What each checked type accepts and refuses, with the stored form of a good value.
final Map<OrderFieldType, _Sample> _samples = {
  OrderFieldType.imeisv: (
    good: [('3569380356438091', '3569380356438091'), (' 35 69380-35643 8091 ', '3569380356438091')],
    bad: ['356938035643809', '35693803564380911', '356938035643809A', '3569-3803-5643-80'],
  ),
  OrderFieldType.serial: (
    good: [('F2LXK1ABCD', 'F2LXK1ABCD'), (' f2lxk 1abcd ', 'F2LXK1ABCD'), ('ABCDE', 'ABCDE'), ('A' * 30, 'A' * 30)],
    bad: ['ABCD', 'A' * 31, 'F2LXK-1ABCD', 'F2LXK_1ABCD', 'SERIAL#1'],
  ),
  OrderFieldType.iccid: (
    good: [
      ('8901260123456789012', '8901260123456789012'),
      ('8901 2601-2345 6789 012', '8901260123456789012'),
      ('89${'1' * 16}', '89${'1' * 16}'),
      ('89${'1' * 20}', '89${'1' * 20}'),
    ],
    bad: ['89${'1' * 15}', '89${'1' * 21}', '9001260123456789012', '890126012345678901A'],
  ),
  OrderFieldType.eid: (
    good: [
      ('89049032000001000000012345678901', '89049032000001000000012345678901'),
      ('8904 9032-0000 0100 0000 0123 4567 8901', '89049032000001000000012345678901'),
    ],
    bad: ['8904903200000100000001234567890', '890490320000010000000123456789012', '8904903200000100000001234567890A'],
  ),
  OrderFieldType.meid: (
    good: [
      ('A1000012345678', 'A1000012345678'),
      ('a10000 12345678f', 'A1000012345678F'),
      ('a1-000012345678', 'A1000012345678'),
      ('123456789012345678', '123456789012345678'),
    ],
    bad: ['A10000123456', 'A1000012345678FF', 'G1000012345678', '12345678901234567', '1234567890123456789'],
  ),
  OrderFieldType.ecid: (
    good: [
      ('0x1A2B3C4D', '0x1A2B3C4D'),
      ('0X1a2b3c4d5e6f7a8b', '0x1A2B3C4D5E6F7A8B'),
      ('1a2b3c4d', '1A2B3C4D'),
      (' 1A2B 3C4D ', '1A2B3C4D'),
      ('12345678901234567890', '12345678901234567890'),
    ],
    bad: ['1A2B3C4', '0x1A2B3C4', '1A2B3C4D5E6F7A8B9', '0x1A2B3C4D5E6F7A8B9', '123456789012345678901', '0xZZZZZZZZ'],
  ),
  OrderFieldType.macAddress: (
    good: [
      ('aabbccddeeff', 'AA:BB:CC:DD:EE:FF'),
      ('AA:BB:CC:DD:EE:FF', 'AA:BB:CC:DD:EE:FF'),
      ('aa-bb-cc-dd-ee-ff', 'AA:BB:CC:DD:EE:FF'),
      ('aabb.ccdd.eeff', 'AA:BB:CC:DD:EE:FF'),
    ],
    bad: [
      'AA:BB:CC:DD:EE',
      'AA:BB:CC:DD:EE:FF:00',
      'AA:BB-CC:DD-EE:FF',
      'aabbccddeef',
      'GG:BB:CC:DD:EE:FF',
      'aabb-ccdd-eeff',
    ],
  ),
  OrderFieldType.miLockCode: (
    good: [('Ab12-Cd34', 'Ab12-Cd34'), ('  abc123  ', 'abc123'), ('a' * 64, 'a' * 64)],
    bad: ['abc12', 'a' * 65, 'abc 123', 'abc_123', 'abc123!'],
  ),
  OrderFieldType.boxSn: (
    good: [('ab12', 'AB12'), (' Z3X-0001 ', 'Z3X-0001'), ('a-b c-d', 'A-BC-D'), ('A' * 32, 'A' * 32)],
    bad: ['ABC', 'A' * 33, 'AB_12', 'AB#12'],
  ),
};

void main() {
  test('reads every type of the API and keeps a new one as unknown', () {
    for (final type in OrderFieldType.values) {
      expect(wireValue(OrderFieldType.values, type.wire, OrderFieldType.unknown), type);
    }
    expect(wireValue(OrderFieldType.values, 'future_type', OrderFieldType.unknown), OrderFieldType.unknown);
  });

  test('compares by value and drops an empty pattern', () {
    OrderField field(List<String> options) => _field(OrderFieldType.select, options: options, pattern: '');
    expect(field(['a', 'b']), field(['a', 'b']));
    expect(field(['a', 'b']).hashCode, field(['a', 'b']).hashCode);
    expect(field(['a', 'b']), isNot(field(['b', 'a'])));
    expect(field([]).pattern, isNull);
  });

  group('an empty value', () {
    test('follows the Required tick of every type', () {
      for (final type in OrderFieldType.values) {
        for (final typed in ['', '   ']) {
          expect(_field(type).check(typed), const FieldIssue('required'), reason: type.name);
          expect(_field(type, required: false).check(typed), isNull, reason: type.name);
          expect(_field(type).sent(typed), isNull, reason: type.name);
        }
      }
    });

    test('includes an IMEI box with only separators, but not another checked code', () {
      expect(_field(OrderFieldType.imei).check(' - - '), const FieldIssue('required'));
      expect(_field(OrderFieldType.imei, required: false).check(' - - '), isNull);
      expect(_field(OrderFieldType.eid, required: false).check(' - - '), const FieldIssue('invalid_eid'));
      expect(
        _field(OrderFieldType.imeiBulk, required: false).check(' , ; - \n'),
        const FieldIssue('invalid_imei', line: 1),
      );
    });
  });

  group('plain types', () {
    test('a number is digits with an optional sign and fraction, in Latin digits as the API takes it', () {
      for (final typed in ['12', '-12.5', ' 7 ']) {
        expect(_field(OrderFieldType.number).check(typed), isNull, reason: typed);
      }
      for (final typed in ['12a', '1,5', '.5', '+1', '\u0661\u0662']) {
        expect(_field(OrderFieldType.number).check(typed), const FieldIssue('not_a_number'), reason: typed);
      }
    });

    test('a select takes one of its choices, when it has any', () {
      final field = _field(OrderFieldType.select, options: ['a', 'b']);
      expect(field.check(' b '), isNull);
      expect(field.check('c'), const FieldIssue('invalid_option'));
      expect(_field(OrderFieldType.select).check('c'), isNull);
    });

    test('a stored value holds at most 500 characters', () {
      for (final type in [OrderFieldType.text, OrderFieldType.textarea, OrderFieldType.unknown]) {
        expect(_field(type).check(' ${'x' * 500} '), isNull, reason: type.name);
        expect(_field(type).check('x' * 501), const FieldIssue('too_long'), reason: type.name);
      }
    });

    test('the length is judged before the type', () {
      expect(_field(OrderFieldType.number).check('x' * 501), const FieldIssue('too_long'));
      expect(_field(OrderFieldType.serial).check('A' * 501), const FieldIssue('too_long'));
      expect(_field(OrderFieldType.imei).check('1' * 501), const FieldIssue('too_long'));
    });

    test('the pattern is matched against the trimmed value', () {
      final field = _field(OrderFieldType.text, pattern: r'^[A-Z]{3}\d+$');
      expect(field.check('abc1'), const FieldIssue('pattern'));
      expect(field.check(' ABC1 '), isNull);
    });

    test('a pattern that does not compile is ignored', () {
      expect(_field(OrderFieldType.text, pattern: '([').check('anything'), isNull);
      expect(_field(OrderFieldType.serial, pattern: '([').check('ABCDE'), isNull);
    });

    test('sends the value trimmed and otherwise as typed', () {
      expect(_field(OrderFieldType.text).sent(' iPhone  15 '), 'iPhone  15');
      expect(_field(OrderFieldType.text).sent('4901 5420-3237 518'), '4901 5420-3237 518');
      expect(_field(OrderFieldType.text).sent('\u0664\u0669'), '\u0664\u0669');
    });
  });

  group('one IMEI', () {
    final field = _field(OrderFieldType.imei);

    test('is 15 digits with a valid check digit, optional or not', () {
      expect(field.check('4901 5420-3237 518'), isNull);
      expect(
        field.check('\u0664\u0669\u0660\u0661\u0665\u0664\u0662\u0660\u0663\u0662\u0663\u0667\u0665\u0661\u0668'),
        isNull,
      );
      expect(field.check('49015420323751x'), const FieldIssue('imei_length'));
      expect(field.check('490154203237519'), const FieldIssue('imei_checksum'));
      expect(_field(OrderFieldType.imei, required: false).check('123'), const FieldIssue('imei_length'));
    });

    test('is matched against the pattern and sent as digits', () {
      expect(_field(OrderFieldType.imei, pattern: r'^35\d{13}$').check(_imeiA), const FieldIssue('pattern'));
      expect(_field(OrderFieldType.imei, pattern: r'^49\d{13}$').check('4901 5420 3237 518'), isNull);
      expect(field.sent(' 4901 5420-3237 518 '), _imeiA);
      expect(field.sent(' - '), isNull);
    });
  });

  for (final MapEntry(key: type, value: sample) in _samples.entries) {
    group(type.wire, () {
      final field = _field(type);

      test('accepts a good value and sends it as typed, trimmed', () {
        for (final (typed, _) in sample.good) {
          expect(field.check(typed), isNull, reason: typed);
          expect(field.sent(typed), typed.trim(), reason: typed);
        }
      });

      test('matches the pattern against the stored form', () {
        for (final (typed, stored) in sample.good) {
          final exact = _field(type, pattern: '^${RegExp.escape(stored)}\$');
          expect(exact.check(typed), isNull, reason: typed);
          expect(_field(type, pattern: r'^nothing$').check(typed), const FieldIssue('pattern'), reason: typed);
        }
      });

      test('refuses a bad value with the code of the API, before the pattern', () {
        for (final typed in sample.bad) {
          expect(
            _field(type, required: false, pattern: r'^nothing$').check(typed),
            FieldIssue('invalid_${type.wire}'),
            reason: typed,
          );
        }
      });
    });
  }

  test('reads Arabic-Indic and Persian digits of a checked code as Latin ones', () {
    const arabic = '\u0663\u0665\u0666\u0669\u0663\u0668\u0660\u0663\u0665\u0666\u0664\u0663\u0668\u0660\u0669\u0661';
    const persian = '\u06F3\u06F5\u06F6\u06F9\u06F3\u06F8\u06F0\u06F3\u06F5\u06F6\u06F4\u06F3\u06F8\u06F0\u06F9\u06F1';
    for (final typed in [arabic, persian]) {
      expect(_field(OrderFieldType.imeisv).check(typed), isNull);
      expect(_field(OrderFieldType.imeisv).sent(typed), '3569380356438091');
    }
  });

  group('a list of IMEIs', () {
    final field = _field(OrderFieldType.imeiBulk);

    test('is split on line breaks, commas and semicolons, and sent one per line', () {
      const typed = ' $_imeiA\r\n\n 3569-3803 5643809 ,,$_imeiC;  \n';
      expect(field.check(typed), isNull);
      expect(field.sent(typed), '$_imeiA\n$_imeiB\n$_imeiC');
      expect(field.sent(' \n '), isNull);
    });

    test('accepts 30 IMEIs, however long they are as typed', () {
      final thirty = List.generate(maxImeis, _imeiNumber);
      final typed = thirty.join(' , ');
      expect(typed.length, greaterThan(500));
      expect(field.check(typed), isNull);
      expect(field.sent(typed), thirty.join('\n'));
    });

    test('names the first bad or repeated line among the lines kept', () {
      expect(field.check('$_imeiA\n\n49015420323751\n$_imeiB'), const FieldIssue('invalid_imei', line: 2));
      expect(field.check('abc\n$_imeiA'), const FieldIssue('invalid_imei', line: 1));
      expect(field.check('$_imeiA\nnope\n$_imeiB\n$_imeiA'), const FieldIssue('invalid_imei', line: 2));
      expect(field.check('$_imeiA\n$_imeiB\n$_imeiA'), const FieldIssue('duplicate_imei', line: 3));
      expect(field.check('$_imeiA; 4901-5420 3237-518'), const FieldIssue('duplicate_imei', line: 2));
    });

    test('counts the lines before it reads them', () {
      final thirtyOne = List.generate(maxImeis + 1, _imeiNumber).join('\n');
      expect(field.check(thirtyOne), const FieldIssue('too_many_imeis'));
      expect(field.check('nope\n$thirtyOne'), const FieldIssue('too_many_imeis'));
    });

    test('matches the pattern against the whole stored list', () {
      final pattern = _field(OrderFieldType.imeiBulk, pattern: '^$_imeiA\n$_imeiB\$');
      expect(pattern.check('$_imeiA, $_imeiB'), isNull);
      expect(pattern.check(_imeiA), const FieldIssue('pattern'));
    });

    test('counts what is typed so far, valid or not', () {
      expect(imeiCount(''), 0);
      expect(imeiCount(' \n , ;'), 0);
      expect(imeiCount('$_imeiA\n$_imeiB, $_imeiC\n'), 3);
      expect(imeiCount('1\n2\n3'), 3);
    });
  });

  group('the summary line', () {
    test('masks one IMEI', () {
      expect(_field(OrderFieldType.imei).summary('4901 5420-3237 518'), '•••••••••••7518');
      expect(_field(OrderFieldType.imei).summary(''), '');
    });

    test('shows any other value on one line', () {
      expect(_field(OrderFieldType.text).summary('  Z3X account 7  '), 'Z3X account 7');
      expect(_field(OrderFieldType.textarea).summary('line one\n  line two'), 'line one line two');
      expect(_field(OrderFieldType.macAddress).summary('aa-bb-cc-dd-ee-ff'), 'aa-bb-cc-dd-ee-ff');
      expect(_field(OrderFieldType.text).summary('  '), '');
    });

    test('cuts at 40 characters without splitting one', () {
      final field = _field(OrderFieldType.text);
      expect(field.summary('x' * 40), 'x' * 40);
      expect(field.summary('x' * 60), '${'x' * 39}…');
      expect(field.summary('\u{1F600}' * 40), '\u{1F600}' * 40);
      expect(field.summary('\u{1F600}' * 41), '${'\u{1F600}' * 39}…');
    });
  });

  group('the box', () {
    FieldInput input(OrderFieldType type) => _field(type).input;

    test('is an area for a list and for long text only', () {
      for (final type in OrderFieldType.values) {
        expect(
          input(type).isArea,
          type == OrderFieldType.imeiBulk || type == OrderFieldType.textarea,
          reason: type.name,
        );
      }
      expect(input(OrderFieldType.imeiBulk).rows, 6);
      // A digits keyboard has no way to start a new line.
      expect(input(OrderFieldType.imeiBulk).keyboard, FieldKeyboard.text);
    });

    test('shows the keys of the value', () {
      for (final type in [OrderFieldType.imei, OrderFieldType.imeisv, OrderFieldType.iccid, OrderFieldType.eid]) {
        expect(input(type).keyboard, FieldKeyboard.digits, reason: type.name);
      }
      expect(input(OrderFieldType.number).keyboard, FieldKeyboard.decimal);
      expect(
        OrderFieldType.values.where((type) => input(type).capitals),
        unorderedEquals([
          OrderFieldType.serial,
          OrderFieldType.meid,
          OrderFieldType.ecid,
          OrderFieldType.macAddress,
          OrderFieldType.boxSn,
        ]),
      );
    });

    test('has room for the longest valid value with its separators', () {
      for (final MapEntry(key: type, value: sample) in _samples.entries) {
        for (final (typed, _) in sample.good) {
          expect(typed.length, lessThanOrEqualTo(input(type).maxLength), reason: typed);
        }
      }
      expect(input(OrderFieldType.imei).maxLength, greaterThanOrEqualTo(18));
      expect(input(OrderFieldType.imeiBulk).maxLength, greaterThanOrEqualTo(maxImeis * 15 + (maxImeis - 1) * 2));
    });
  });

  group('a whole form', () {
    final fields = [
      _field(OrderFieldType.imei, key: 'imei'),
      _field(OrderFieldType.text, key: 'device', required: false),
      _field(OrderFieldType.imeiBulk, key: 'list', required: false),
    ];

    test('sends only the fields that hold something', () {
      expect(orderInputs(fields, {'imei': ' 4901 5420-3237 518 ', 'device': '  ', 'list': '\n', 'gone': 'x'}), {
        'imei': _imeiA,
      });
      expect(orderInputs(fields, {'device': ' iPhone 15 '}), {'device': 'iPhone 15'});
    });

    test('reports every problem at once, by key', () {
      expect(checkOrderFields(fields, {'list': '123'}), {
        'imei': const FieldIssue('required'),
        'list': const FieldIssue('invalid_imei', line: 1),
      });
      expect(checkOrderFields(fields, {'imei': _imeiA}), isEmpty);
    });
  });
}
