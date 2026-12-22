import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:meta/meta.dart';

/// Who may open a retail checkout.
@immutable
sealed class CheckoutAccess {
  const CheckoutAccess();
}

/// The session is not known yet: still being read, or unreachable ([failure]). This is not "signed out".
final class AccessUndecided extends CheckoutAccess {
  const AccessUndecided(this.failure);

  final Failure? failure;
}

/// Sign in first.
final class AccessNeedsSignIn extends CheckoutAccess {
  const AccessNeedsSignIn();
}

/// Buy without an account: email and country are asked.
final class AccessGuest extends CheckoutAccess {
  const AccessGuest();
}

/// A retail account: its email is used as it is, and its country when it has one.
final class AccessAccount extends CheckoutAccess {
  const AccessAccount({required this.email, required this.country});

  final String email;
  final String? country;
}

/// A merchant orders at its own price through its own order form, never through this checkout.
final class AccessMerchant extends CheckoutAccess {
  const AccessMerchant();
}

/// [guestCheckout] is true only when both this build and the shop allow it.
CheckoutAccess checkoutAccess(SessionState session, {required bool guestCheckout}) => switch (session) {
  SessionRestoring() => const AccessUndecided(null),
  SessionUnreachable(:final failure) => AccessUndecided(failure),
  SignedOut() || SignInPending() => guestCheckout ? const AccessGuest() : const AccessNeedsSignIn(),
  SignedIn(:final account) =>
    account.family.isMerchant
        ? const AccessMerchant()
        : AccessAccount(email: account.email, country: account.country.isEmpty ? null : account.country),
};
