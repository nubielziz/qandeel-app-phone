/// One line of a result: a name with its value, or plain words when it has no name.
typedef ResultLine = ({String? name, String value});

/// A short name, a colon and a space: an address or a time of day is no name with a value.
final _named = RegExp(r'^([^:]{1,40}):\s+(.+)$');

final _lock = RegExp(r'lock|find my|fmi|mdm|icloud', caseSensitive: false);
const _open = {'unlocked', 'off', 'clean'};

/// The lines of a result that a supplier wrote as "Name: value", or null when it is one block of text.
///
/// Every line that says something is kept: one without a name stands between the others in its own words.
List<ResultLine>? resultLines(String text) {
  final lines = [
    for (final line in text.split(RegExp(r'\r\n|\r|\n')))
      if (line.trim().isNotEmpty) _line(line.trim()),
  ];
  final named = lines.where((line) => line.name != null).length;
  return named < 2 || named * 2 < lines.length ? null : lines;
}

ResultLine _line(String line) => switch (_named.firstMatch(line)) {
  final match? when match[1]!.trim().isNotEmpty => (name: match[1]!.trim(), value: match[2]!.trim()),
  _ => (name: null, value: line),
};

/// Whether the line says that a lock is off, which is what most people look for.
bool saysUnlocked(ResultLine line) => switch (line.name) {
  final name? => _lock.hasMatch(name) && _open.contains(line.value.toLowerCase()),
  null => false,
};
