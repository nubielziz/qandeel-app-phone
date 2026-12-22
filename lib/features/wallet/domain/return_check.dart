import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/wallet/domain/top_up.dart';
import 'package:meta/meta.dart';

/// How the check of a top-up stands, after its payment page was opened.
@immutable
sealed class ReturnCheck {
  const ReturnCheck();

  /// Nothing is read any more.
  bool get isOver => this is! AwaitingPayment && this is! PaymentInReview && this is! CheckTimedOut;
}

final class AwaitingPayment extends ReturnCheck {
  const AwaitingPayment();
}

final class PaymentInReview extends ReturnCheck {
  const PaymentInReview();
}

final class PaymentCredited extends ReturnCheck {
  const PaymentCredited(this.arrived);

  final Money arrived;
}

final class PaymentRejected extends ReturnCheck {
  const PaymentRejected(this.reason);

  /// Written by staff: shown as plain text.
  final String? reason;
}

final class PaymentCancelled extends ReturnCheck {
  const PaymentCancelled();
}

/// [returnCheckWindow] is over and the top-up is still open. It is read now and then, so an answer can still follow.
final class CheckTimedOut extends ReturnCheck {
  const CheckTimedOut();
}

final class TopUpNotAvailable extends ReturnCheck {
  const TopUpNotAvailable();
}

ReturnCheck returnCheckOf(TopUp topUp) => switch (topUp.status) {
  TopUpStatus.inReview => const PaymentInReview(),
  TopUpStatus.credited => PaymentCredited(topUp.netAmount),
  TopUpStatus.rejected => PaymentRejected(topUp.rejectionReason),
  TopUpStatus.cancelled => const PaymentCancelled(),
  TopUpStatus.awaitingPayment || TopUpStatus.unknown => const AwaitingPayment(),
};

/// How long the top-up is followed closely.
const returnCheckWindow = Duration(minutes: 2);

/// The wait before the next read: longer once nothing is expected soon, and never shorter than the API's `Retry-After`.
Duration returnCheckDelay(ReturnCheck check, {Duration? retryAfter}) {
  final usual = Duration(seconds: check is AwaitingPayment ? 5 : 15);
  return retryAfter != null && retryAfter > usual ? retryAfter : usual;
}
