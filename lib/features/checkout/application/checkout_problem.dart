import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:meta/meta.dart';

/// What a person can do about a refusal besides trying again.
enum CheckoutWayOut { signIn, support, reopen, addFunds, services }

/// A message about a whole purchase step.
@immutable
final class CheckoutProblem {
  const CheckoutProblem(this.message, {this.reference, this.wayOut});

  final String message;

  /// The request's id for support, or null.
  final String? reference;
  final CheckoutWayOut? wayOut;
}

/// [sentence] with the time the maintenance is expected to end, when the API says it.
String withMaintenanceEnd(String sentence, Failure failure) {
  final end = switch (failure) {
    ApiFailure(extensions: {'expectedEndAt': final String text}) => DateTime.tryParse(text),
    _ => null,
  };
  return end == null ? sentence : '$sentence Expected back around ${formatDateTime(end)}.';
}
