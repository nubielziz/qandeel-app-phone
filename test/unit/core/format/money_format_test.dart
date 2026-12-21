import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/format/money_format.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';

String _show(String amount, String currency, {int? decimals}) =>
    formatMoney(Money.parse(amount, currency), decimals: decimals);

void main() {
  group('formatMoney', () {
    test('writes the narrow symbol and groups the thousands', () {
      expect(_show('12.4900', 'USD', decimals: 2), r'$12.49');
      expect(_show('1234.5000', 'USD'), r'$1,234.50');
      expect(_show('3', 'EUR'), '€3.00');
      expect(_show('3', 'GBP'), '£3.00');
      expect(_show('3', 'CAD'), r'$3.00');
      expect(_show('3', 'EGP'), 'E£3.00');
      expect(_show('3', 'BRL'), r'R$3.00');
    });

    test('holds a code or a symbol of letters apart with a no-break space', () {
      expect(_show('5', 'JOD'), 'JOD\u00A05.000');
      expect(_show('100.0000', 'JOD', decimals: 3), 'JOD\u00A0100.000');
      expect(_show('5', 'SAR'), 'SAR\u00A05.00');
      expect(_show('5', 'SEK'), 'kr\u00A05.00');
      expect(_show('5', 'XYZ'), 'XYZ\u00A05.00');
    });

    test('uses the currency\'s usual decimals unless the shop says otherwise', () {
      expect(_show('1234.5000', 'JPY'), '¥1,235');
      expect(_show('1.2345', 'KWD'), 'KWD\u00A01.235');
      expect(_show('1.2345', 'USD', decimals: 4), r'$1.2345');
      expect(_show('1.2345', 'USD', decimals: 0), r'$1');
      expect(_show('5', 'JOD', decimals: 2), 'JOD\u00A05.00');
    });

    test('rounds half away from zero', () {
      expect(_show('0.0050', 'USD'), r'$0.01');
      expect(_show('0.0049', 'USD'), r'$0.00');
      expect(_show('-0.0050', 'USD'), r'-$0.01');
      expect(_show('999.9950', 'USD'), r'$1,000.00');
      expect(_show('2.5000', 'JPY'), '¥3');
    });

    test('puts the minus before the symbol, also when the amount rounds to zero', () {
      expect(_show('-1.5000', 'USD'), r'-$1.50');
      expect(_show('-20', 'JOD'), '-JOD\u00A020.000');
      expect(_show('-0.0010', 'USD'), r'-$0.00');
    });

    test('keeps every digit of a big amount', () {
      expect(_show('90071992547409.9301', 'USD', decimals: 4), r'$90,071,992,547,409.9301');
      expect(_show('99999999999999.9999', 'USD'), r'$100,000,000,000,000.00');
      expect(_show('-99999999999999.9999', 'USD', decimals: 4), r'-$99,999,999,999,999.9999');
    });

    test('writes a code that is not an ISO code after the exact amount', () {
      expect(_show('5.0000', 'USDT', decimals: 2), '5.0000 USDT');
      expect(_show('-5.5', 'NOT-A-CODE'), '-5.5000 NOT-A-CODE');
    });
  });

  group('the fee of a top-up', () {
    Money fee(String amount, String percent, String fixed) =>
        topUpFee(Money.parse(amount, 'USD'), percent: DecimalValue.parse(percent), fixed: Money.parse(fixed, 'USD'));

    test('is the share of the amount plus the fixed part', () {
      expect(fee('100.0000', '1.0000', '0.3000'), Money.parse('1.3000', 'USD'));
      expect(fee('50.0000', '0.0000', '0.0000'), Money.parse('0', 'USD'));
      expect(fee('250.5000', '2.9000', '0.3000'), Money.parse('7.5645', 'USD'));
    });

    test('rounds the share half up at the fourth place', () {
      expect(fee('0.0001', '50', '0'), Money.parse('0.0001', 'USD'));
      expect(fee('0.0001', '49', '0'), Money.parse('0', 'USD'));
    });
  });
}
