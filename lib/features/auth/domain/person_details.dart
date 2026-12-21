import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/format/phone/phone_number.dart';
import 'package:imei_hub/core/validation/person_checks.dart';

part 'person_details.freezed.dart';

/// Who a person says they are, as typed: the boxes of the sign-up, of finishing it and of the merchant application.
@Freezed(toStringOverride: false)
abstract class PersonDetails with _$PersonDetails {
  const factory PersonDetails({
    @Default('') String firstName,
    @Default('') String lastName,
    @Default('') String phone,

    /// ISO 3166-1 alpha-2, or empty while none is chosen.
    @Default('') String country,
  }) = _PersonDetails;

  const PersonDetails._();

  /// The details as the API reads them.
  PersonDetails get cleaned => PersonDetails(
    firstName: cleanName(firstName),
    lastName: cleanName(lastName),
    phone: cleanPhone(phone),
    country: country,
  );

  /// Chooses a country. A phone box without a number gets its calling code; a typed number stays as it is.
  PersonDetails choosingCountry(String code) => copyWith(country: code, phone: phoneForCountry(phone, code) ?? phone);

  /// Without the country when it is not one of [offered], so a form never starts with one the server refuses.
  PersonDetails offeredIn(Iterable<Country> offered) =>
      checkCountry(country, offered) == null ? this : copyWith(country: '');
}

/// The boxes of the forms in the order they are drawn.
const _formOrder = ['firstName', 'lastName', 'email', 'country', 'phone', 'password'];

/// Every wrong box of a form of details, in the order they are drawn: the first one gets the focus. [email] and [password]
/// are null for a form without that box. Only a form with a password names an account, which limits both names together.
List<FieldFailure> checkDetails(PersonDetails details, Iterable<Country> offered, {String? email, String? password}) {
  final issues = {
    'firstName': checkName(details.firstName),
    'lastName':
        checkName(details.lastName) ??
        (password == null ? null : checkNamesTogether(details.firstName, details.lastName)),
    'email': email == null ? null : checkEmail(email),
    'country': checkCountry(details.country, offered),
    'phone': checkPhone(details.phone),
    'password': password == null ? null : checkPassword(password),
  };
  return [
    for (final field in _formOrder)
      if (issues[field] case final issue?) FieldFailure(field: field, code: issue.code),
  ];
}

/// The server's refusal of such a form in the codes of the app's own checks, so both read alike, with the boxes in the
/// order they are drawn. Any other failure comes back as it is.
Failure inFormWords(ApiFailure failure) {
  if (failure.status != 422) return failure;
  return ApiFailure(
    status: failure.status,
    code: failure.code,
    detail: failure.detail,
    requestId: failure.requestId,
    fields: [
      for (final box in _formOrder)
        for (final field in failure.fields)
          if (field.field == box) FieldFailure(field: box, code: _formCode(field), message: field.message),
      for (final field in failure.fields)
        if (!_formOrder.contains(field.field)) field,
    ],
  );
}

String _formCode(FieldFailure failure) {
  final missing = failure.code == 'required' || failure.code == 'invalid_type';
  return switch (failure.field) {
    'firstName' || 'lastName' => missing ? 'required' : 'name_length',
    'email' => missing ? 'required' : 'email_shape',
    'phone' => missing ? 'required' : 'phone_shape',
    'country' => 'country_choice',
    'password' when missing => 'required',
    'password' when failure.code == 'too_small' || failure.code == 'too_big' => 'password_length',
    // A password the policy refuses keeps the policy's own sentence.
    _ => failure.code,
  };
}
