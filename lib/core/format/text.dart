/// `order_hold` as "Order hold", for a word of the API that has no label of its own.
String humanizeKind(String kind) {
  final spaced = kind.replaceAll(RegExp('[_-]+'), ' ').trim();
  return spaced.isEmpty ? spaced : '${spaced[0].toUpperCase()}${spaced.substring(1)}';
}

/// The first [length] code units of [text], never half of a character that takes two.
String cutText(String text, int length) {
  if (text.length <= length) return text;
  return text.substring(0, (text.codeUnitAt(length - 1) & 0xfc00) == 0xd800 ? length - 1 : length);
}

/// True for an `http` or `https` address with a host: nothing else may be opened from an answer of the API.
bool isHttpUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null && (uri.isScheme('http') || uri.isScheme('https')) && uri.host.isNotEmpty;
}
