import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:meta/meta.dart';

/// What the store balance of a retail account allows now.
@immutable
final class WalletCapabilities {
  const WalletCapabilities({
    required this.show,
    required this.canAddFunds,
    required this.canPay,
    required this.frozenAt,
    required this.isNegative,
    required this.isSwitchedOff,
  });

  /// Whether the balance appears at all: switched on, or holding something.
  final bool show;

  /// Funds can be added. A hold does not stop that: a bank transfer still works.
  final bool canAddFunds;
  final bool canPay;

  /// Since when the balance is on hold, or null. The reason belongs to staff and is not known here.
  final DateTime? frozenAt;
  final bool isNegative;
  final bool isSwitchedOff;
}

WalletCapabilities walletCapabilities(RetailWallet wallet) => WalletCapabilities(
  show: wallet.isEnabled || !wallet.balance.isZero,
  canAddFunds: wallet.isEnabled,
  canPay: wallet.isEnabled && wallet.frozenAt == null && !wallet.balance.isNegative,
  frozenAt: wallet.frozenAt,
  isNegative: wallet.balance.isNegative,
  isSwitchedOff: !wallet.isEnabled,
);

/// The balance on the home screen.
@immutable
sealed class HomeBalance {
  const HomeBalance();
}

final class HomeSignedOut extends HomeBalance {
  const HomeSignedOut();
}

/// There is no balance to show: the account has none, or it could not be read.
final class HomeNoWallet extends HomeBalance {
  const HomeNoWallet();
}

final class HomeAvailable extends HomeBalance {
  const HomeAvailable(this.available, {required this.canAddFunds});

  final Money available;
  final bool canAddFunds;
}

/// What the home screen shows for a signed-in account's [wallet].
HomeBalance homeBalance(Wallet wallet) {
  switch (wallet) {
    case MerchantWallet(:final available):
      return HomeAvailable(available, canAddFunds: true);
    case RetailWallet():
      final allows = walletCapabilities(wallet);
      return allows.show ? HomeAvailable(wallet.available, canAddFunds: allows.canAddFunds) : const HomeNoWallet();
  }
}

/// About how much [usd] is in the shop's [currency], half up at the fourth decimal; null for the accounts' own currency or a
/// rate that is not above zero. Only ever an estimate, shown next to the amount itself.
Money? approximateIn(Money usd, ShopCurrency currency) {
  final DecimalValue(:units, :scale) = currency.fxRate;
  if (currency.code == accountCurrency || units <= BigInt.zero) return null;
  final product = BigInt.from(usd.units) * units;
  final divisor = BigInt.from(10).pow(scale);
  final rounded = (product.abs() + divisor ~/ BigInt.two) ~/ divisor;
  return Money.fromUnits((product.isNegative ? -rounded : rounded).toInt(), currency.code);
}
