import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/imei.dart';

final _controls = RegExp(r'[\x00-\x1f\x7f]');
final _spaces = RegExp(r'\s+');
final _entity = RegExp(r'&(#x[0-9a-f]{1,6}|#\d{1,7}|[a-z]+);', caseSensitive: false);
final _pictograph = RegExp(r'\p{Extended_Pictographic}|\u200D|\uFE0E|\uFE0F', unicode: true);
final _separators = RegExp(r'[()\[\]{}<>|,;:]');
final _fullWidth = RegExp(r'[\uFF01-\uFF5E]');

const _entities = {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'"};

/// A value of a filter or a typed text as it may be sent: without control characters and without spaces at either end.
String cleanText(String text) => text.replaceAll(_controls, '').trim();

/// The first [length] code units of [text], never half of a character that takes two.
String cutText(String text, int length) {
  if (text.length <= length) return text;
  return text.substring(0, (text.codeUnitAt(length - 1) & 0xfc00) == 0xd800 ? length - 1 : length);
}

/// What is sent for a text that is being typed: at most 100 characters, without the control characters the API cannot
/// take, and nothing for an empty box. A space at the end stays, because it asks for the next word.
String typedQuery(String text) => text.trim().isEmpty ? '' : cutText(text.replaceAll(_controls, ''), 100);

/// Typed text as the app compares it: lower case, single spaces, no space at either end.
String normaliseQuery(String text) => text.toLowerCase().replaceAll(_spaces, ' ').trim();

/// The HTML escapes of an answer as their characters. [also] adds names; anything unknown stays as written.
String decodeEntities(String text, {Map<String, String> also = const {}}) => text.replaceAllMapped(_entity, (match) {
  final name = match[1]!.toLowerCase();
  if (!name.startsWith('#')) return _entities[name] ?? also[name] ?? match[0]!;
  final code = name.startsWith('#x') ? int.parse(name.substring(2), radix: 16) : int.parse(name.substring(1));
  final isCharacter = code > 0 && code <= 0x10ffff && (code < 0xd800 || code > 0xdfff);
  return isCharacter ? String.fromCharCode(code) : match[0]!;
});

/// What the API is left to search for in [text]: it drops markup, emoji and punctuation first and refuses a text of only
/// those, so an empty result means "no search". Of the compatibility forms only the full-width ones are folded here.
String searchText(String text) => decodeEntities(text, also: const {'nbsp': ' '})
    .replaceAllMapped(_fullWidth, (match) => String.fromCharCode(match[0]!.codeUnitAt(0) - 0xfee0))
    .toLowerCase()
    .replaceAll(_controls, ' ')
    .replaceAll(_pictograph, '')
    .replaceAll('&', '')
    .replaceAll(_separators, ' ')
    .replaceAll(_spaces, ' ')
    .trim();

/// Whether a search text may be kept: never an IMEI, a phone or order number, an email address or a link.
bool isRecordableTerm(String text) {
  final term = latinDigits(text.trim());
  return term.length >= 2 &&
      term.length <= 64 &&
      RegExp(r'\d').allMatches(term).length <= 5 &&
      !RegExp(r'\d{5}').hasMatch(term) &&
      !term.contains('@') &&
      !term.startsWith('+') &&
      !RegExp(r'https?:|www\.', caseSensitive: false).hasMatch(term);
}

/// The IMEI a search text holds, or null. Of 16 digits (an IMEISV) the first 14 and their check digit are taken.
String? imeiFromQuery(String text) {
  final digits = normalizeImei(text.replaceAll(RegExp('[./]'), ''));
  if (RegExp(r'^\d{15}$').hasMatch(digits)) return isValidImei(digits) ? digits : null;
  if (!RegExp(r'^\d{16}$').hasMatch(digits)) return null;
  final head = digits.substring(0, 14);
  return [for (var check = 0; check <= 9; check++) '$head$check'].firstWhere(isValidImei);
}
