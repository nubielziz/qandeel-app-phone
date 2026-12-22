import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/order_words.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';

void main() {
  test('a paid order is one stage further only while it waits', () {
    expect(orderStage(OrderStatus.pending), OrbitStage.pending);
    expect(orderStage(OrderStatus.pending, isPaid: true), OrbitStage.paid);
    expect(orderStage(OrderStatus.processing, isPaid: true), OrbitStage.processing);
    expect(orderStage(OrderStatus.rejected, isPaid: true), OrbitStage.rejected);
  });

  test('a status of a newer API has the same ring everywhere, as one that waits', () {
    expect(orderStage(OrderStatus.unknown), OrbitStage.pending);
    expect(orderStage(OrderStatus.unknown, isPaid: true), OrbitStage.pending);
    expect(orderStatusText(OrderStatus.unknown), 'In progress');
  });

  test('only a plain span stands behind "within"', () {
    for (final time in [
      '5 min',
      '2 days',
      '1 hr 30 min',
      '1-3 business days',
      '1 – 24 Hours',
      ' 2 to 5 working days ',
    ]) {
      expect(deliveredWithin(time), 'Delivered within ${time.trim()}');
      expect(deliverySentence(time), deliveredWithin(time));
    }
    for (final time in ['24/7', 'Instant', 'Instant, around the clock', '2 days after the payment']) {
      expect(deliveredWithin(time), isNull);
      expect(deliverySentence(time), 'Delivery time: $time');
    }
    expect(deliveredWithin(''), isNull);
    expect(deliverySentence(' '), isNull);
  });
}
