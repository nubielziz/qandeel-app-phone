import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// One route of the backend's contract (`tool/sync_contract.dart` copies them).
final class ContractRoute {
  ContractRoute._(this.json) : _pattern = _patternOf(json['path'] as String);

  final Map<String, dynamic> json;
  final RegExp _pattern;

  String get method => json['method'] as String;
  String get path => json['path'] as String;

  /// Names of the query and header parameters; headers in lower case.
  Set<String> parameters(String place) => {
    for (final parameter in (json['parameters'] as List).cast<Map<String, dynamic>>())
      if (parameter['in'] == place)
        place == 'header' ? (parameter['name'] as String).toLowerCase() : parameter['name'] as String,
    if (place == 'query')
      if (_queryOf[path] case final source?) ...contractRoute('GET', source).parameters(place),
  };

  /// The OpenAPI file declares no query for the export, only says "the same filters, `q` and sort as `GET /client/orders`".
  static const _queryOf = {'/client/orders/export': '/client/orders'};

  Set<String> get requiredHeaders => {
    for (final parameter in (json['parameters'] as List).cast<Map<String, dynamic>>())
      if (parameter['in'] == 'header' && parameter['required'] == true) (parameter['name'] as String).toLowerCase(),
  };

  Map<String, dynamic>? get requestSchema {
    final content = (json['requestBody'] as Map<String, dynamic>?)?['content'] as Map<String, dynamic>?;
    return (content?['application/json'] as Map<String, dynamic>?)?['schema'] as Map<String, dynamic>?;
  }

  bool get takesFile =>
      ((json['requestBody'] as Map<String, dynamic>?)?['content'] as Map<String, dynamic>?)?.containsKey(
        'multipart/form-data',
      ) ??
      false;

  int get successStatus =>
      int.parse((json['responses'] as Map<String, dynamic>).keys.firstWhere((s) => s.startsWith('2') || s == '302'));

  Map<String, dynamic>? get _successContent =>
      ((json['responses'] as Map<String, dynamic>)['$successStatus'] as Map<String, dynamic>)['content']
          as Map<String, dynamic>?;

  Map<String, dynamic>? get responseSchema =>
      (_successContent?['application/json'] as Map<String, dynamic>?)?['schema'] as Map<String, dynamic>?;

  /// The official example of the success answer. Every read gives a new copy.
  Object? get example {
    final content = _successContent?['application/json'] as Map<String, dynamic>?;
    if (content == null) return null;
    final example =
        content['example'] ??
        ((content['examples'] as Map<String, dynamic>).values.first as Map<String, dynamic>)['value'];
    return jsonDecode(jsonEncode(example));
  }

  bool matches(String method, String path) => this.method == method && _pattern.hasMatch(path);

