import 'package:imei_hub/core/error/failure.dart';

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
