import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/idempotency/idempotency_keys.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_state.dart';
import 'package:imei_hub/features/checkout/application/checkout_problem.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_state.dart';
import 'package:imei_hub/features/checkout/domain/balance_option.dart';
import 'package:imei_hub/features/checkout/domain/checkout.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

/// The refusals after which the checkout and the wallet may no longer be what is on screen.
const _outdatedBy = {
  ApiCodes.insufficientFunds,
  ApiCodes.walletFrozen,
  ApiCodes.walletDisabled,
  ApiCodes.rankNotAllowed,
  ApiCodes.invalidTransition,
  ApiCodes.notFound,
};

/// One open checkout: what it asks for, how it can be paid and the payment itself.
final class OpenCheckoutController extends Notifier<OpenCheckoutState> {
  OpenCheckoutController(this.token);

  final String token;

  Checkout? _checkout;
  CheckoutStart? _restart;
  Wallet? _wallet;

  /// True until the first read of the wallet has ended.
  bool _walletPending = false;

  /// A payment page was handed out, now or in an earlier run of the app: the money can arrive after the price lock ends.
  /// It is a fact about the token, not about who is signed in, so a rebuild keeps it.
  bool _paying = false;
  PaymentChoice? _picked;
  Set<ConsentPurpose> _ticked = {};
  Set<ConsentPurpose> _unticked = {};
  bool _marketing = false;

  /// The consents already recorded, so that they are sent once.
  String? _recorded;
  PaymentProgress _payment = const PaymentIdle();
  CheckoutProblem? _problem;
  RequestCancellation? _reading;
  Timer? _expiry;
  bool _expiryRead = false;
  late IdempotencyKeys _gatewayKeys;
  late IdempotencyKeys _balanceKeys;

  @override
  OpenCheckoutState build() {
    final buyer = ref.watch(checkoutBuyerProvider);
    _checkout = null;
    _restart = null;
    _wallet = null;
    _walletPending = false;
    _picked = null;
    _ticked = {};
    _unticked = {};
    _marketing = false;
    _recorded = null;
    _payment = const PaymentIdle();
    _problem = null;
    _reading = null;
    _expiry = null;
    _expiryRead = false;
    _gatewayKeys = IdempotencyKeys();
    _balanceKeys = IdempotencyKeys();
    ref.onDispose(() {
      _reading?.cancel();
      _expiry?.cancel();
    });
    if (buyer == null) {
      return switch (ref.watch(sessionControllerProvider)) {
        SessionUnreachable(:final failure) => CheckoutLoadFailed(failure),
        _ => const CheckoutLoading(),
      };
    }
    if (buyer.accountId != null && !buyer.merchant) {
      _walletPending = true;
      ref.listen(walletProvider, (_, next) {
        // A read that is under way changes nothing of what the last one said.
        if (next is AsyncLoading) return;
        _walletPending = false;
        _wallet = next.value;
        _emit();
      }, fireImmediately: true);
    }
    unawaited(_start(ref));
    return const CheckoutLoading();
  }

  void retry() {
    if (ref.read(sessionControllerProvider) is SessionUnreachable) {
      unawaited(ref.read(sessionControllerProvider.notifier).restore());
    } else {
      ref.invalidateSelf();
    }
  }

  void accept(ConsentPurpose purpose, bool accepted) {
    accepted ? _ticked.add(purpose) : _ticked.remove(purpose);
    _unticked.remove(purpose);
    _emit();
  }

  void setMarketing(bool marketing) {
    _marketing = marketing;
    _emit();
  }

  void choose(PaymentChoice choice) {
    _picked = choice;
    _problem = null;
    _emit();
  }

