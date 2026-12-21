import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/validation/field_issue.dart';

/// The failure of a form that is not sent because of [problems], by field.
ValidationFailure refusedForm(Map<String, FieldIssue> problems) => ValidationFailure([
  for (final MapEntry(key: field, value: issue) in problems.entries) FieldFailure(field: field, code: issue.code),
]);

/// [failure] with the codes of its fields replaced by [codeOf], so a form can show sentences of its own.
ApiFailure recoded(ApiFailure failure, String Function(FieldFailure field) codeOf) => ApiFailure(
  status: failure.status,
  code: failure.code,
  detail: failure.detail,
  fields: [
    for (final field in failure.fields) FieldFailure(field: field.field, code: codeOf(field), message: field.message),
  ],
  requestId: failure.requestId,
  retryAfter: failure.retryAfter,
  extensions: failure.extensions,
);
