import 'package:imei_hub/core/format/money_format.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:meta/meta.dart';

/// What the store balance can do for one checkout.
@immutable
sealed class BalanceOption {
  const BalanceOption();

  /// The line that goes with the choice, or null. [currency] is the one the checkout shows: the balance pays in USD.
  String? note(String currency) => switch (this) {
    BalanceHidden() => null,
    BalanceSignIn() => 'Sign in to pay from your store balance.',
    BalanceReopen() =>
      'This checkout was opened without your account, so it cannot be paid from your store balance. '
          'Start a new checkout while signed in to use it.',
    BalanceFrozen() =>
      'Your store balance is on hold, so it cannot be used to pay. Contact support if you have questions.',
    BalanceInsufficient(:final available, :final total) =>
      'Your balance is lower than this order: ${formatMoney(available)} available, ${formatMoney(total)} needed.',
    BalanceReady(:final total) =>
      currency == accountCurrency ? null : 'This order takes ${formatMoney(total)} from your balance.',
  };
}

/// Not offered at all.
final class BalanceHidden extends BalanceOption {
  const BalanceHidden();
}

/// The session ended: signing in again brings the balance back.
final class BalanceSignIn extends BalanceOption {
  const BalanceSignIn();
}

/// The checkout was opened without the account, so only a new one can use the balance.
final class BalanceReopen extends BalanceOption {
  const BalanceReopen();
}

/// A balance that is shown, with the amounts it is judged by.
sealed class BalanceAmounts extends BalanceOption {
  const BalanceAmounts({required this.available, required this.total});

  final Money available;

  /// What the order takes, in USD.
  final Money total;
}

/// The balance is on hold.
final class BalanceFrozen extends BalanceAmounts {
  const BalanceFrozen({required super.available, required super.total});
}

final class BalanceInsufficient extends BalanceAmounts {
  const BalanceInsufficient({required super.available, required super.total});
}

/// The balance can pay the whole order.
final class BalanceReady extends BalanceAmounts {
  const BalanceReady({required super.available, required super.total});
}

/// [wallet] is null while it is not read. A merchant's wallet never pays a retail checkout.
BalanceOption balanceOption({
  required bool balancePayable,
  required Money total,
  required bool signedIn,
  required Wallet? wallet,
}) {
  final retail = signedIn && wallet is RetailWallet ? wallet : null;
  if (!balancePayable) {
    return retail != null && retail.isEnabled ? const BalanceReopen() : const BalanceHidden();
  }
  if (!signedIn) return const BalanceSignIn();
  if (retail == null || !retail.isEnabled) return const BalanceHidden();
  final available = retail.available;
  if (retail.frozenAt != null) return BalanceFrozen(available: available, total: total);
  return available >= total
      ? BalanceReady(available: available, total: total)
      : BalanceInsufficient(available: available, total: total);
}

/// How often one tap sends a balance payment that the API is still working on.
const balanceMaxTries = 3;

/// How long to wait before the same balance payment is sent again: whole seconds from 1 to 10.
Duration balanceWait(Duration? retryAfter) {
  final seconds = ((retryAfter?.inMilliseconds ?? 1000) / 1000).ceil();
  return Duration(seconds: seconds.clamp(1, 10));
}
