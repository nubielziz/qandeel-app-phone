import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/features/auth/domain/link_exchange.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';

/// The calls that sign a person in, up or back into an account. Every method throws only a `Failure`.
///
/// A `humanToken` works once. Signing out and reading the account belong to the session.
abstract interface class AuthRepository {
  /// Signs in with a password. A refusal of the two has the code [wrongCredentialsCode].
  Future<SignInNext> signIn({required String email, required String password, required String humanToken});

  /// The two-step code of a pending sign-in. A wrong one has the field code `wrong_code` on `code`.
  Future<void> submitCode(String code, {required RequestCancellation cancellation});

  /// Replaces the temporary password of a pending sign-in.
  Future<SignInNext> changeTemporaryPassword(String password, {required RequestCancellation cancellation});

  /// Mails a sign-in link; the answer is the same for every address.
  Future<void> requestSignInLink(String email, {required String humanToken});

  /// Mails a link that sets a password; the answer is the same for every address.
  Future<void> requestPasswordLink(String email, {required String humanToken});

  /// Mails the link that makes an account; the answer is the same for every address.
  Future<void> signUp(
    PersonDetails details, {
    required String email,
    required String password,
    required String humanToken,
  });

  /// Spends a sign-in link and opens its session.
  Future<LinkExchange> exchangeSignInLink(
    String token, {
    required bool claimGuestOrders,
    required RequestCancellation cancellation,
  });

  /// Finishes the signed-in account that has no password yet.
  Future<void> finishSignUp(
    PersonDetails details, {
    required String password,
    required RequestCancellation cancellation,
  });

  /// Sets the password of a reset or invitation link. It signs nobody in and ends every session of the account.
  Future<void> setPassword(String token, String password);

  /// Confirms the address of a verification link. It signs nobody in.
  Future<void> verifyEmail(String token);

  /// Mails the signed-in merchant a new verification link.
  Future<void> resendVerification({required RequestCancellation cancellation});
}
