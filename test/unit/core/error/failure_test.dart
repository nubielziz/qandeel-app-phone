import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';

void main() {
  test('says when a write may have been carried out although it failed', () {
    for (final failure in const <Failure>[
      NetworkFailure(),
      NetworkFailure(timedOut: true),
      InvalidResponseFailure(status: 201),
      ApiFailure(status: 500, code: 'INTERNAL_ERROR'),
      ApiFailure(status: 502, code: 'HTTP_502'),
      ApiFailure(status: 409, code: ApiCodes.idempotencyInProgress),
    ]) {
      expect(failure.isOutcomeUnknown, isTrue, reason: '$failure');
    }
    for (final failure in const <Failure>[
      CancelledFailure(),
      HumanCheckFailure(),
      StorageFailure(),
      ValidationFailure([]),
      ApiFailure(status: 409, code: ApiCodes.priceChanged),
      ApiFailure(status: 422, code: ApiCodes.validationFailed),
      ApiFailure(status: 429, code: ApiCodes.rateLimited),
    ]) {
      expect(failure.isOutcomeUnknown, isFalse, reason: '$failure');
    }
  });
}
