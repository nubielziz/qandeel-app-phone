import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/field_issue.dart';

part 'security.freezed.dart';

/// What an authenticator app needs to add the account. A secret: it lives in memory only and is never printed.
@Freezed(toStringOverride: false)
abstract class TwoFactorSetup with _$TwoFactorSetup {
  const factory TwoFactorSetup({
    /// The key to type into the app.
    required String secret,

    /// The `otpauth` address that opens the app with the key.
    required String otpauthUrl,

    /// The QR code of that address, as the text of an SVG picture.
    required String qrSvg,
  }) = _TwoFactorSetup;
}

/// What stands in the way of a password change, by field; empty when nothing does. The API judges the new password itself.
Map<String, FieldIssue> passwordProblems({
  required String current,
  required String next,
  required String confirmation,
}) => {
  if (current.isEmpty) 'currentPassword': const FieldIssue('required'),
  if (next.isEmpty)
    'newPassword': const FieldIssue('required')
  else if (next != confirmation)
    'confirm': const FieldIssue('passwords_differ'),
};

/// A code of an authenticator app as it is sent: Latin digits without spaces.
String normalizeCode(String typed) => latinDigits(typed).replaceAll(RegExp(r'\s'), '');

/// `code_shape` unless [code] is six digits.
FieldIssue? checkCode(String code) => RegExp(r'^\d{6}$').hasMatch(code) ? null : const FieldIssue('code_shape');
