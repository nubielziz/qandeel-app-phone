import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';

/// Refuses a transfer receipt the API would refuse: no file, or a reference (already trimmed) that is too long. [also] are
/// the problems of the other inputs of the same form, refused with these.
void checkReceipt({required int? fileId, required String reference, List<FieldFailure> also = const []}) {
  final problems = [
    if (fileId == null) const FieldFailure(field: 'fileId', code: 'required'),
    if (reference.length > 64) const FieldFailure(field: 'reference', code: 'too_long'),
    ...also,
  ];
  if (problems.isNotEmpty) throw ValidationFailure(problems);
}

/// What a refused transfer receipt says at its inputs, for `fieldRefusals`.
const Map<String, String Function(FieldFailure problem)> receiptWording = {'fileId': _file, 'reference': _reference};

String _file(FieldFailure problem) => switch (problem.code) {
  'required' => 'Upload your receipt first.',
  'invalid' => 'We could not use that receipt. Upload it again.',
  'taken' => 'This receipt was already sent for another payment. Upload the receipt of this transfer.',
  _ => fieldText(problem),
};

String _reference(FieldFailure problem) => switch (problem.code) {
  'taken' => 'This reference was already used. Check the reference on your receipt.',
  // The API takes only what an English keyboard writes.
  'invalid' => 'Use only English letters and numbers, as on your receipt.',
  _ => fieldText(problem),
};
