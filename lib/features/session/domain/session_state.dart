import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:meta/meta.dart';

/// What a sign-in still needs. The API gives the pending session ten minutes.
enum SignInStep { newPassword, code }

/// Who is using the app. The UI phase chooses between its big areas by this one value.
@immutable
sealed class SessionState {
  const SessionState();
}

/// The app just started and looks for a stored session.
final class SessionRestoring extends SessionState {
  const SessionRestoring();
}

/// Nobody is signed in.
final class SignedOut extends SessionState {
  const SignedOut({this.endedBy});

  /// Why the API ended the last session (expired, suspended), or null after a normal sign-out.
  final Failure? endedBy;
}

/// The password was right and one more step is open.
final class SignInPending extends SessionState {
  const SignInPending(this.step);

  final SignInStep step;
}

final class SignedIn extends SessionState {
  const SignedIn(this.account);

  final AccountProfile account;
}

/// A session is stored, but the account cannot be read right now (offline, maintenance). Nothing is lost: `restore()` tries again.
final class SessionUnreachable extends SessionState {
  const SessionUnreachable(this.failure);

  final Failure failure;
}
