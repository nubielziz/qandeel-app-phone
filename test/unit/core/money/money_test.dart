import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';

void main() {
  test('reads and writes the text of the API exactly', () {
    for (final text in ['0.0000', '12.4900', '-3.0001', '99999999999999.9999']) {
      expect(Money.parse(text, 'USD').amount, text);
    }
    expect(Money.parse('5', 'USD').amount, '5.0000');
    expect(() => Money.parse('1e3', 'USD'), throwsFormatException);
    expect(() => Money.parse('1.23456', 'USD'), throwsFormatException);
  });

  test('adds, multiplies and compares without rounding', () {
    final price = Money.parse('0.1000', 'USD');
    expect((price * 3 + Money.parse('0.2000', 'USD')).amount, '0.5000');
    expect(price < price * 2, isTrue);
    expect(() => price + Money.parse('1.0000', 'EUR'), throwsArgumentError);
  });

  test('takes a percent half away from zero', () {
    expect(Money.parse('10.0000', 'USD').percent(DecimalValue.parse('15.0000')).amount, '1.5000');
    expect(Money.parse('0.0001', 'USD').percent(DecimalValue.parse('50')).amount, '0.0001');
    expect(Money.parse('-0.0001', 'USD').percent(DecimalValue.parse('50')).amount, '-0.0001');
  });

  test('rounds to whole cents half away from zero', () {
    expect(Money.parse('0.9550', 'USD').toCents().amount, '0.9600');
    expect(Money.parse('0.9549', 'USD').toCents().amount, '0.9500');
    expect(Money.parse('-0.9550', 'USD').toCents().amount, '-0.9600');
  });

  test('reads typed amounts, Arabic digits too, and refuses what is ambiguous', () {
    String? typed(String text, [int decimals = 4]) => Money.tryParseInput(text, 'USD', maxDecimals: decimals)?.amount;
    expect(typed(' 12.5 '), '12.5000');
    expect(typed('١٢٫٥'), '12.5000');
    expect(typed('۱۲'), '12.0000');
    expect(typed('.5'), '0.5000');
    for (final wrong in ['', '.', '0', '-1', '1,000', '1.2.3', 'abc']) {
      expect(typed(wrong), isNull, reason: wrong);
    }
    expect(typed('1.234', 2), isNull);
  });

  test('decimals compare by value', () {
    expect(DecimalValue.parse('1.50'), DecimalValue.parse('1.5'));
    expect(DecimalValue.parse('1.50').hashCode, DecimalValue.parse('1.5').hashCode);
    expect('${DecimalValue.parse('-0.0500')}', '-0.0500');
  });
}
