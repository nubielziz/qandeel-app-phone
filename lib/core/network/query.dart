/// A query in the API's list dialect. A `null` or empty value is left out, a list repeats its key (`IN`).
///
/// List routes answer `422` to any parameter they do not declare: never add one that is not in the contract.
typedef Query = Map<String, Object?>;

/// The query as repeated pairs, ready for a URL. Values are text, numbers, booleans, dates (sent in UTC) or lists of them.
Map<String, List<String>> encodeQuery(Query? query) {
  final out = <String, List<String>>{};
  query?.forEach((name, value) {
    final values = value is Iterable<Object?> ? value : [value];
    final texts = [
      for (final item in values)
        if (_text(item) case final text? when text.isNotEmpty) text,
    ];
    if (texts.isNotEmpty) out[name] = texts;
  });
  return out;
}

String? _text(Object? value) => switch (value) {
  null => null,
  final DateTime time => time.toUtc().toIso8601String(),
  _ => value.toString(),
};

/// The direction of a sort.
enum SortOrder { asc, desc }

/// The rows `start` (0-based) to `start + limit` of a list route, with sort and search.
Query listQuery({
  required int start,
  required int limit,
  List<(String, SortOrder)> sort = const [],
  String? search,
  Query filters = const {},
}) {
  final q = search?.trim();
  return {
    '_start': start,
    '_end': start + limit,
    if (sort.isNotEmpty) '_sort': sort.map((s) => s.$1).join(','),
    if (sort.isNotEmpty) '_order': sort.map((s) => s.$2.name).join(','),
    if (q != null && q.isNotEmpty) 'q': q,
    ...filters,
  };
}

/// A path segment made safe (`/client/orders/${segment(id)}`).
String segment(Object value) {
  final text = value.toString();
  if (text.isEmpty) throw ArgumentError('An empty path segment');
  return Uri.encodeComponent(text);
}
