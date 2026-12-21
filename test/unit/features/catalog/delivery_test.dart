import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/domain/delivery.dart';

void main() {
  const single = QuantityRule(min: 1, max: 1);
  const exact = QuantityRule(min: 5, max: 5);
  const range = QuantityRule(min: 2, max: 50);
  const packs = QuantityRule(min: 5, max: 25, options: [5, 10, 25]);
  const minutes = Delivery(minutes: 90, note: '');
  const note = Delivery(minutes: 90, note: 'Within one working day');
  const nothing = Delivery(minutes: 0, note: '');

  test('the words of the staff replace the minutes', () {
    expect((note.time, note.line), ('Within one working day', 'Within one working day'));
    expect((minutes.time, minutes.line), ('1 hr 30 min', 'Delivered within 1 hr 30 min'));
    expect((nothing.time, nothing.line), ('', ''));
  });

  test('stock is instant while it lasts, when the quantity is a choice', () {
    for (final quantity in [range, packs]) {
      expect(
        minutes.stockHint(ServiceAvailability.inStock, quantity),
        'Instant delivery while stock lasts, otherwise within 1 hr 30 min',
      );
    }
    expect(
      note.stockHint(ServiceAvailability.inStock, range),
      'Instant delivery while stock lasts. Otherwise: Within one working day',
    );
  });

  test('says nothing about stock on request, for a fixed quantity or without a delivery time', () {
    expect(minutes.stockHint(ServiceAvailability.onRequest, range), isNull);
    expect(minutes.stockHint(ServiceAvailability.inStock, single), isNull);
    expect(minutes.stockHint(ServiceAvailability.inStock, exact), isNull);
    expect(nothing.stockHint(ServiceAvailability.inStock, range), isNull);
  });
}
