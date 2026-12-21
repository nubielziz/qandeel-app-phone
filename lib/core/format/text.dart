/// `order_hold` as "Order hold", for a word of the API that has no label of its own.
String humanizeKind(String kind) {
  final spaced = kind.replaceAll(RegExp('[_-]+'), ' ').trim();
  return spaced.isEmpty ? spaced : '${spaced[0].toUpperCase()}${spaced.substring(1)}';
}

/// True for an `http` or `https` address with a host: nothing else may be opened from an answer of the API.
bool isHttpUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null && (uri.isScheme('http') || uri.isScheme('https')) && uri.host.isNotEmpty;
}
