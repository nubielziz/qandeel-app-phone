import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:imei_hub/features/session/domain/profile_changes.dart';

/// The stored session and the account behind it.
abstract interface class SessionRepository {
  /// The signed-in account, or null when no session is stored. Throws a `Failure` when the API cannot be asked, and the refusal
  /// that ends the session, which reaches the app like that of any other call.
  Future<AccountProfile?> currentAccount();

  /// Saves the changes and returns the account as it is now.
  Future<AccountProfile> updateProfile(AccountFamily family, ProfileChanges changes);

  /// Ends the session on the server (best effort) and forgets it on the device.
  Future<void> signOut();

  /// Forgets a session the API already ended.
  Future<void> forget();
}
