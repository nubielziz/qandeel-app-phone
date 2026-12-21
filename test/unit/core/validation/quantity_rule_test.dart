import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';

const _single = QuantityRule(min: 1, max: 1);
const _range = QuantityRule(min: 2, max: 50);
const _packs = QuantityRule(min: 5, max: 25, options: [5, 10, 25]);
const _exact = QuantityRule(min: 5, max: 5);
const _onePack = QuantityRule(min: 10, max: 10, options: [10]);

void main() {
  group('the mode', () {
    test('is single for one per order and for a single pack of one', () {
      expect(_single.mode, isA<SingleQuantity>());
      expect(const QuantityRule(min: 1, max: 1, options: [1]).mode, isA<SingleQuantity>());
    });

    test('is exact for one pack or when min equals max', () {
      expect(_exact.mode, isA<ExactQuantity>().having((m) => m.value, 'value', 5));
      expect(_onePack.mode, isA<ExactQuantity>().having((m) => m.value, 'value', 10));
      expect(const QuantityRule(min: 5, max: 25, options: [10]).mode, isA<ExactQuantity>());
    });

    test('is a range otherwise', () {
      expect(_range.mode, isA<RangeQuantity>().having((m) => (m.min, m.max), 'bounds', (2, 50)));
      expect(const QuantityRule(min: 2, max: 9, options: [0, -3]).mode, isA<RangeQuantity>());
    });

    test('is packs for two or more, whatever min and max say, sorted and listed once', () {
      const rule = QuantityRule(min: 1, max: 100, options: [25, 5, 10, 5]);
      expect(rule.mode, isA<PackQuantity>().having((m) => m.options, 'options', [5, 10, 25]));
      expect(rule.defaultQuantity, 5);
    });
  });

  test('the default is the one value, the minimum or the smallest pack', () {
    expect([_single, _range, _packs, _exact, _onePack].map((rule) => rule.defaultQuantity), [1, 2, 5, 5, 10]);
  });

  test('allows only what the rule sells', () {
    expect(_single.allows(1), isTrue);
    expect(_single.allows(2), isFalse);
    expect(_exact.allows(5), isTrue);
    expect(_exact.allows(4), isFalse);
    expect([1, 2, 50, 51].map(_range.allows), [false, true, true, false]);
    expect([10, 7, 30].map(_packs.allows), [true, false, false]);
    const wide = QuantityRule(min: 1, max: 200000);
    expect([0, -1, 100000, 100001].map(wide.allows), [false, false, true, false]);
  });

  group('a typed quantity', () {
    test('is a whole number the range accepts, in any digits', () {
      expect(_range.parse(' 7 '), 7);
      expect(_range.parse('007'), 7);
      expect(_range.parse('\u0661\u0662'), 12);
      expect(_range.parse('\u06F4\u06F5'), 45);
    });

    test('is nothing for anything else', () {
      const wide = QuantityRule(min: 1, max: 100000);
      expect(wide.parse('100000'), 100000);
      for (final typed in [
        '', '  ', '0', '-1', '+5', '2.5', '2\u066B5', '1,000', '1 000', '100001', 'abc', '5a', '1e3', //
        '99999999999999999999',
      ]) {
        expect(wide.parse(typed), isNull, reason: typed);
      }
      expect(_range.parse('1'), isNull);
      expect(_range.parse('51'), isNull);
    });

    test('must be a pack for packs', () {
      expect(_packs.parse('10'), 10);
      expect(_packs.parse('6'), isNull);
    });

    test('does not matter when the rule has one quantity', () {
      expect(_single.parse(''), 1);
      expect(_exact.parse('9'), 5);
    });
  });

  test('keeps a wanted quantity while allowed and says when it was replaced', () {
    expect(_packs.coerce(10), (quantity: 10, changed: false));
    expect(const QuantityRule(min: 20, max: 40, options: [20, 40]).coerce(10), (quantity: 20, changed: true));
    expect(_range.coerce(60), (quantity: 2, changed: true));
    expect(_single.coerce(3), (quantity: 1, changed: true));
    expect(_range.coerce(null), (quantity: 2, changed: false));
  });

  test('says the rule and why a quantity is refused', () {
    expect(_single.ruleText, '1 per order');
    expect(_exact.ruleText, '5 per order');
    expect(_range.ruleText, '2 to 50 per order');
    expect(_packs.ruleText, 'Packs of 5, 10, 25');
    expect(_single.invalidText, 'This service sells 1 per order.');
    expect(_exact.invalidText, 'This service sells 5 per order.');
    expect(_range.invalidText, 'Enter a quantity from 2 to 50.');
    expect(_packs.invalidText, 'Choose one of these quantities: 5, 10, 25.');
  });

  test('groups large numbers', () {
    expect(const QuantityRule(min: 1, max: 100000).ruleText, '1 to 100,000 per order');
    expect(
      const QuantityRule(min: 1000, max: 5000, options: [1000, 5000]).invalidText,
      'Choose one of these quantities: 1,000, 5,000.',
    );
  });

  test('prices the smallest purchase exactly', () {
    Money from(String unit, QuantityRule rule) => rule.fromPrice(Money.parse(unit, 'USD'));
    expect(from('1.2500', _packs), Money.parse('6.2500', 'USD'));
    expect(from('3.9900', _range), Money.parse('7.9800', 'USD'));
    expect(from('12.4900', _single), Money.parse('12.4900', 'USD'));
    expect(from('0.1000', const QuantityRule(min: 3, max: 9)), Money.parse('0.3000', 'USD'));
  });

  test('compares by value', () {
    QuantityRule rule(List<int> options) => QuantityRule(min: 1, max: 9, options: options);
    expect(rule([1, 2]), rule([1, 2]));
    expect(rule([1, 2]).hashCode, rule([1, 2]).hashCode);
    expect(rule([1, 2]), isNot(rule([1, 3])));
    expect(rule([1, 2]), isNot(rule([])));
  });
}
