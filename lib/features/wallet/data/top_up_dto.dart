import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/top_up.dart';
import 'package:json_annotation/json_annotation.dart';

part 'top_up_dto.g.dart';

/// A top-up, as a row of the list and as the detail, which also has `instructions` and `paymentUrl`. Its amounts are always in
/// the currency of the accounts.
@JsonSerializable(createToJson: false)
final class TopUpDto {
  const TopUpDto({
    required this.id,
    required this.number,
    required this.status,
    required this.amount,
    required this.fee,
    required this.netAmount,
    required this.method,
    required this.reference,
    required this.receiptUploaded,
    required this.rejectionReason,
    required this.createdAt,
    required this.creditedAt,
    this.instructions,
    this.paymentUrl,
  });

  factory TopUpDto.fromJson(Json json) => _$TopUpDtoFromJson(json);

  final int id;
  final String number;
  final String status;
  final String amount;
  final String fee;
  final String netAmount;
  final TopUpMethodDto method;
  final String? reference;
  final bool receiptUploaded;
  final String? rejectionReason;
  final String createdAt;
  final String? creditedAt;
  final String? instructions;
  final String? paymentUrl;

  TopUp toDomain() => TopUp(
    id: id,
    number: number,
    status: wireValue(TopUpStatus.values, status, TopUpStatus.unknown),
    amount: Money.parse(amount, accountCurrency),
    fee: Money.parse(fee, accountCurrency),
    netAmount: Money.parse(netAmount, accountCurrency),
    method: method.toDomain(),
    reference: reference,
    hasReceipt: receiptUploaded,
    rejectionReason: rejectionReason,
    createdAt: parseTime(createdAt),
    creditedAt: parseTimeOrNull(creditedAt),
    instructions: instructions == '' ? null : instructions,
    paymentUrl: paymentUrl,
  );
}

@JsonSerializable(createToJson: false)
final class TopUpMethodDto {
  const TopUpMethodDto({
    required this.id,
    required this.code,
    required this.name,
    required this.kind,
    required this.methodType,
  });

  factory TopUpMethodDto.fromJson(Json json) => _$TopUpMethodDtoFromJson(json);

  final int id;
  final String code;
  final String name;
  final String kind;
  final String methodType;

  TopUpMethod toDomain() => TopUpMethod(
    id: id,
    code: code,
    name: name,
    kind: wireValue(MethodKind.values, kind, MethodKind.unknown),
    type: wireValue(MethodType.values, methodType, MethodType.unknown),
  );
}
