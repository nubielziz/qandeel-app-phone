import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/state/build_life.dart';
import 'package:imei_hub/features/checkout/data/api_checkout_repository.dart';
import 'package:imei_hub/features/checkout/data/secure_unfinished_checkout_store.dart';
import 'package:imei_hub/features/checkout/domain/checkout.dart';
import 'package:imei_hub/features/checkout/domain/checkout_repository.dart';
import 'package:imei_hub/features/checkout/domain/payment_wait.dart';
import 'package:imei_hub/features/checkout/domain/unfinished_checkout.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

final checkoutRepositoryProvider = Provider<CheckoutRepository>(
  (ref) => ApiCheckoutRepository(ref.watch(apiClientProvider)),
);

final unfinishedCheckoutStoreProvider = Provider<UnfinishedCheckoutStore>(
  (ref) => SecureUnfinishedCheckoutStore(ref.watch(secureStoreProvider)),
);

/// Who is buying: an account's id (null for a guest) and whether it orders at its own prices. Null while the session is not
/// known. It changes with the account and its rank, not with the profile.
final checkoutBuyerProvider = Provider<({int? accountId, bool merchant})?>(
  (ref) => switch (ref.watch(sessionControllerProvider)) {
    SessionRestoring() || SessionUnreachable() => null,
    SignedIn(:final account) => (accountId: account.id, merchant: account.family.isMerchant),
    SignedOut() || SignInPending() => (accountId: null, merchant: false),
  },
);

/// The checkout this device left unfinished, known only to its owner. Watch it from the start of the app, so that another account
/// or a sign-out drops the record at once. What a screen offers is [checkoutOfferProvider].
final class UnfinishedCheckoutController extends Notifier<UnfinishedCheckout?> {
  /// Grows with every change, so that a slow first read never brings back an older record.
  int _changes = 0;

  /// The checkouts seen as opened here by a guest, for this run of the app: a later checkout replaces the record, and the
  /// order of the earlier one must still be kept when it is paid.
  final Set<String> _guestTokens = {};

  /// The checkouts opened by an account, or looked at while one was signed in, for this run of the app: their orders are
  /// never kept on the device.
  final Set<String> _accountTokens = {};

  @override
  UnfinishedCheckout? build() {
    final accountId = ref.watch(checkoutBuyerProvider.select((buyer) => buyer == null ? null : (id: buyer.accountId)));
    // An account that signs in takes the device over.
    if (accountId?.id != null) _guestTokens.clear();
    if (accountId != null) unawaited(_offer(ref, accountId.id));
    return null;
  }

  Future<void> keep(UnfinishedCheckout checkout) async {
    _changes++;
    state = checkout;
    _note(checkout);
    await _ignoringStore(() => ref.read(unfinishedCheckoutStoreProvider).keep(checkout));
  }

  /// The record of [token], or null when this device keeps none for it.
  Future<UnfinishedCheckout?> recordOf(String token) async {
    // Without a record, this is all that says after a sign-out that an account had it.
    if (ref.read(accountScopeOrNullProvider) != null) _accountTokens.add(token);
    UnfinishedCheckout? record;
    await _ignoringStore(() async {
      final kept = await ref.read(unfinishedCheckoutStoreProvider).read();
      if (kept == null || kept.token != token || !ref.mounted) return;
      _note(kept);
      record = kept;
    });
    return record;
  }

  /// Drops the record of [token], whose checkout is paid, expired or gone.
  Future<void> forget(String token) async {
    _changes++;
    if (state?.token == token) state = null;
    await _ignoringStore(() async {
      final dropped = await ref.read(unfinishedCheckoutStoreProvider).forget(token);
      if (dropped != null && ref.mounted) _note(dropped);
    });
  }

  /// Whether a guest opened the checkout of [token] here. It answers yes once, so that its order is kept once.
  bool takeGuestCheckout(String token) => _guestTokens.remove(token);

  /// Whether an account opened or looked at the checkout of [token] here.
  bool isAccountCheckout(String token) => _accountTokens.contains(token);

  /// Notes that a payment page was handed out for [token].
  Future<void> paymentStarted(String token) async {
    await _ignoringStore(() => ref.read(unfinishedCheckoutStoreProvider).markPaymentStarted(token));
    if (state case final kept? when kept.token == token) {
      _changes++;
      state = kept.withPaymentStarted();
    }
  }

