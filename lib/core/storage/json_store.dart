import 'dart:convert';
import 'dart:io';

/// JSON values that hold nothing private: public shop data and two preferences (currency, recent searches).
///
/// A value that cannot be read (damaged, written by another version) counts as absent: this store is never the truth.
abstract interface class JsonStore {
  Future<Object?> read(String key);
  Future<void> write(String key, Object? value);
  Future<void> delete(String key);
}

/// One small file per key in [directory].
final class FileJsonStore implements JsonStore {
  FileJsonStore(this.directory);

  final Directory directory;

  /// The writes of one key run one after the other, so an older value never lands last.
  final Map<String, Future<void>> _writes = {};

  File _file(String key) => File('${directory.path}/${Uri.encodeComponent(key)}.json');

  @override
  Future<Object?> read(String key) async {
    try {
      final file = _file(key);
      if (!file.existsSync()) return null;
      return jsonDecode(await file.readAsString());
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<void> write(String key, Object? value) => _queue(key, () async {
    await directory.create(recursive: true);
    final target = _file(key);
    final draft = File('${target.path}.tmp');
    await draft.writeAsString(jsonEncode(value), flush: true);
    // A rename replaces the old file in one step: a crash leaves the old value, never half a value.
    await draft.rename(target.path);
  });

  @override
  Future<void> delete(String key) => _queue(key, () async {
    final file = _file(key);
    if (file.existsSync()) await file.delete();
  });

  Future<void> _queue(String key, Future<void> Function() action) {
    final next = (_writes[key] ?? Future<void>.value()).then((_) async {
      try {
        await action();
      } on FileSystemException {
        // A full or read-only disk only costs the cache.
      }
    });
    _writes[key] = next;
    return next;
  }
}

/// A store in memory, for tests.
final class MemoryJsonStore implements JsonStore {
  final Map<String, String> values = {};

  @override
  Future<Object?> read(String key) async {
    final text = values[key];
    return text == null ? null : jsonDecode(text);
  }

  @override
  Future<void> write(String key, Object? value) async => values[key] = jsonEncode(value);

  @override
  Future<void> delete(String key) async => values.remove(key);
}
