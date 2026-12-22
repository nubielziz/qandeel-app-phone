import 'package:imei_hub/core/error/failure.dart';

/// The paths of the API the checkout form has a box for.
Set<String> drawnPaths({
  required Iterable<String> fieldKeys,
  required bool email,
  required bool country,
  required bool region,
  required bool quantity,
}) => {
  if (email) 'email',
  if (country) 'country',
  if (region) 'region',
  for (final key in fieldKeys) 'inputs.$key',
  if (quantity) 'quantity',
};

/// Where the field errors of a refusal go: under a box, to the service as a whole, or to the message of the form.
typedef PlacedErrors = ({Map<String, FieldFailure> fields, FieldFailure? service, FieldFailure? unplaced});

/// Keeps the first error of each path, so none is lost and none is replaced.
PlacedErrors placeFieldErrors(List<FieldFailure> errors, Set<String> drawn) {
  final fields = <String, FieldFailure>{};
  FieldFailure? service;
  FieldFailure? unplaced;
  for (final error in errors) {
    if (error.field == 'serviceId') {
      service ??= error;
    } else if (drawn.contains(error.field)) {
      fields.putIfAbsent(error.field, () => error);
    } else {
      unplaced ??= error;
    }
  }
  return (fields: fields, service: service, unplaced: unplaced);
}