  void _note(UnfinishedCheckout checkout) {
    if (checkout.ownerId != null) {
      _accountTokens.add(checkout.token);
    } else if (ref.read(checkoutBuyerProvider)?.accountId == null) {
      _guestTokens.add(checkout.token);
    }
  }

  Future<void> _offer(Ref ref, int? accountId) => _ignoringStore(() async {
    final changes = _changes;
    final store = ref.read(unfinishedCheckoutStoreProvider);
    final kept = await store.read();
    if (kept == null || !ref.mounted) return;
    _note(kept);
    if (changes != _changes) return;
    if (kept.ownerId == accountId) {
      state = kept;
    } else {
      await store.forget(kept.token);
    }
  });

  /// A secure store that fails costs only the offer to resume.
  Future<void> _ignoringStore(Future<void> Function() change) async {
    try {
      await change();
    } on Exception {
      // Nothing else depends on the record.
    }
  }
}

final unfinishedCheckoutProvider = NotifierProvider<UnfinishedCheckoutController, UnfinishedCheckout?>(
  UnfinishedCheckoutController.new,
);

/// The checkout to offer again: the one this device left unfinished, unless the shop says that it is paid. That happens without
/// the app noticing when an answer is lost, or when the app is closed while the payment page is open.
///
/// Nothing is offered before the shop has answered. When it cannot be reached, the offer stands as the device knows it.
final class CheckoutOfferController extends Notifier<UnfinishedCheckout?> with BuildLife<UnfinishedCheckout?> {
  @override
  UnfinishedCheckout? build() {
    final kept = ref.watch(unfinishedCheckoutProvider);
    if (kept == null) return null;
    final built = ref;
    void ask() => unawaited(_ask(built, kept));
    ref.refreshOnLive({'order', 'payment'}, ask);
    ask();
    // The note that a payment began does not take it off the screen.
    return stateOrNull?.token == kept.token ? kept : null;
  }

  /// Asks once more, for whoever pulls the page.
  Future<void> refresh() async {
    final kept = ref.read(unfinishedCheckoutProvider);
    if (kept != null) await _ask(ref, kept);
  }

  Future<void> _ask(Ref ref, UnfinishedCheckout kept) async {
    try {
      final checkout = await ref.read(checkoutRepositoryProvider).read(kept.token);
      if (isOver(ref)) return;
      if (isPaymentDone(checkout)) return settlePayment(ref, checkout, checkout.trackingToken!);
      state = checkout.status == CheckoutStatus.paid ? null : kept;
    } on Failure catch (failure) {
      if (isOver(ref)) return;
      if (failure case ApiFailure(status: 404 || 422)) {
        await ref.read(unfinishedCheckoutProvider.notifier).forget(kept.token);
      } else {
        state = kept;
      }
    }
  }
}

final checkoutOfferProvider = NotifierProvider.autoDispose<CheckoutOfferController, UnfinishedCheckout?>(
  CheckoutOfferController.new,
);

/// What follows a payment: orders and the wallet are read again, the record goes and the order of a guest keeps its token. Who
/// opened the checkout decides that, not who is signed in when it is paid: an account's order never stays on the device.
void settlePayment(Ref ref, Checkout checkout, String trackingToken) {
  ref.read(liveBusProvider).add(ordersChanged);
  final signedOut = ref.read(signedOutProvider);
  final orders = ref.read(guestOrdersProvider);
  final unfinished = ref.read(unfinishedCheckoutProvider.notifier);
  // Said now, before a screen can open the order by its token. A checkout the balance can pay was opened signed in.
  if (ref.read(accountScopeOrNullProvider) != null ||
      checkout.balancePayable ||
      unfinished.isAccountCheckout(checkout.token)) {
    orders.keepOut(trackingToken);
  }
  unawaited(
    unfinished.forget(checkout.token).then((_) {
      if (unfinished.takeGuestCheckout(checkout.token) && signedOut && !checkout.balancePayable) {
        orders.remember(trackingToken, label: checkout.service.name).ignore();
      }
    }),
  );
}
