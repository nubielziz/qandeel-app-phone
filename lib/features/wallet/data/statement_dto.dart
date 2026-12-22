import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/wallet/domain/statement.dart';
import 'package:json_annotation/json_annotation.dart';

part 'statement_dto.g.dart';

/// A row of `GET /store/v1/me/wallet/statement`. Its `memo` is left out on purpose.
@JsonSerializable(createToJson: false)
final class RetailStatementLineDto {
  const RetailStatementLineDto({
    required this.id,
    required this.kind,
    required this.orderId,
    required this.amount,
    required this.balanceAfter,
    required this.createdAt,
  });

  factory RetailStatementLineDto.fromJson(Json json) => _$RetailStatementLineDtoFromJson(json);

  final int id;
  final String kind;
  final int? orderId;
  final String amount;
  final String balanceAfter;
  final String createdAt;

  StatementLine toDomain() => StatementLine(
    id: id,
    kind: kind,
    memo: null,
    orderId: orderId,
    amount: Money.parse(amount, accountCurrency),
    balanceAfter: Money.parse(balanceAfter, accountCurrency),
    createdAt: parseTime(createdAt),
  );
}

/// A row of `GET /client/wallet/statement`.
@JsonSerializable(createToJson: false)
final class MerchantStatementLineDto {
  const MerchantStatementLineDto({
    required this.id,
    required this.kind,
    required this.memo,
    required this.amount,
    required this.balanceAfter,
    required this.createdAt,
  });

  factory MerchantStatementLineDto.fromJson(Json json) => _$MerchantStatementLineDtoFromJson(json);

  final int id;
  final String kind;
  final String memo;
  final String amount;
  final String balanceAfter;
  final String createdAt;

  StatementLine toDomain() => StatementLine(
    id: id,
    kind: kind,
    memo: memo.isEmpty ? null : memo,
    orderId: null,
    amount: Money.parse(amount, accountCurrency),
    balanceAfter: Money.parse(balanceAfter, accountCurrency),
    createdAt: parseTime(createdAt),
  );
}
