import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/orders/domain/order_result.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

part 'tracked_order.freezed.dart';

/// A step of the progress a buyer follows.
enum TimelineType implements WireEnum {
  created('created'),
  paid('paid'),
  accepted('accepted'),
  completed('completed'),
  rejected('rejected'),
  refund('refund'),
  reopened('reopened'),
  unknown('');

  const TimelineType(this.wire);

  @override
  final String wire;
}

/// What whoever holds an order's tracking token sees of it.
@freezed
abstract class TrackedOrder with _$TrackedOrder {
  const factory TrackedOrder({
    required OrderStatus status,
    required String serviceName,
    required ServiceType serviceType,
    required String deliveryTime,

    /// What was ordered for, masked by the API.
    required String? input,
    required int quantity,
    required DateTime placedAt,
    required DateTime? completedAt,
    required OrderResult? result,
    required List<TimelineEntry> timeline,
  }) = _TrackedOrder;
}

@freezed
abstract class TimelineEntry with _$TimelineEntry {
  const factory TimelineEntry({required TimelineType type, required String message, required DateTime createdAt}) =
      _TimelineEntry;
}
