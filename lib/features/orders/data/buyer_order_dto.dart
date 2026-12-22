import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/orders/domain/order_result.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/domain/retail_order.dart';
import 'package:imei_hub/features/orders/domain/tracked_order.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:json_annotation/json_annotation.dart';

part 'buyer_order_dto.g.dart';

/// A row of `GET /store/v1/me/orders`.
@JsonSerializable(createToJson: false)
final class RetailOrderDto {
  const RetailOrderDto({
    required this.id,
    required this.status,
    required this.service,
    required this.imei,
    required this.quantity,
    required this.totalPrice,
    required this.taxAmount,
    required this.currency,
    required this.trackingToken,
    required this.createdAt,
    required this.completedAt,
  });

  factory RetailOrderDto.fromJson(Json json) => _$RetailOrderDtoFromJson(json);

  final int id;
  final String status;
  final RetailServiceDto service;
  final String imei;
  final int quantity;
  final String totalPrice;
  final String taxAmount;
  final String currency;
  final String? trackingToken;
  final String createdAt;
  final String? completedAt;

  RetailOrder toDomain() => RetailOrder(
    id: id,
    status: wireValue(OrderStatus.values, status, OrderStatus.unknown),
    serviceId: service.id,
    serviceName: service.name,
    imei: imei.isEmpty ? null : imei,
    quantity: quantity,
    // Both amounts are in the currency of the accounts, whatever `currency` says.
    totalPrice: Money.parse(totalPrice, accountCurrency),
    taxAmount: Money.parse(taxAmount, accountCurrency),
    currency: currency,
    trackingToken: trackingToken,
    createdAt: parseTime(createdAt),
    completedAt: parseTimeOrNull(completedAt),
  );
}

@JsonSerializable(createToJson: false)
final class RetailServiceDto {
  const RetailServiceDto({required this.id, required this.name});

  factory RetailServiceDto.fromJson(Json json) => _$RetailServiceDtoFromJson(json);

  final int id;
  final String name;
}

/// `GET /store/v1/orders/{token}`.
@JsonSerializable(createToJson: false)
final class TrackedOrderDto {
  const TrackedOrderDto({
    required this.status,
    required this.service,
    required this.input,
    required this.quantity,
    required this.placedAt,
    required this.completedAt,
    required this.result,
    required this.timeline,
  });

  factory TrackedOrderDto.fromJson(Json json) => _$TrackedOrderDtoFromJson(json);

  final String status;
  final TrackedServiceDto service;
  final String? input;
  final int quantity;
  final String placedAt;
  final String? completedAt;
  final TrackedResultDto? result;
  final List<TimelineEntryDto> timeline;

  TrackedOrder toDomain() => TrackedOrder(
    status: wireValue(OrderStatus.values, status, OrderStatus.unknown),
    serviceName: service.name,
    serviceType: wireValue(ServiceType.values, service.type, ServiceType.unknown),
    deliveryTime: service.deliveryTime.trim(),
    input: input,
    quantity: quantity,
    placedAt: parseTime(placedAt),
    completedAt: parseTimeOrNull(completedAt),
    result: result?.toDomain(),
    timeline: [for (final entry in timeline) entry.toDomain()],
  );
}

@JsonSerializable(createToJson: false)
final class TrackedServiceDto {
  const TrackedServiceDto({required this.name, required this.type, required this.deliveryTime});

  factory TrackedServiceDto.fromJson(Json json) => _$TrackedServiceDtoFromJson(json);

  final String name;
  final String type;
  final String deliveryTime;
}

@JsonSerializable(createToJson: false)
final class TrackedResultDto {
  const TrackedResultDto({required this.code, required this.comment});

  factory TrackedResultDto.fromJson(Json json) => _$TrackedResultDtoFromJson(json);

  final String? code;
  final String? comment;

  OrderResult toDomain() => OrderResult(code: code, comment: comment);
}

@JsonSerializable(createToJson: false)
final class TimelineEntryDto {
  const TimelineEntryDto({required this.type, required this.message, required this.createdAt});

  factory TimelineEntryDto.fromJson(Json json) => _$TimelineEntryDtoFromJson(json);

  final String type;
  final String message;
  final String createdAt;

  TimelineEntry toDomain() => TimelineEntry(
    type: wireValue(TimelineType.values, type, TimelineType.unknown),
    message: message,
    createdAt: parseTime(createdAt),
  );
}
