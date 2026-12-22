import 'package:meta/meta.dart';

/// One field problem of a `422` answer (or of a rule that names a field).
@immutable
final class FieldFailure {
  const FieldFailure({required this.field, required this.code, this.message = ''});

  /// Dotted path from the API (`inputs.model`, `quantity`, `email`), or `body` / `query` for a whole-input issue.
  final String field;

  /// A validation code (`too_small`, `invalid_imei`) or a business word (`WEAK_PASSWORD`, `not_available`).
  final String code;

  /// The API's own English text. Never shown: `fieldText` chooses the sentence by [code] and reads only a line number here.
  final String message;

  @override
  bool operator ==(Object other) =>
      other is FieldFailure && other.field == field && other.code == code && other.message == message;

  @override
  int get hashCode => Object.hash(field, code, message);

  @override
  String toString() => 'FieldFailure($field, $code)';
}

/// Everything that can go wrong with a call. Repositories throw nothing else.
///
/// `toString` never holds the API's texts or any value the person typed, so a failure can be logged.
@immutable
sealed class Failure implements Exception {
  const Failure();

  /// The code screens and rules decide by.
  String get code;

  /// Whether a write that failed with this may have been carried out all the same: what it changes has to be read again.
  bool get isOutcomeUnknown => false;

  /// Whether a person has to hear that such a write may have worked. Some answers of an unknown outcome say more than that: that the
  /// API or the payment provider did nothing, or that the request still runs.
  bool get leavesDoubt => isOutcomeUnknown;
}

/// No answer came: no connection, a time-out, a TLS problem.
final class NetworkFailure extends Failure {
  const NetworkFailure({this.timedOut = false});

  final bool timedOut;

  @override
  String get code => 'NETWORK_ERROR';

  @override
  bool get isOutcomeUnknown => true;

  @override
  String toString() => 'NetworkFailure(timedOut: $timedOut)';
}

/// The caller cancelled the request (a newer search, a closed screen). Never shown to a person.
final class CancelledFailure extends Failure {
  const CancelledFailure();

  @override
  String get code => 'CANCELLED';

  @override
  String toString() => 'CancelledFailure()';
}

/// The answer was not what the contract says.
final class InvalidResponseFailure extends Failure {
  const InvalidResponseFailure({this.status, this.requestId, this.reason});

  final int? status;
  final String? requestId;

  /// For developers: which key or type did not fit. Holds no value of the answer.
  final String? reason;

  @override
  String get code => 'INVALID_RESPONSE';

  @override
  bool get isOutcomeUnknown => true;

  @override
  String toString() => 'InvalidResponseFailure(status: $status, requestId: $requestId, reason: $reason)';
}

/// The anti-bot check gave no token (offline, refused, the person closed it), so the request was not sent.
final class HumanCheckFailure extends Failure {
  const HumanCheckFailure({this.reason});

  final String? reason;

  @override
  String get code => 'TURNSTILE_FAILED';

  @override
  String toString() => 'HumanCheckFailure($reason)';
}

/// The device refused its secure store, as it can while it is locked. What is stored is not lost.
final class StorageFailure extends Failure {
  const StorageFailure();

  @override
  String get code => 'STORAGE_ERROR';

  @override
  String toString() => 'StorageFailure()';
}

/// A rule of the app refused the action before any request (an empty required field, a file that is too large).
final class ValidationFailure extends Failure {
  const ValidationFailure(this.fields);

  final List<FieldFailure> fields;

  @override
  String get code => 'VALIDATION_FAILED';

  @override
  String toString() => 'ValidationFailure($fields)';
}

/// The API refused the request (`application/problem+json`).
final class ApiFailure extends Failure {
  const ApiFailure({
    required this.status,
    required this.code,
    this.detail,
    this.fields = const [],
    this.requestId,
    this.retryAfter,
    this.extensions = const {},
  });

  final int status;

  @override
  final String code;

  /// The API's own English text. Only a fallback.
  final String? detail;
  final List<FieldFailure> fields;

  /// Shown on error screens, so support can find the request.
  final String? requestId;

  /// From `Retry-After` (429, 503 and `IDEMPOTENCY_IN_PROGRESS`).
  final Duration? retryAfter;

  /// Extra members of the problem: `listedPrice` and `currentPrice` (`PRICE_CHANGED`), `orderId` (`DUPLICATE_ORDER`),
  /// `expectedEndAt` (`MAINTENANCE`).
  final Map<String, Object?> extensions;

  bool get isRateLimited => status == 429;
  bool get isUnauthorized => status == 401;

  @override
  bool get isOutcomeUnknown => status >= 500 || code == ApiCodes.idempotencyInProgress;

  @override
  bool get leavesDoubt => isOutcomeUnknown && !_plain.contains(code);
  static const _plain = {ApiCodes.maintenance, ApiCodes.gatewayError, ApiCodes.idempotencyInProgress};

  /// Whether this says what became of a write. Being asked to slow down says nothing about an earlier send of it.
  bool get isVerdict => !isOutcomeUnknown && !isRateLimited;

  /// The first problem of a field, by its exact path.
  FieldFailure? field(String path) {
    for (final failure in fields) {
      if (failure.field == path) return failure;
    }
    return null;
  }

  @override
  String toString() => 'ApiFailure($status $code, requestId: $requestId, fields: $fields)';
}

/// The codes the app decides by. Any other code is still an [ApiFailure] with its own text.
abstract final class ApiCodes {
  static const unauthorized = 'UNAUTHORIZED';
  static const accountSuspended = 'ACCOUNT_SUSPENDED';
  static const ipNotAllowed = 'IP_NOT_ALLOWED';
  static const rankNotAllowed = 'RANK_NOT_ALLOWED';
  static const csrfFailed = 'CSRF_FAILED';
  static const turnstileFailed = 'TURNSTILE_FAILED';
  static const notFound = 'NOT_FOUND';
  static const conflict = 'CONFLICT';
  static const validationFailed = 'VALIDATION_FAILED';
  static const invalidImei = 'INVALID_IMEI';
  static const weakPassword = 'WEAK_PASSWORD';
  static const tokenInvalid = 'TOKEN_INVALID';
  static const insufficientFunds = 'INSUFFICIENT_FUNDS';
  static const priceChanged = 'PRICE_CHANGED';
  static const duplicateOrder = 'DUPLICATE_ORDER';
  static const serviceDisabled = 'SERVICE_DISABLED';
  static const walletFrozen = 'WALLET_FROZEN';
  static const walletDisabled = 'WALLET_DISABLED';
  static const idempotencyKeyReused = 'IDEMPOTENCY_KEY_REUSED';
  static const idempotencyInProgress = 'IDEMPOTENCY_IN_PROGRESS';
  static const invalidTransition = 'INVALID_TRANSITION';
  static const alreadySent = 'ALREADY_SENT';
  static const orderNotOpen = 'ORDER_NOT_OPEN';
  static const orderNotCompleted = 'ORDER_NOT_COMPLETED';
  static const ticketResolved = 'TICKET_RESOLVED';
  static const rateLimited = 'RATE_LIMITED';
  static const gatewayError = 'GATEWAY_ERROR';
  static const maintenance = 'MAINTENANCE';
  static const payloadTooLarge = 'PAYLOAD_TOO_LARGE';
}
