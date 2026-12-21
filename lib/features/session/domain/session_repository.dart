import 'package:imei_hub/features/session/domain/account_profile.dart';

/// The stored session and the account behind it.
abstract interface class SessionRepository {
  /// The signed-in account, or null when there is no usable session. Throws a `Failure` when the API cannot be asked.
  Future<AccountProfile?> currentAccount();

  /// Ends the session on the server (best effort) and forgets it on the device.
  Future<void> signOut();

  /// Forgets a session the API already ended.
  Future<void> forget();
}