  static RegExp _patternOf(String path) =>
      RegExp('^${path.split('/').map((s) => s.startsWith('{') ? '[^/]+' : RegExp.escape(s)).join('/')}\$');
}

final List<ContractRoute> contractRoutes = [
  for (final file in Directory('test/contract/fixtures').listSync().whereType<File>())
    ContractRoute._(jsonDecode(file.readAsStringSync()) as Map<String, dynamic>),
];

/// The route a request goes to: a fixed path wins over one with a parameter in the same place.
ContractRoute? findRoute(String method, String path) {
  final hits = [
    for (final route in contractRoutes)
      if (route.matches(method, path)) route,
  ]..sort((a, b) => '{'.allMatches(a.path).length.compareTo('{'.allMatches(b.path).length));
  return hits.isEmpty ? null : hits.first;
}

/// The route with this template (`GET`, `/client/orders/{id}`).
ContractRoute contractRoute(String method, String template) => contractRoutes.firstWhere(
  (r) => r.method == method && r.path == template,
  orElse: () => fail('No $method $template'),
);

/// Checks a decoder against the contract of its route. [decode] gets the whole JSON of the answer: use `listOf(...)` for a
/// list route, and go all the way to the domain entity, so the mapping is checked too.
///
/// - The official example decodes, and so do answers where every nullable key is null and every optional key is missing, where
///   everything is present, and one answer per word of every enum.
/// - Every key of the schema is read. A key the app leaves out on purpose is named in [ignored] (`orders.source`; list items
///   add no segment).
void checkContract(
  String method,
  String template,
  Object? Function(Object? json) decode, {
  Set<String> ignored = const {},
}) {
  final route = contractRoute(method, template);
  final schema = route.responseSchema!;
  group('$method $template', () {
    test('decodes the official example', () => expect(() => decode(route.example), returnsNormally));

    test('decodes every shape the schema allows', () {
      for (final MapEntry(key: name, value: sample) in samplesOf(schema).entries) {
        try {
          decode(sample);
        } on Object catch (error, stack) {
          fail('$name: $error\n$stack');
        }
      }
    });

    test('reads every key of the schema', () {
      final read = <String>{};
      decode(_track(samplesOf(schema)['full'], '', read));
      final declared = _keysOf(schema, '');
      expect(
        declared.difference(read).difference(ignored),
        isEmpty,
        reason: 'keys the API sends and the app never reads: map them, or name them in `ignored` with a reason',
      );
      expect(ignored.difference(declared), isEmpty, reason: '`ignored` names keys that do not exist');
    });
  });
}

/// Answers a schema allows, by name.
Map<String, Object?> samplesOf(Map<String, dynamic> schema) => {
  'full': _sample(schema, full: true),
  'minimal': _sample(schema, full: false),
  for (final (:path, :word) in _enumWords(schema, ''))
    'with $path = $word': _sample(schema, full: true, pick: (path, word)),
};

List<Map<String, dynamic>>? _variants(Map<String, dynamic> schema) =>
    ((schema['anyOf'] ?? schema['oneOf']) as List?)?.cast<Map<String, dynamic>>();

bool _isNull(Map<String, dynamic> schema) => schema['type'] == 'null';

Object? _sample(Map<String, dynamic> schema, {required bool full, (String, Object?)? pick, String path = ''}) {
  final variants = _variants(schema);
  if (variants != null) {
    if (!full && variants.any(_isNull)) return null;
    return _sample(variants.firstWhere((v) => !_isNull(v)), full: full, pick: pick, path: path);
  }
  var type = schema['type'];
  if (type is List) {
    if (!full && type.contains('null')) return null;
    type = type.firstWhere((t) => t != 'null');
  }
  if (schema.containsKey('const')) return schema['const'];
  if (schema['enum'] case final List<dynamic> words) return pick != null && pick.$1 == path ? pick.$2 : words.first;
  switch (type) {
    case 'object':
      final properties = schema['properties'] as Map<String, dynamic>?;
      final values = schema['additionalProperties'];
      if (properties == null) {
        return full && values is Map<String, dynamic> ? {'key': _sample(values, full: full)} : <String, dynamic>{};
      }
      final needed = ((schema['required'] as List?) ?? const []).toSet();
      return <String, dynamic>{
        for (final MapEntry(:key, :value) in properties.entries)
          if (full || needed.contains(key))
            key: _sample(value as Map<String, dynamic>, full: full, pick: pick, path: _join(path, key)),
      };
    case 'array':
      final count = (schema['minItems'] as int?) ?? 0;
      return [
        for (var i = 0; i < (full ? (count < 1 ? 1 : count) : count); i++)
          _sample(schema['items'] as Map<String, dynamic>, full: full, pick: pick, path: path),
      ];
    case 'integer':
      return (schema['minimum'] as int?)?.clamp(0, 1 << 40) ?? 7;
    case 'number':
      return 1.5;
    case 'boolean':
      return full;
    case 'string':
      final pattern = schema['pattern'] as String?;
      if (schema['format'] == 'date-time') return '2026-11-07T12:30:00.000Z';
      if (pattern == null) return 'text';
      if (RegExp(pattern).hasMatch('-12.5000')) return '-12.5000';
      if (RegExp(pattern).hasMatch('12.5000')) return '12.5000';
      return 'text';
    default:
      return null;
  }
}

Iterable<({String path, Object? word})> _enumWords(Map<String, dynamic> schema, String path) sync* {
  for (final variant in _variants(schema) ?? const <Map<String, dynamic>>[]) {
    yield* _enumWords(variant, path);
  }
  for (final word in (schema['enum'] as List<dynamic>?) ?? const <dynamic>[]) {
    yield (path: path, word: word);
  }
  if (schema['items'] case final Map<String, dynamic> items) yield* _enumWords(items, path);
  for (final MapEntry(:key, :value) in ((schema['properties'] as Map<String, dynamic>?) ?? const {}).entries) {
    yield* _enumWords(value as Map<String, dynamic>, _join(path, key));
  }
}

Set<String> _keysOf(Map<String, dynamic> schema, String path) => {
  for (final variant in _variants(schema) ?? const <Map<String, dynamic>>[]) ..._keysOf(variant, path),
  if (schema['items'] case final Map<String, dynamic> items) ..._keysOf(items, path),
  for (final MapEntry(:key, :value) in ((schema['properties'] as Map<String, dynamic>?) ?? const {}).entries) ...{
    _join(path, key),
    ..._keysOf(value as Map<String, dynamic>, _join(path, key)),
  },
};

String _join(String path, String key) => path.isEmpty ? key : '$path.$key';

Object? _track(Object? json, String path, Set<String> read) => switch (json) {
  final Map<String, dynamic> map => _TrackedMap(map, path, read),
  final List<dynamic> list => [for (final item in list) _track(item, path, read)],
  _ => json,
};

/// A JSON object that remembers which keys were read.
final class _TrackedMap extends MapBase<String, dynamic> {
  _TrackedMap(this._map, this._path, this._read);

  final Map<String, dynamic> _map;
  final String _path;
  final Set<String> _read;

  @override
  dynamic operator [](Object? key) {
    if (key is! String) return null;
    _read.add(_join(_path, key));
    return _track(_map[key], _join(_path, key), _read);
  }

  @override
  void operator []=(String key, dynamic value) => throw UnsupportedError('read only');

  @override
  Iterable<String> get keys => _map.keys;

  @override
  void clear() => throw UnsupportedError('read only');

  @override
  dynamic remove(Object? key) => throw UnsupportedError('read only');
}
