import 'package:imei_hub/core/validation/field_issue.dart';

/// The invisible direction marks a pasted name often carries, which the API refuses.
final _directionMarks = RegExp('[\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069]');

/// A name as it is sent.
String cleanName(String typed) => typed.replaceAll(_directionMarks, '').trim();

/// A first or last name: `required`, or `name_length` above 60 characters.
FieldIssue? checkName(String typed) {
  final name = cleanName(typed);
  if (name.isEmpty) return const FieldIssue('required');
  return name.runes.length > 60 ? const FieldIssue('name_length') : null;
}

/// `names_together` when two good names are too long for the account's one name. Silent while either has its own problem.
FieldIssue? checkNamesTogether(String first, String last) {
  if (checkName(first) != null || checkName(last) != null) return null;
  // The API measures the joined name in UTF-16 units, unlike each name alone.
  return '${cleanName(first)} ${cleanName(last)}'.length > 120 ? const FieldIssue('names_together') : null;
}

/// An address needs something on both sides of one `@` and no space; the API's check is the full one.
FieldIssue? checkEmail(String typed) {
  final email = typed.trim();
  if (email.isEmpty) return const FieldIssue('required');
  return RegExp(r'^[^\s@]+@[^\s@]+$').hasMatch(email) ? null : const FieldIssue('email_shape');
}

/// What the app can check of a new password by itself, one by one: 10 to 128 characters, at least 5 of them different.
({bool hasLength, bool hasVariety}) passwordRules(String password) {
  final characters = password.runes;
  return (hasLength: characters.length >= 10 && characters.length <= 128, hasVariety: characters.toSet().length >= 5);
}

/// A new password, as typed, against [passwordRules].
FieldIssue? checkPassword(String password) {
  if (password.isEmpty) return const FieldIssue('required');
  final rules = passwordRules(password);
  if (!rules.hasLength) return const FieldIssue('password_length');
  return rules.hasVariety ? null : const FieldIssue('password_variety');
}
