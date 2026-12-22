import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/orders/domain/order_result.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

part 'merchant_order.freezed.dart';

/// Through which door an order came.
enum OrderSource implements WireEnum {
  dhru('dhru'),
  v1('v1'),
  portal('portal'),
  store('store'),
  admin('admin'),
  unknown('');

  const OrderSource(this.wire);

  @override
  final String wire;
}

/// How far a request to verify a result got.
enum VerificationStatus implements WireEnum {
  requested('requested'),
  accepted('accepted'),
  refunded('refunded'),
  unknown('');

  const VerificationStatus(this.wire);

  @override
  final String wire;
}

/// Why an order cannot be cancelled.
enum CancelBlock implements WireEnum {
  closed('closed'),
  notAllowed('not_allowed'),
  alreadySent('already_sent'),
  inProgress('in_progress'),
  unknown('');

  const CancelBlock(this.wire);

  @override
  final String wire;
}

/// Why a verification cannot be asked for.
enum VerifyBlock implements WireEnum {
  alreadyRequested('already_requested'),
  notAllowed('not_allowed'),
  notCompleted('not_completed'),
  windowPassed('window_passed'),
  unknown('');

  const VerifyBlock(this.wire);

  @override
  final String wire;
}

/// What happened to an order, in the words of its timeline.
enum OrderEventType implements WireEnum {
  created('created'),
  hold('hold'),
  dispatch('dispatch'),
  ack('ack'),
  accepted('accepted'),
  completed('completed'),
  settle('settle'),
  rejected('rejected'),
  release('release'),
  refund('refund'),
  retry('retry'),
  review('review'),
  reopened('reopened'),
  supplierChanged('supplier_changed'),
  verification('verification'),
  note('note'),
  paid('paid'),
  risk('risk'),
  notify('notify'),
  dispute('dispute'),
  fetch('fetch'),
  unknown('');

  const OrderEventType(this.wire);

  @override
  final String wire;
}

/// An order of a merchant, as the list and the dashboard show it.
@freezed
abstract class MerchantOrder with _$MerchantOrder {
  const factory MerchantOrder({
    required int id,
    required OrderStatus status,

    /// Null when the order has none.
    required String? imei,
    required int quantity,

    /// What was typed into the service's fields, by their keys.
    required Map<String, Object?> inputs,
    required Money unitPrice,
    required Money totalPrice,
    required int serviceId,
    required String serviceName,
    required ServiceType serviceType,
    required OrderSource source,
    required OrderResult result,
    required VerificationStatus? verificationStatus,
    required int? inputFileId,
    required bool canCancel,
    required DateTime? cancelUntil,
    required CancelBlock? cancelBlocked,
    required bool canVerify,
    required DateTime? verifyUntil,
    required VerifyBlock? verifyBlocked,
    required DateTime createdAt,
    required DateTime? completedAt,
  }) = _MerchantOrder;
}

/// An order with what its own page adds.
@freezed
abstract class MerchantOrderDetail with _$MerchantOrderDetail {
  const factory MerchantOrderDetail({
    required MerchantOrder order,

    /// The filled fields with their labels, in the service's order.
    required List<OrderAnswer> answers,
    required List<OrderEvent> events,
  }) = _MerchantOrderDetail;
}

@freezed
abstract class OrderAnswer with _$OrderAnswer {
  const factory OrderAnswer({required String key, required String label, required String value}) = _OrderAnswer;
}

@freezed
abstract class OrderEvent with _$OrderEvent {
  const factory OrderEvent({
    required int id,
    required OrderEventType type,
    required String message,
    required DateTime createdAt,
  }) = _OrderEvent;
}

/// The id of a merchant's order in the address of an order page. Null for anything else, which is then a tracking token.
int? merchantOrderId(String segment) => RegExp(r'^[1-9]\d{0,15}$').hasMatch(segment) ? int.parse(segment) : null;