  /// Records the consents and pays the way that is chosen. A second tap while it runs does nothing.
  Future<void> pay() async {
    final ref = this.ref;
    final open = state;
    if (open is! CheckoutOpen || open.payment is PaymentSending) return;
    final choice = open.choice;
    if (choice == null) return;
    _unticked = {
      for (final purpose in open.checkout.consent.missing)
        if (!_ticked.contains(purpose)) purpose,
    };
    if (_unticked.isNotEmpty) return _emit();
    // What was paid with stays chosen, whatever the wallet says later.
    _picked = choice;
    final before = _payment;
    _payment = const PaymentSending();
    _problem = null;
    _emit();
    try {
      await _recordConsents(ref, open.checkout);
      if (!ref.mounted) return;
      switch (choice) {
        case GatewayChoice(:final code):
          await _payAtGateway(ref, code);
        case BalanceChoice():
          await _payFromBalance(ref, open.checkout);
      }
    } on Failure catch (failure) {
      if (!ref.mounted) return;
      _payment = before;
      _problem = _refusal(failure, choice);
      _emit();
      if (failure.code == ApiCodes.rankNotAllowed) {
        // A new rank rebuilds this controller into the merchant's state.
        await ref.read(sessionControllerProvider.notifier).reloadAccount();
        if (!ref.mounted) return;
      }
      if ((failure is ApiFailure && _outdatedBy.contains(failure.code)) ||
          (choice is BalanceChoice && failure is InvalidResponseFailure)) {
        if (_wallet != null) unawaited(ref.read(walletProvider.notifier).refresh());
        await _read(ref);
      }
    }
  }

  /// Opens the page of the payment that waits, without starting another one.
  Future<void> openPaymentPage() async {
    final ref = this.ref;
    if (_payment case PaymentPage(:final address)) await _open(ref, address);
  }

  Future<void> _recordConsents(Ref ref, Checkout checkout) async {
    final purposes = [
      ...checkout.consent.missing,
      if (_marketing &&
          !checkout.consent.requiredPurposes.contains(ConsentPurpose.marketing) &&
          !checkout.consent.granted.contains(ConsentPurpose.marketing))
        ConsentPurpose.marketing,
    ];
    final signature = purposes.map((purpose) => purpose.wire).join(',');
    if (purposes.isEmpty || signature == _recorded) return;
    final consent = await ref.read(checkoutRepositoryProvider).grantConsents(token, purposes);
    if (!ref.mounted) return;
    _recorded = signature;
    _checkout = _checkout?.copyWith(consent: consent);
  }

  Future<void> _payAtGateway(Ref ref, String gateway) async {
    final returnUrl = ref.read(appLinksProvider).paymentReturnAddress(token);
    final page = await _gatewayKeys.guard(
      {'gateway': gateway, 'returnUrl': '$returnUrl'},
      (key) =>
          ref.read(checkoutRepositoryProvider).pay(token, gateway: gateway, returnUrl: returnUrl, idempotencyKey: key),
    );
    if (!ref.mounted) return;
    final address = Uri.tryParse(page);
    // A payment page is never opened over an address that is not encrypted.
    if (address == null || address.scheme != 'https') throw const InvalidResponseFailure();
    _paying = true;
    // Noted before the app is left for the page.
    await ref.read(unfinishedCheckoutProvider.notifier).paymentStarted(token);
    if (!ref.mounted) return;
    await _open(ref, address);
  }

  Future<void> _open(Ref ref, Uri address) async {
    var opened = false;
    try {
      opened = await ref.read(externalLauncherProvider).openInBrowserTab(address);
    } on Exception {
      // The person can try again with the address that is kept.
    }
    if (!ref.mounted) return;
    _payment = PaymentPage(address, opened: opened);
    _emit();
  }

