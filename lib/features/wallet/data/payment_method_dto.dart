import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/media_path.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:json_annotation/json_annotation.dart';

part 'payment_method_dto.g.dart';

/// A row of `GET /store/v1/me/wallet/top-up-methods` and of `GET /client/payment-methods`. Its amounts are in the currency of
/// the accounts.
@JsonSerializable(createToJson: false)
final class PaymentMethodDto {
  const PaymentMethodDto({
    required this.id,
    required this.code,
    required this.name,
    required this.kind,
    required this.methodType,
    required this.feePercent,
    required this.feeFixed,
    required this.minAmount,
    required this.maxAmount,
    required this.holdHours,
    required this.instructions,
    required this.preset,
    required this.logoUrl,
  });

  factory PaymentMethodDto.fromJson(Json json) => _$PaymentMethodDtoFromJson(json);

  final int id;
  final String code;
  final String name;
  final String kind;
  final String methodType;
  final String feePercent;
  final String feeFixed;
  final String minAmount;
  final String maxAmount;
  final int holdHours;
  final String instructions;
  final String? preset;
  final String? logoUrl;

  PaymentMethod toDomain() => PaymentMethod(
    id: id,
    code: code,
    name: name,
    kind: wireValue(MethodKind.values, kind, MethodKind.unknown),
    type: wireValue(MethodType.values, methodType, MethodType.unknown),
    feePercent: DecimalValue.parse(feePercent),
    feeFixed: Money.parse(feeFixed, accountCurrency),
    minAmount: Money.parse(minAmount, accountCurrency),
    maxAmount: Money.parse(maxAmount, accountCurrency),
    holdHours: holdHours,
    instructions: instructions,
    logoPath: mediaPath(logoUrl),
    preset: preset,
  );
}
