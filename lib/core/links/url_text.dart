final _brokenEscape = RegExp('%(?![0-9A-Fa-f]{2})');
final _beyondAscii = RegExp(r'[^\x00-\x7f]+');

/// Characters no address may hold.
final controlCharacter = RegExp(r'[\x00-\x1f\x7f-\x9f]');

/// The text of a part of an address, percent-decoded once; null for a broken escape or a control character.
String? percentDecoded(String text) {
  if (_brokenEscape.hasMatch(text)) return null;
  try {
    // The decoder takes ASCII only: other letters are escaped first and come out as they went in.
    final ascii = text.replaceAllMapped(_beyondAscii, (match) => Uri.encodeComponent(match[0]!));
    final decoded = Uri.decodeComponent(ascii);
    return controlCharacter.hasMatch(decoded) ? null : decoded;
  } on FormatException {
    return null;
  }
}

/// A path segment decoded once; null when it cannot be read or is not one plain segment (a slash, `.` or `..`).
String? decodedSegment(String segment) {
  final decoded = percentDecoded(segment);
  if (decoded == null || decoded == '.' || decoded == '..') return null;
  return decoded.contains('/') || decoded.contains(r'\') ? null : decoded;
}