  Future<void> _payFromBalance(Ref ref, Checkout opened) async {
    var renewed = false;
    for (var sent = 1; ; sent++) {
      try {
        final order = await _balanceKeys.guard(
          null,
          (key) => ref.read(checkoutRepositoryProvider).payFromBalance(token, idempotencyKey: key),
        );
        if (!ref.mounted) return;
        _show(ref, (_checkout ?? opened).copyWith(status: CheckoutStatus.paid, trackingToken: order));
        return;
      } on ApiFailure catch (failure) {
        if (!ref.mounted) return;
        if (failure.code == ApiCodes.idempotencyKeyReused && !renewed) {
          renewed = true;
        } else if (failure.code == ApiCodes.idempotencyInProgress && sent < balanceMaxTries) {
          await Future<void>.delayed(balanceWait(failure.retryAfter));
          if (!ref.mounted) return;
        } else {
          rethrow;
        }
      }
    }
  }

  CheckoutProblem _refusal(Failure failure, PaymentChoice choice) {
    final reference = failureReference(failure);
    CheckoutProblem say(String message, [CheckoutWayOut? wayOut]) =>
        CheckoutProblem(message, reference: reference, wayOut: wayOut);
    final api = failure is ApiFailure ? failure : null;
    if (choice is BalanceChoice) {
      if (api?.isUnauthorized ?? false) {
        return say('Sign in to pay from your balance. Your session may have ended.', CheckoutWayOut.signIn);
      }
      if (api?.code == 'FORBIDDEN') {
        return say(
          'This checkout was opened by another account or as a guest, so it cannot be paid from your balance. '
          'Start a new checkout while signed in to use it.',
          CheckoutWayOut.reopen,
        );
      }
      if (api?.code == ApiCodes.rankNotAllowed) {
        return say(
          'Your account orders at its own prices and pays from its wallet, so it cannot pay through the shop checkout. '
          'Open the service page to order it there.',
        );
      }
    }
    if (api?.field('gateway') case final gateway?) {
      return say(
        gateway.code == 'out_of_range'
            ? 'This payment method does not accept this amount. Choose another one.'
            : 'This payment method is not available for this order. Choose another one.',
      );
    }
    if (api != null && api.fields.any((error) => error.field.startsWith('consent'))) {
      return say('Please accept the required terms before paying.');
    }
    return switch (failure.code) {
      ApiCodes.insufficientFunds => say(
        'Your store balance is lower than the total of this order. Add funds, or pay another way.',
        CheckoutWayOut.addFunds,
      ),
      ApiCodes.invalidTransition => say('This checkout was already paid or has expired. We are reloading it.'),
      ApiCodes.accountSuspended => say(
        'We cannot take a payment for this order. Please contact support.',
        CheckoutWayOut.support,
      ),
      ApiCodes.gatewayError => say(
        'We could not start the payment with the provider, so you were not charged. '
        'Try again in a moment or choose another payment method.',
      ),
      ApiCodes.maintenance => say(
        withMaintenanceEnd(
          'Payments are temporarily unavailable because of maintenance. Please try again soon.',
          failure,
        ),
      ),
      _ => say(failureText(failure)),
    };
  }

  Future<void> _start(Ref ref) async {
    // Without the record there is no "start again" and no memory of an earlier payment page.
    final kept = await ref.read(unfinishedCheckoutProvider.notifier).recordOf(token);
    if (!ref.mounted) return;
    if (kept != null) {
      _restart = (slug: kept.slug, quantity: kept.quantity);
      _paying = _paying || kept.paymentStarted;
    }
    await _read(ref);
  }

  /// Reads the checkout. A failure keeps what is on screen.
  Future<void> _read(Ref ref) async {
    _reading?.cancel();
    final cancellation = _reading = RequestCancellation();
    try {
      final checkout = await ref.read(checkoutRepositoryProvider).read(token, cancellation: cancellation);
      if (!ref.mounted || cancellation.isCancelled) return;
      _show(ref, checkout);
    } on Failure catch (failure) {
      if (!ref.mounted || cancellation.isCancelled) return;
      if (failure case ApiFailure(status: 404 || 422)) {
        _expiry?.cancel();
        _checkout = null;
        state = const CheckoutNotFound();
        unawaited(ref.read(unfinishedCheckoutProvider.notifier).forget(token));
      } else if (_checkout == null) {
        state = CheckoutLoadFailed(failure);
      }
    }
  }

