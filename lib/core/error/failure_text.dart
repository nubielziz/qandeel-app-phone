import 'package:imei_hub/core/error/failure.dart';

const _generalSentence = 'Something went wrong. Please try again.';
const _generalFieldSentence = 'Check this field.';

/// One sentence per code of a whole refusal: the API's codes and the app's own failures.
const _codeSentences = {
  'UNAUTHORIZED': 'Please sign in to continue.',
  'WRONG_CREDENTIALS': 'The email or password is incorrect.',
  'SIGN_UP_TOO_OLD': 'Ask for a new sign-in link, open it and finish within an hour.',
  'INSUFFICIENT_FUNDS': 'Your balance is too low for this order. Add funds and try again.',
  'ACCOUNT_SUSPENDED': 'This account cannot be used right now. Please contact support.',
  'RANK_NOT_ALLOWED': 'This part is not available for your account.',
  'CSRF_FAILED': 'Your session could not be confirmed. Try again.',
  'IP_NOT_ALLOWED': 'Access from your network is not allowed.',
  'TURNSTILE_FAILED': 'The anti-bot check failed. Try again.',
  'NOT_FOUND': 'We could not find what you were looking for.',
  'FORBIDDEN': 'You do not have access to this.',
  'ALREADY_SENT': 'This order was already sent for processing and can no longer be changed.',
  'CONFLICT': 'This changed in the meantime. Try again.',
  'DUPLICATE_ORDER': 'You already have an open order for this service and input.',
  'IDEMPOTENCY_IN_PROGRESS': 'Your request is still being processed. Wait a moment.',
  'IDEMPOTENCY_KEY_REUSED': 'This request changed while it was being sent. Try again.',
  'WALLET_FROZEN': 'Your store balance is on hold, so it cannot be used for this right now. Please contact support.',
  'WALLET_DISABLED': 'The store balance cannot be used right now.',
  'INVALID_TRANSITION': 'This action is not possible in the current state.',
  'ORDER_NOT_COMPLETED': 'This is only possible once the order is completed.',
  'ORDER_NOT_OPEN': 'This order is no longer open.',
  'PRICE_CHANGED': 'The price changed since you last saw it. Review the new price.',
  'SERVICE_DISABLED': 'This service is temporarily unavailable.',
  'TWOFA_ALREADY_ENABLED': 'Two-step verification is already on.',
  'TWOFA_NOT_ENABLED': 'Two-step verification is not on.',
  'TOKEN_INVALID': 'This link is invalid or has expired. Request a new one.',
  'PAYLOAD_TOO_LARGE': 'The file or request is too large.',
  'UNSUPPORTED_MEDIA_TYPE': 'This file type is not supported.',
  'INVALID_IMEI': 'Enter a valid 15-digit IMEI.',
  'VALIDATION_FAILED': 'Some fields need your attention.',
  'WEAK_PASSWORD': 'Choose a stronger password.',
  'RATE_LIMITED': 'Too many attempts. Please wait and try again.',
  'GATEWAY_ERROR': 'The payment provider did not respond. Try again in a moment.',
  'UNAVAILABLE': 'This is temporarily unavailable. Try again in a moment.',
  'MAINTENANCE': 'We are doing scheduled maintenance. Please try again soon.',
  'BAD_REQUEST': 'The request could not be read. Try again.',
  'DATABASE_UNAVAILABLE': 'Our service is temporarily unavailable. Try again in a moment.',
  'INTERNAL_ERROR': 'Something went wrong on our side. Try again in a moment.',
  'NETWORK_ERROR': 'Could not reach the server. Check your connection and try again.',
  'INVALID_RESPONSE': 'The server sent an unexpected answer. Try again in a moment.',
  'STORAGE_ERROR': 'The secure storage of this device cannot be opened. Unlock the device and try again.',
  'CANCELLED': 'The request was cancelled.',
  'TICKET_RESOLVED': 'This ticket is closed. Open a new ticket if you still need help.',
  'TICKET_LIMIT': 'You have sent several tickets in the last hour. Please wait before sending another.',
  'EXPORT_TOO_LARGE': 'There are too many orders for one file. Narrow the filters and try again.',
  'PASSWORD_NOT_SET': 'You have no password yet. Create one with the link we email you.',
  'TWOFA_UNAVAILABLE': 'Two-step verification needs a confirmed email address and a password.',
};

