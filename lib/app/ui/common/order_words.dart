import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';

/// The word for where an order stands.
String orderStatusText(OrderStatus status) => switch (status) {
  OrderStatus.pending => 'Pending',
  OrderStatus.processing => 'Processing',
  OrderStatus.completed => 'Completed',
  OrderStatus.rejected => 'Rejected',
  // A status this version of the app does not know yet is still on its way.
  OrderStatus.unknown => 'In progress',
};

/// How far the ring of an order has come. A new order whose payment is known to be there ([isPaid]) is one stage further than one
/// that waits; an unknown status looks like one that waits, as in the shop.
OrbitStage orderStage(OrderStatus status, {bool isPaid = false}) => switch (status) {
  OrderStatus.pending when isPaid => OrbitStage.paid,
  OrderStatus.pending || OrderStatus.unknown => OrbitStage.pending,
  OrderStatus.processing => OrbitStage.processing,
  OrderStatus.completed => OrbitStage.completed,
  OrderStatus.rejected => OrbitStage.rejected,
};

/// Staff write the delivery time by hand, also as "24/7" or "Instant": only a plain span such as "1-3 business days" can stand
/// behind "within".
final _span = RegExp(
  r'^(?:\d+(?:\s*(?:-|–|to)\s*\d+)?\s*(?:(?:business|working) )?(?:min|hr|hour|day|week)[a-z]*\s*)+$',
  caseSensitive: false,
);

/// "Delivered within 2 days", or null for a delivery time that is no span.
String? deliveredWithin(String time) => _span.hasMatch(time.trim()) ? 'Delivered within ${time.trim()}' : null;

/// "Delivered within 2 days", else "Delivery time: 24/7"; null without a delivery time.
String? deliverySentence(String time) =>
    deliveredWithin(time) ?? (time.trim().isEmpty ? null : 'Delivery time: ${time.trim()}');