  void _show(Ref ref, Checkout checkout) {
    final settled = _checkout?.status == CheckoutStatus.paid && _checkout?.trackingToken != null;
    _checkout = checkout;
    switch (checkout.status) {
      case CheckoutStatus.paid:
        _reading?.cancel();
        _expiry?.cancel();
        state = CheckoutPaid(checkout);
        // The record stays until the order exists: it says who the order's token belongs to.
        if (checkout.trackingToken case final order? when !settled) settlePayment(ref, checkout, order);
      case CheckoutStatus.expired:
        _expiry?.cancel();
        _emit();
      case CheckoutStatus.open || CheckoutStatus.unknown:
        _arm(ref, checkout.expiresAt);
        _emit();
    }
  }

  /// Reads once more when the price lock ends; the API decides what that means.
  void _arm(Ref ref, DateTime expiresAt) {
    if (_expiryRead || (_expiry?.isActive ?? false)) return;
    final left = expiresAt.difference(ref.read(clockProvider)());
    _expiry = Timer(left.isNegative ? Duration.zero : left, () {
      _expiryRead = true;
      unawaited(_read(ref));
    });
  }

  CheckoutStart? _again(Checkout checkout) =>
      _restart == null ? null : (slug: _restart!.slug, quantity: checkout.quantity);

  void _emit() {
    final checkout = _checkout;
    if (checkout == null || checkout.status == CheckoutStatus.paid) return;
    // A payment on its way may still get its page, so the end of the lock waits for its answer.
    if (checkout.status == CheckoutStatus.expired && _payment is! PaymentSending) return _lockEnded(checkout);
    final buyer = ref.read(checkoutBuyerProvider);
    if (buyer?.merchant ?? false) {
      state = CheckoutForMerchant(checkout);
      return;
    }
    // Without the wallet there is no telling which ways to pay there are.
    if (_walletPending) return;
    final balance = balanceOption(
      balancePayable: checkout.balancePayable,
      total: checkout.usd.gross,
      signedIn: buyer?.accountId != null,
      wallet: _wallet,
    );
    final gateways = [for (final method in checkout.paymentMethods) method.code];
    final gateway = gateways.isEmpty ? null : GatewayChoice(gateways.first);
    // The default is taken once: later the balance can only drop out, never push a gateway aside.
    _picked ??= balance is BalanceReady ? const BalanceChoice() : gateway;
    final choice = switch (_picked) {
      BalanceChoice() when balance is BalanceReady => _picked,
      GatewayChoice(:final code) when gateways.contains(code) => _picked,
      _ => gateway ?? (balance is BalanceReady ? const BalanceChoice() : null),
    };
    state = CheckoutOpen(
      checkout: checkout,
      balance: balance,
      choice: choice,
      accepted: {...checkout.consent.granted, ..._ticked},
      marketing: _marketing,
      unticked: Set.unmodifiable(_unticked),
      payment: _payment,
      problem: _problem,
      restart: _again(checkout),
    );
  }

  /// After a payment page the API's "expired" is not the end: a late confirmation still makes the order, so the record stays.
  void _lockEnded(Checkout checkout) {
    if (_paying) {
      final page = switch (_payment) {
        final PaymentPage page => page,
        _ => null,
      };
      state = CheckoutAwaitingPayment(checkout, payment: page, restart: _again(checkout));
    } else if (state is! CheckoutExpired) {
      state = CheckoutExpired(checkout, restart: _again(checkout));
      unawaited(ref.read(unfinishedCheckoutProvider.notifier).forget(token));
    }
  }
}

final openCheckoutProvider = NotifierProvider.autoDispose.family<OpenCheckoutController, OpenCheckoutState, String>(
  OpenCheckoutController.new,
);
