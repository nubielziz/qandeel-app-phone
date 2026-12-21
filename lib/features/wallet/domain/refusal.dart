import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:meta/meta.dart';

/// One sentence of a refused action, and the input it belongs under (`amount`, `fileId`); null for the whole form.
@immutable
final class Refusal {
  const Refusal(this.text, {this.field});

  final String text;
  final String? field;
}

/// One refusal for each refused input of [wording], worded by it: the fields of a `422` or of the app's own checks. A failure
/// that names none of them has its own one sentence.
List<Refusal> fieldRefusals(Failure failure, Map<String, String Function(FieldFailure problem)> wording) {
  final problems = switch (failure) {
    ValidationFailure(:final fields) || ApiFailure(status: 422, :final fields) => fields,
    _ => const <FieldFailure>[],
  };
  final refusals = <String, Refusal>{};
  for (final problem in problems) {
    if (wording[problem.field] case final word?) {
      refusals.putIfAbsent(problem.field, () => Refusal(word(problem), field: problem.field));
    }
  }
  return refusals.isEmpty ? [Refusal(failureText(failure))] : [...refusals.values];
}
