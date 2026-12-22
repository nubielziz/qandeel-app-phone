import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/state/build_life.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_controller.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_state.dart';
import 'package:imei_hub/features/checkout/domain/checkout.dart';
import 'package:imei_hub/features/checkout/domain/payment_wait.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:meta/meta.dart';

/// Where the wait for a payment stands.
@immutable
sealed class PaymentWaitState {
  const PaymentWaitState();
}

/// Still asking. [failure] is why the last read failed, or null.
final class WaitingForPayment extends PaymentWaitState {
  const WaitingForPayment([this.failure]);

  final Failure? failure;

  /// What to say while the wait goes on after a failed read.
  String? get note => switch (failure) {
    null => null,
    ApiFailure(isRateLimited: true) => 'Many checks in a short time. Waiting a moment before checking again…',
    final failure => failureText(failure),
  };
}

/// Paid and the order exists.
final class PaymentReceived extends PaymentWaitState {
  const PaymentReceived(this.checkout);

  final Checkout checkout;
}

/// No confirmation in time. The order is not lost: it is still asked for now and then, and `checkAgain` waits again.
final class WaitTimedOut extends PaymentWaitState {
  const WaitTimedOut(this.reference);

  /// The start of the checkout's token, to quote to support.
  final String reference;
}

final class WaitNotFound extends PaymentWaitState {
  const WaitNotFound();
}

/// Reads a checkout until it is paid, one read at a time and only while the app is in front. After two minutes it says so and
/// asks less often, or at once when the live stream speaks of orders or payments. Coming back to the app starts the two
/// minutes again; a payment page can also be a sheet over the app, which then never was away.
final class PaymentWaitController extends Notifier<PaymentWaitState> with BuildLife<PaymentWaitState> {
  PaymentWaitController(this.token);

  final String token;

  late DateTime _until;
  Timer? _next;
  RequestCancellation? _reading;
  bool _asking = false;
  late Future<void> _record;

  @override
  PaymentWaitState build() {
    final buyer = ref.watch(checkoutBuyerProvider);
    // Read now: a later checkout may have replaced the record by the time this one is paid.
    _record = ref.read(unfinishedCheckoutProvider.notifier).recordOf(token);
    // Who is buying must be known before a payment that arrives can be kept.
    final restoring = ref.watch(sessionControllerProvider.select((session) => session is SessionRestoring));
    _next = null;
    _reading = null;
    _asking = false;
    ref.onDispose(() {
      _next?.cancel();
      _reading?.cancel();
    });
    final built = ref;
    ref.listen(appActiveProvider, (_, active) {
      if (!active) {
        _next?.cancel();
      } else if (!restoring) {
        _resume(built);
      }
    });
    if (buyer?.accountId != null) {
      // A wait that still runs asks every few seconds anyway.
      ref.refreshOnLive({'order', 'payment'}, () {
        if (!isOver(built) && state is WaitTimedOut && built.read(appActiveProvider)) unawaited(_ask(built));
      });
    }
    if (!restoring && ref.read(appActiveProvider)) {
      unawaited(
        Future.microtask(() {
          if (built.mounted) _restart(built);
        }),
      );
    }
    return const WaitingForPayment();
  }

  void checkAgain() {
    if (state is! WaitTimedOut) return;
    state = const WaitingForPayment();
    _restart(ref);
  }

  /// Asks again unless there is a final answer.
  void _resume(Ref ref) {
    if (isOver(ref) || state is PaymentReceived || state is WaitNotFound) return;
    if (state is WaitTimedOut) state = const WaitingForPayment();
    _restart(ref);
  }

  /// The two minutes are counted while the person waits, so coming back to the app starts them again.
  void _restart(Ref ref) {
    _until = ref.read(clockProvider)().add(waitWindow);
    unawaited(_ask(ref));
  }

  Future<void> _ask(Ref ref) async {
    _next?.cancel();
    if (_asking) return;
    _asking = true;
    final cancellation = _reading = RequestCancellation();
    var pause = waitInterval;
    Failure? problem;
    try {
      final checkout = await ref.read(checkoutRepositoryProvider).read(token, cancellation: cancellation);
      if (isOver(ref)) return;
      final done = isPaymentDone(checkout);
      // The record says whose order this is.
      if (done) {
        await _record;
        if (isOver(ref)) return;
      }
      _asking = false;
      if (done) {
        state = PaymentReceived(checkout);
        settlePayment(ref, checkout, checkout.trackingToken!);
        // One that already says paid stays on screen: loading it anew could only lose that.
        final open = openCheckoutProvider(token);
        if (ref.read(open.exists) && ref.read(open) is! CheckoutPaid) ref.invalidate(open);
        return;
      }
    } on Failure catch (failure) {
      if (isOver(ref)) return;
      _asking = false;
      if (failure case ApiFailure(status: 404 || 422)) {
        state = const WaitNotFound();
        unawaited(ref.read(unfinishedCheckoutProvider.notifier).forget(token));
        return;
      }
      problem = failure;
      pause = failure is ApiFailure && failure.isRateLimited
          ? waitAfterRateLimit(failure.retryAfter)
          : waitAfterFailure;
    }
    final active = ref.read(appActiveProvider);
    if (active && ref.read(clockProvider)().add(pause).isAfter(_until)) {
      if (state is! WaitTimedOut) state = WaitTimedOut(token.substring(0, math.min(8, token.length)));
      if (pause < waitAfterTimeOut) pause = waitAfterTimeOut;
    } else {
      state = problem == null ? const WaitingForPayment() : WaitingForPayment(problem);
    }
    if (active) _next = Timer(pause, () => unawaited(_ask(ref)));
  }
}

final paymentWaitProvider = NotifierProvider.autoDispose.family<PaymentWaitController, PaymentWaitState, String>(
  PaymentWaitController.new,
);