/// One sentence per code of a field: the API's field codes and the codes of the app's own checks.
const _fieldSentences = {
  'required': 'This field is required.',
  'invalid_type': 'This value is not valid.',
  'too_small': 'This value is too short or too small.',
  'too_big': 'This value is too long or too large.',
  'invalid_string': 'This value is not in the right format.',
  'invalid_format': 'This value is not in the right format.',
  'invalid_value': 'Choose one of the offered values.',
  'invalid_enum_value': 'Choose one of the offered values.',
  'invalid_option': 'Choose one of the offered options.',
  'unrecognized_keys': 'This value is not accepted.',
  'custom': 'This value is not valid.',
  'not_account_email': 'Use the email of the account you are signed in with.',
  'WEAK_PASSWORD':
      'Use 10–128 characters, at least 5 different ones, no common words, sequences, or parts of your name or email.',
  'INVALID_IMEI': 'Enter a valid 15-digit IMEI (the last digit is a check digit).',
  'too_many_imeis': 'Enter at most 30 IMEIs.',
  'duplicate_imei': 'An IMEI of this list appears more than once.',
  'invalid_imeisv': 'This IMEISV is not valid: it must be 16 digits.',
  'invalid_serial': 'This serial number is not valid: 5 to 30 letters and digits.',
  'invalid_iccid': 'This ICCID is not valid: 18 to 22 digits, starting with 89.',
  'invalid_eid': 'This EID is not valid: it must be 32 digits.',
  'invalid_meid': 'This MEID is not valid: 14 hexadecimal characters (0-9, A-F), or 18 digits.',
  'invalid_ecid': 'This ECID is not valid: 8 to 16 hexadecimal characters, or up to 20 digits.',
  'invalid_mac_address': 'This MAC address is not valid: 12 hexadecimal characters, like AA:BB:CC:DD:EE:FF.',
  'invalid_mi_lock_code': 'This Mi lock code is not valid: 6 to 64 letters, digits and dashes.',
  'invalid_box_sn': 'This box serial number is not valid: 4 to 32 letters, digits and dashes.',
  'not_available': 'This service is not available right now.',
  'not_orderable': 'This service cannot be bought online.',
  'not_offered': 'This payment method is not available for this order.',
  'out_of_range': 'The amount is outside what this payment method accepts.',
  'no_document': 'This document is not published yet. Please contact support.',
  'not_applicable': 'This service does not take this value.',
  'invalid': 'This value is not valid.',
  'duplicate': 'This value appears twice.',
  'taken': 'This value is already in use.',
  'in_use': 'This value is already in use.',
  'too_long': 'This value is too long.',
  'too_many': 'Too many values.',
  'length': 'This value has the wrong length.',
  'min': 'This value is too small.',
  'max': 'This value is too large.',
  'range': 'This value is out of the allowed range.',
  'invalid_range': 'This range is not valid.',
  'format': 'This value is not in the right format.',
  'empty': 'This field cannot be empty.',
  'enum': 'Choose one of the offered values.',
  'unknown': 'This value is not recognised.',
  'unknown_field': 'This field is not accepted for this service.',
  'unknown_event': 'This event is not available.',
  'not_allowed': 'This value is not allowed.',
  'immutable': 'This value cannot be changed.',
  'unsupported': 'This is not supported.',
  'unavailable': 'This is not available right now.',
  'blocked': 'This value is blocked. Please contact support.',
  'not_a_number': 'Enter a number.',
  'invalid_number': 'Enter a valid number.',
  'invalid_quantity': 'Choose an allowed quantity.',
  'fee': 'The amount does not cover the fee of this payment method.',
  'daily_count': 'You have reached the number of top-ups allowed in 24 hours. Try again later.',
  'daily_amount': 'This would go over the amount you can top up in 24 hours. Try a smaller amount or try again later.',
  'max_balance': 'This would go over the most your store balance can hold. Try a smaller amount.',
  'type': 'Upload a PDF, JPEG or PNG file.',
  'too_large': 'This file is larger than 5 MB.',
  'too_large_25mb': 'This file is larger than 25 MB.',
  'empty_file': 'The file is empty. Choose another file.',
  'quota': 'You have uploaded too many files in the last 24 hours. Try again later.',
  'unknown_file': 'We could not find one of the files. Attach it again.',
  'not_yours': 'One of the files cannot be attached by you.',
  'unknown_order': 'We could not find this order.',
  'unknown_message': 'We could not find this message.',
  'invalid_ip': 'Enter a valid IP address or CIDR range.',
  'invalid_file': 'This file cannot be used here. Upload your own PDF, JPEG or PNG.',
  'in_the_past': 'Choose a date in the future.',
  'no_country': 'Choose a country.',
  'INVALID_PASSWORD': 'The current password is not correct.',
  'INVALID_CODE': 'This code is not correct or has expired. Enter the current code from your app.',
  'imei_length': 'An IMEI has 15 digits.',
  'imei_checksum': 'This IMEI is not valid: its last digit does not match the rest.',
  'pattern': 'This value is not in the expected format.',
  'name_length': 'Enter 1 to 60 characters.',
  'names_together': 'The first and last name together can have at most 120 characters.',
  'email_shape': 'Enter a valid email address.',
  'phone_shape': 'Enter a phone number with 7 to 15 digits. A leading + is allowed.',
  'country_choice': 'Choose your country from the list.',
  'password_length': 'Use 10 to 128 characters.',
  'password_variety': 'Use at least 5 different characters.',
  'passwords_differ': 'The two passwords do not match.',
  'full_name_length': 'Enter your name, from 2 to 120 characters.',
  'country_unsupported': 'We do not sell to this country yet.',
  'code_shape': 'Enter the 6 digits.',
  'amount_shape': 'Enter an amount like 50 or 12.50, with at most 4 decimals.',
  'order_link': 'We could not find an order for this link. Check it or leave it empty.',
  'attachment_limit': 'You can attach up to 5 files to one message.',
  'uploads_running': 'Wait for the files to finish uploading.',
  'wrong_code': 'That code is not correct. Try the newest code.',
};

