import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_dashboard.dart';
import 'package:imei_hub/features/orders/domain/order_result.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:json_annotation/json_annotation.dart';

part 'merchant_order_dto.g.dart';

/// A row of `GET /client/orders`, of the dashboard and of the answer of an order.
@JsonSerializable(createToJson: false)
final class MerchantOrderDto {
  const MerchantOrderDto({
    required this.id,
    required this.status,
    required this.imei,
    required this.quantity,
    required this.inputs,
    required this.unitPrice,
    required this.totalPrice,
    required this.currency,
    required this.service,
    required this.source,
    required this.result,
    required this.verificationStatus,
    required this.inputFileId,
    required this.canCancel,
    required this.cancelUntil,
    required this.cancelBlocked,
    required this.canVerify,
    required this.verifyUntil,
    required this.verifyBlocked,
    required this.createdAt,
    required this.completedAt,
  });

  factory MerchantOrderDto.fromJson(Json json) => _$MerchantOrderDtoFromJson(json);

  final int id;
  final String status;
  final String imei;
  final int quantity;
  final Map<String, Object?> inputs;
  final String unitPrice;
  final String totalPrice;
  final String currency;
  final OrderServiceDto service;
  final String source;
  final OrderResultDto result;
  final String? verificationStatus;
  final int? inputFileId;
  final bool canCancel;
  final String? cancelUntil;
  final String? cancelBlocked;
  final bool canVerify;
  final String? verifyUntil;
  final String? verifyBlocked;
  final String createdAt;
  final String? completedAt;

  MerchantOrder toDomain() => MerchantOrder(
    id: id,
    status: wireValue(OrderStatus.values, status, OrderStatus.unknown),
    imei: imei.isEmpty ? null : imei,
    quantity: quantity,
    inputs: inputs,
    unitPrice: Money.parse(unitPrice, currency),
    totalPrice: Money.parse(totalPrice, currency),
    serviceId: service.id,
    serviceName: service.name,
    serviceType: wireValue(ServiceType.values, service.type, ServiceType.unknown),
    source: wireValue(OrderSource.values, source, OrderSource.unknown),
    result: result.toDomain(),
    verificationStatus: wireValueOrNull(VerificationStatus.values, verificationStatus, VerificationStatus.unknown),
    inputFileId: inputFileId,
    canCancel: canCancel,
    cancelUntil: parseTimeOrNull(cancelUntil),
    cancelBlocked: wireValueOrNull(CancelBlock.values, cancelBlocked, CancelBlock.unknown),
    canVerify: canVerify,
    verifyUntil: parseTimeOrNull(verifyUntil),
    verifyBlocked: wireValueOrNull(VerifyBlock.values, verifyBlocked, VerifyBlock.unknown),
    createdAt: parseTime(createdAt),
    completedAt: parseTimeOrNull(completedAt),
  );
}

@JsonSerializable(createToJson: false)
final class OrderServiceDto {
  const OrderServiceDto({required this.id, required this.name, required this.type});

  factory OrderServiceDto.fromJson(Json json) => _$OrderServiceDtoFromJson(json);

  final int id;
  final String name;
  final String type;
}

@JsonSerializable(createToJson: false)
final class OrderResultDto {
  const OrderResultDto({required this.code, required this.comment, required this.fileId});

  factory OrderResultDto.fromJson(Json json) => _$OrderResultDtoFromJson(json);

  final String? code;
  final String? comment;
  final int? fileId;

  OrderResult toDomain() => OrderResult(code: code, comment: comment, fileId: fileId);
}

/// `GET /client/orders/{id}`: a list row with the answers and the timeline.
@JsonSerializable(createToJson: false)
final class MerchantOrderDetailDto {
  const MerchantOrderDetailDto({required this.order, required this.answers, required this.events});

  factory MerchantOrderDetailDto.fromJson(Json json) => _$MerchantOrderDetailDtoFromJson(json);

  @JsonKey(readValue: sameObject)
  final MerchantOrderDto order;
  final List<OrderAnswerDto> answers;
  final List<OrderEventDto> events;

  MerchantOrderDetail toDomain() => MerchantOrderDetail(
    order: order.toDomain(),
    answers: [for (final answer in answers) answer.toDomain()],
    events: [for (final event in events) event.toDomain()],
  );
}

@JsonSerializable(createToJson: false)
final class OrderAnswerDto {
  const OrderAnswerDto({required this.key, required this.label, required this.value});

  factory OrderAnswerDto.fromJson(Json json) => _$OrderAnswerDtoFromJson(json);

  final String key;
  final String label;
  final String value;

  OrderAnswer toDomain() => OrderAnswer(key: key, label: label, value: value);
}

@JsonSerializable(createToJson: false)
final class OrderEventDto {
  const OrderEventDto({required this.id, required this.type, required this.message, required this.createdAt});

  factory OrderEventDto.fromJson(Json json) => _$OrderEventDtoFromJson(json);

  final int id;
  final String type;
  final String message;
  final String createdAt;

  OrderEvent toDomain() => OrderEvent(
    id: id,
    type: wireValue(OrderEventType.values, type, OrderEventType.unknown),
    message: message,
    createdAt: parseTime(createdAt),
  );
}

/// `GET /client/dashboard`.
@JsonSerializable(createToJson: false)
final class OrderDashboardDto {
  const OrderDashboardDto({
    required this.wallet,
    required this.counts,
    required this.openOrders,
    required this.latestOrders,
  });

  factory OrderDashboardDto.fromJson(Json json) => _$OrderDashboardDtoFromJson(json);

  final DashboardWalletDto wallet;
  final OrderCountsDto counts;
  final int openOrders;
  final List<MerchantOrderDto> latestOrders;

  OrderDashboard toDomain() => OrderDashboard(
    wallet: wallet.toDomain(),
    counts: counts.toDomain(),
    openOrders: openOrders,
    latestOrders: [for (final order in latestOrders) order.toDomain()],
  );
}

@JsonSerializable(createToJson: false)
final class DashboardWalletDto {
  const DashboardWalletDto({
    required this.balance,
    required this.reserved,
    required this.creditLimit,
    required this.available,
  });

  factory DashboardWalletDto.fromJson(Json json) => _$DashboardWalletDtoFromJson(json);

  final String balance;
  final String reserved;
  final String creditLimit;
  final String available;

  MerchantWallet toDomain() => MerchantWallet(
    balance: Money.parse(balance, accountCurrency),
    reserved: Money.parse(reserved, accountCurrency),
    creditLimit: Money.parse(creditLimit, accountCurrency),
    available: Money.parse(available, accountCurrency),
  );
}

@JsonSerializable(createToJson: false)
final class OrderCountsDto {
  const OrderCountsDto({
    required this.pending,
    required this.processing,
    required this.completed,
    required this.rejected,
  });

  factory OrderCountsDto.fromJson(Json json) => _$OrderCountsDtoFromJson(json);

  final int pending;
  final int processing;
  final int completed;
  final int rejected;

  OrderCounts toDomain() =>
      OrderCounts(pending: pending, processing: processing, completed: completed, rejected: rejected);
}
