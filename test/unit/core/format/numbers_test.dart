import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/money/decimal_value.dart';

void main() {
  test('groups whole numbers', () {
    expect([0, 999, 1000, 100000, 1234567, -1500].map(formatNumber), [
      '0',
      '999',
      '1,000',
      '100,000',
      '1,234,567',
      '-1,500',
    ]);
  });

  test('writes a percent with at most two places', () {
    String percent(String text) => formatPercent(DecimalValue.parse(text));
    expect(percent('15.0000'), '15%');
    expect(percent('2.5000'), '2.5%');
    expect(percent('0'), '0%');
    expect(percent('100'), '100%');
    expect(percent('0.0500'), '0.05%');
    expect(percent('15.0050'), '15.01%');
    expect(percent('15.0049'), '15%');
    expect(percent('1234.5'), '1,234.5%');
    expect(percent('-1.5'), '-1.5%');
  });
}
