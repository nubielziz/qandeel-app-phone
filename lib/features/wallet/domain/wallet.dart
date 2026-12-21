import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/money/money.dart';

part 'wallet.freezed.dart';

/// The balance of the signed-in account. The two families have different wallets with the same amounts.
@freezed
sealed class Wallet with _$Wallet {
  /// The store balance of a retail account.
  const factory Wallet.retail({
    required Money balance,

    /// Held for orders that are not finished.
    required Money reserved,
    required Money creditLimit,

    /// What can be spent now.
    required Money available,

    /// The shop's own switch. While it is off no money can be added or spent, but a balance that is not zero still shows.
    required bool isEnabled,

    /// Whether a method that credits by itself can be offered.
    required bool hasCardTopUps,

    /// Since when the balance is on hold, or null. The reason stays with the team.
    required DateTime? frozenAt,
    required PendingTopUps pendingTopUps,
    required TopUpLimits limits,
  }) = RetailWallet;

  /// The wallet of a merchant account.
  const factory Wallet.merchant({
    required Money balance,
    required Money reserved,
    required Money creditLimit,
    required Money available,
  }) = MerchantWallet;
}

/// Top-ups that wait for their payment or for the team.
@freezed
abstract class PendingTopUps with _$PendingTopUps {
  const factory PendingTopUps({required int count, required Money amount}) = _PendingTopUps;
}

/// What the shop allows for the next top-up.
@freezed
abstract class TopUpLimits with _$TopUpLimits {
  const factory TopUpLimits({
    /// The least and the most of one top-up; zero is no limit.
    required Money minTopUp,
    required Money maxTopUp,
    required Money maxBalance,

    /// How much the balance can still grow, with the top-ups that are pending.
    required Money room,

    /// What is left of any 24 hours.
    required int topUpsLeftToday,
    required Money amountLeftToday,
  }) = _TopUpLimits;
}
