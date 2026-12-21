import 'package:imei_hub/features/catalog/domain/search_text.dart';

const _most = 8;
const _longest = 100;

String _tidy(String text) {
  final single = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return single.length > _longest ? single.substring(0, _longest) : single;
}

/// The kept searches of a stored value; anything damaged is left out.
List<String> readRecentSearches(Object? stored) => [
  if (stored is List<dynamic>)
    for (final item in stored)
      if (item is String && _tidy(item).isNotEmpty) _tidy(item),
].take(_most).toList();

/// [recent] with [text] as the newest one. A text that may not be kept changes nothing.
List<String> withRecentSearch(List<String> recent, String text) {
  final term = _tidy(text);
  if (!isRecordableTerm(term)) return recent;
  return [term, ...recent.where((old) => old.toLowerCase() != term.toLowerCase())].take(_most).toList();
}