/// The problems of a list of IMEIs that name their line.
const _lineSentences = {
  'invalid_imei': 'Line {line} is not a valid IMEI: each line must be 15 digits with a correct check digit.',
  'duplicate_imei': 'Line {line} repeats an IMEI of this list.',
};

final _lineOfMessage = RegExp(r'^Line (\d+)\b');

/// The one sentence a person reads for a failed call.
String failureText(Failure failure) {
  final sentence = _codeSentences[failure.code] ?? _generalSentence;
  if (failure case ApiFailure(code: ApiCodes.rateLimited, :final retryAfter?) when retryAfter > Duration.zero) {
    return '$sentence ${_retryText(retryAfter)}';
  }
  return sentence;
}

/// The sentence under a field the API (or a rule of the app) refused.
String fieldText(FieldFailure failure) {
  final line = _lineOfMessage.firstMatch(failure.message)?.group(1);
  return issueText(failure.code, line: line == null ? null : int.tryParse(line));
}

/// The sentence for a field's problem code; [line] is the line of a list, counted from 1.
///
/// The API writes some codes in both cases, so a code without a sentence of its own case takes the other one.
String issueText(String code, {int? line}) {
  if (line != null) {
    final template = _lineSentences[code] ?? _lineSentences[code.toLowerCase()];
    if (template != null) return template.replaceFirst('{line}', '$line');
  }
  return _fieldSentences[code] ??
      _fieldSentences[code.toLowerCase()] ??
      _fieldSentences[code.toUpperCase()] ??
      _generalFieldSentence;
}

/// "Reference: ..." with the id of the request, for support; null when the failure has none.
String? failureReference(Failure failure) => switch (failure) {
  ApiFailure(:final requestId?) || InvalidResponseFailure(:final requestId?) => 'Reference: $requestId',
  _ => null,
};

/// Seconds below two minutes, then whole minutes: rounded up, so never a shorter wait than the API said.
String _retryText(Duration wait) {
  final seconds = (wait.inMicroseconds / Duration.microsecondsPerSecond).ceil();
  return seconds < 120 ? 'Try again in $seconds s.' : 'Try again in about ${(seconds / 60).ceil()} min.';
}
