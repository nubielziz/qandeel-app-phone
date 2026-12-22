import 'package:imei_hub/features/checkout/domain/checkout.dart';

/// How often a checkout is read while its payment is awaited, and for how long.
const waitInterval = Duration(seconds: 3);
const waitWindow = Duration(minutes: 2);

/// The pause between two reads once [waitWindow] is over: some payments take longer.
const waitAfterTimeOut = Duration(seconds: 15);

/// The pause after a read that failed. The wait goes on.
const waitAfterFailure = Duration(seconds: 5);

/// The pause after a `429`: what the API asks for, never less than [waitInterval].
Duration waitAfterRateLimit(Duration? retryAfter) {
  final asked = retryAfter ?? waitAfterFailure;
  return asked > waitInterval ? asked : waitInterval;
}

/// The payment is through only when the order exists.
bool isPaymentDone(Checkout checkout) => checkout.status == CheckoutStatus.paid && checkout.trackingToken != null;
