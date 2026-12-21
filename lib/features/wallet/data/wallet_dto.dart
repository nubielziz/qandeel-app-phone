import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:json_annotation/json_annotation.dart';

part 'wallet_dto.g.dart';

/// `GET /store/v1/me/wallet`.
@JsonSerializable(createToJson: false)
final class RetailWalletDto {
  const RetailWalletDto({
    required this.enabled,
    required this.cardTopUps,
    required this.currency,
    required this.balance,
    required this.reserved,
    required this.creditLimit,
    required this.available,
    required this.frozen,
    required this.pendingTopUps,
    required this.limits,
  });

  factory RetailWalletDto.fromJson(Json json) => _$RetailWalletDtoFromJson(json);

  final bool enabled;
  final bool cardTopUps;
  final String currency;
  final String balance;
  final String reserved;
  final String creditLimit;
  final String available;
  final WalletHoldDto? frozen;
  final PendingTopUpsDto pendingTopUps;
  final TopUpLimitsDto limits;

  Wallet toDomain() => Wallet.retail(
    balance: Money.parse(balance, currency),
    reserved: Money.parse(reserved, currency),
    creditLimit: Money.parse(creditLimit, currency),
    available: Money.parse(available, currency),
    isEnabled: enabled,
    hasCardTopUps: cardTopUps,
    frozenAt: parseTimeOrNull(frozen?.at),
    pendingTopUps: PendingTopUps(count: pendingTopUps.count, amount: Money.parse(pendingTopUps.amount, currency)),
    limits: TopUpLimits(
      minTopUp: Money.parse(limits.minTopUp, currency),
      maxTopUp: Money.parse(limits.maxTopUp, currency),
      maxBalance: Money.parse(limits.maxBalance, currency),
      room: Money.parse(limits.room, currency),
      topUpsLeftToday: limits.topUpsLeftToday,
      amountLeftToday: Money.parse(limits.amountLeftToday, currency),
    ),
  );
}

@JsonSerializable(createToJson: false)
final class WalletHoldDto {
  const WalletHoldDto({required this.at});

  factory WalletHoldDto.fromJson(Json json) => _$WalletHoldDtoFromJson(json);

  final String at;
}

@JsonSerializable(createToJson: false)
final class PendingTopUpsDto {
  const PendingTopUpsDto({required this.count, required this.amount});

  factory PendingTopUpsDto.fromJson(Json json) => _$PendingTopUpsDtoFromJson(json);

  final int count;
  final String amount;
}

@JsonSerializable(createToJson: false)
final class TopUpLimitsDto {
  const TopUpLimitsDto({
    required this.minTopUp,
    required this.maxTopUp,
    required this.maxBalance,
    required this.room,
    required this.topUpsLeftToday,
    required this.amountLeftToday,
  });

  factory TopUpLimitsDto.fromJson(Json json) => _$TopUpLimitsDtoFromJson(json);

  final String minTopUp;
  final String maxTopUp;
  final String maxBalance;
  final String room;
  final int topUpsLeftToday;
  final String amountLeftToday;
}

/// `GET /client/wallet`.
@JsonSerializable(createToJson: false)
final class MerchantWalletDto {
  const MerchantWalletDto({
    required this.balance,
    required this.reserved,
    required this.creditLimit,
    required this.available,
  });

  factory MerchantWalletDto.fromJson(Json json) => _$MerchantWalletDtoFromJson(json);

  final String balance;
  final String reserved;
  final String creditLimit;
  final String available;

  Wallet toDomain() => Wallet.merchant(
    balance: Money.parse(balance, accountCurrency),
    reserved: Money.parse(reserved, accountCurrency),
    creditLimit: Money.parse(creditLimit, accountCurrency),
    available: Money.parse(available, accountCurrency),
  );
}
