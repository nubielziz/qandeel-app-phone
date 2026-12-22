import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/domain/price_notes.dart';

Money _usd(String amount) => Money.parse(amount, 'USD');

void main() {
  test('a service sold one per order has no note', () {
    expect(priceNotes(_usd('12'), const QuantityRule(min: 1, max: 1)), isNull);
  });

  test('exactly N per order says what N cost', () {
    final notes = priceNotes(_usd('21.9900'), const QuantityRule(min: 5, max: 5))!;
    expect(notes.exact, (quantity: 5, amount: _usd('109.9500')));
    expect(notes.from, isNull);

    final onePack = priceNotes(_usd('1.2500'), const QuantityRule(min: 10, max: 10, options: [10]))!;
    expect(onePack.exact, (quantity: 10, amount: _usd('12.5000')));
  });

  test('a range starts from the smallest quantity when that is above one', () {
    expect(priceNotes(_usd('14.9900'), const QuantityRule(min: 2, max: 50))!.from, _usd('29.9800'));
    expect(priceNotes(_usd('14.9900'), const QuantityRule(min: 1, max: 10))!.from, isNull);
    expect(priceNotes(_usd('0.1000'), const QuantityRule(min: 3, max: 10))!.from, _usd('0.3000'));
  });

  test('packs get an estimate each', () {
    final notes = priceNotes(_usd('12.9900'), const QuantityRule(min: 5, max: 25, options: [5, 10, 25]))!;
    expect(notes.from, _usd('64.9500'));
    expect(notes.packs, [
      (quantity: 5, amount: _usd('64.9500')),
      (quantity: 10, amount: _usd('129.9000')),
      (quantity: 25, amount: _usd('324.7500')),
    ]);
    expect(priceNotes(_usd('12.9900'), const QuantityRule(min: 1, max: 10, options: [1, 5, 10]))!.from, isNull);
  });
}
