import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/person_checks.dart';

/// The step an answer that sets a session still asks for.
enum SignInNext implements WireEnum {
  done('done'),

  /// The two-step code.
  totp('totp'),

  /// A new password in place of a temporary one.
  password('password'),
  unknown('');

  const SignInNext(this.wire);

  @override
  final String wire;
}

/// What "send the verification email again" did.
enum VerificationMail { sent, alreadyVerified }

/// What finishing a sign-up did. `alreadyFinished`: the account has a password already, so nothing is left to finish. After a
/// lost answer it can be the one just typed.
enum SignUpFinish { finished, alreadyFinished }

/// The code of a finish that came too late after its sign-in link was opened; only a new link helps.
const signUpTooOldCode = 'SIGN_UP_TOO_OLD';

/// The code of a refused password sign-in. An unknown address and a wrong password are answered alike, on purpose.
const wrongCredentialsCode = 'WRONG_CREDENTIALS';

/// An emailed link is asked for an address that holds an `@`; the API's check is the full one.
List<FieldFailure> checkLinkRequest(String email) => [
  if (!email.contains('@')) FieldFailure(field: 'email', code: email.trim().isEmpty ? 'required' : 'email_shape'),
];

/// The password form. The password is only asked for, never judged: it may be older than today's rules.
List<FieldFailure> checkSignIn(String email, String password) => [
  ...checkLinkRequest(email),
  if (password.isEmpty) const FieldFailure(field: 'password', code: 'required'),
];

/// The 6 digits of an authenticator code as typed: Arabic digits are read, spaces and dashes dropped. Null for anything else.
String? readCode(String typed) {
  final code = latinDigits(typed).replaceAll(RegExp(r'[\s\-]'), '');
  return RegExp(r'^\d{6}$').hasMatch(code) ? code : null;
}

/// The second box of a new password, named `confirm`.
List<FieldFailure> checkConfirmation(String password, String confirmation) => [
  if (password != confirmation) const FieldFailure(field: 'confirm', code: 'passwords_differ'),
];

/// The two boxes that replace a temporary password.
List<FieldFailure> checkNewPassword(String password, String confirmation) => [
  if (checkPassword(password) case final issue?) FieldFailure(field: 'password', code: issue.code),
  ...checkConfirmation(password, confirmation),
];
