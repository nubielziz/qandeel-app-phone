import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_state.dart';
import 'package:imei_hub/features/checkout/application/checkout_problem.dart';
import 'package:imei_hub/features/checkout/domain/balance_option.dart';
import 'package:imei_hub/features/checkout/domain/checkout.dart';
import 'package:meta/meta.dart';

/// How the buyer pays.
@immutable
sealed class PaymentChoice {
  const PaymentChoice();
}

final class BalanceChoice extends PaymentChoice {
  const BalanceChoice();
}

final class GatewayChoice extends PaymentChoice {
  const GatewayChoice(this.code);

  final String code;

  @override
  bool operator ==(Object other) => other is GatewayChoice && other.code == code;

  @override
  int get hashCode => code.hashCode;
}

/// Where a payment of this checkout stands.
@immutable
sealed class PaymentProgress {
  const PaymentProgress();
}

final class PaymentIdle extends PaymentProgress {
  const PaymentIdle();
}

/// The consents and the payment are on their way.
final class PaymentSending extends PaymentProgress {
  const PaymentSending();
}

/// A payment waits at the gateway: watch `paymentWaitProvider` for the result. Paying again starts another one.
final class PaymentPage extends PaymentProgress {
  const PaymentPage(this.address, {required this.opened});

  final Uri address;

  /// False when the browser tab did not open: `openPaymentPage` tries again without a second payment.
  final bool opened;
}

/// A checkout that was opened.
@immutable
sealed class OpenCheckoutState {
  const OpenCheckoutState();
}

final class CheckoutLoading extends OpenCheckoutState {
  const CheckoutLoading();
}

final class CheckoutLoadFailed extends OpenCheckoutState {
  const CheckoutLoadFailed(this.failure);

  final Failure failure;
}

final class CheckoutNotFound extends OpenCheckoutState {
  const CheckoutNotFound();
}

/// A merchant account cannot pay here: it orders at its own price.
final class CheckoutForMerchant extends OpenCheckoutState {
  const CheckoutForMerchant(this.checkout);

  final Checkout checkout;
}

/// Paid. While [Checkout.trackingToken] is null the order is being created: watch `paymentWaitProvider`.
final class CheckoutPaid extends OpenCheckoutState {
  const CheckoutPaid(this.checkout);

  final Checkout checkout;
}

/// The price lock ended after a payment page was handed out. The money can still arrive, so nothing more is paid here: watch
/// `paymentWaitProvider` for how it ends.
final class CheckoutAwaitingPayment extends OpenCheckoutState {
  const CheckoutAwaitingPayment(this.checkout, {required this.payment, required this.restart});

  final Checkout checkout;

  /// The page to open again, or null when it was handed out before this state was built.
  final PaymentPage? payment;

  /// What starts the same purchase again; null while the service is looked up, when that failed and when it is not on sale.
  /// Offer it only once the wait has timed out: earlier it invites a second payment.
  final CheckoutStart? restart;
}

final class CheckoutExpired extends OpenCheckoutState {
  const CheckoutExpired(this.checkout, {required this.restart});

  final Checkout checkout;

  /// What starts the same purchase again; null while the service is looked up, when that failed and when it is not on sale.
  final CheckoutStart? restart;
}

final class CheckoutOpen extends OpenCheckoutState {
  const CheckoutOpen({
    required this.checkout,
    required this.balance,
    required this.choice,
    required this.accepted,
    required this.marketing,
    required this.unticked,
    required this.payment,
    required this.paymentStarted,
    required this.problem,
    required this.restart,
  });

  final Checkout checkout;
  final BalanceOption balance;

  /// Null when there is no way to pay at all.
  final PaymentChoice? choice;

  /// The required agreements that are ticked or already given.
  final Set<ConsentPurpose> accepted;
  final bool marketing;

  /// The required agreements still to tick, after a try to pay without them.
  final Set<ConsentPurpose> unticked;
  final PaymentProgress payment;

  /// A payment page was already handed out, now or in an earlier run of the app, so its money may be on the way: show
  /// `paymentWaitProvider` first and offer to pay again only after `WaitTimedOut`.
  final bool paymentStarted;
  final CheckoutProblem? problem;

  /// What opens a new checkout for the same purchase. It is there when [balance] or [problem] says to open one, unless the
  /// service is no longer on sale.
  final CheckoutStart? restart;
}
