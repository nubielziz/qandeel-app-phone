import 'dart:convert';

import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/storage/secure_store.dart';

/// The `Idempotency-Key`s of writes without an answer, kept on the device. What was sent may have been done, so the next write of
/// the same kind takes the same key, also from another page and after a restart: the API then never does both.
///
/// Only the key is kept, never what was sent. Where the device refuses to store it, the writes go on without this protection.
final class KeptKeys {
  KeptKeys(this._store, this._now);

  static const _name = 'idempotency.kept';

  /// So long the API remembers a key.
  static const _life = Duration(days: 7);

  final SecureStore _store;
  final DateTime Function() _now;

  /// The last change: each one reads what is kept, so two at a time would lose one.
  Future<void> _changes = Future.value();

  /// The key of the last write of this [kind] that got no answer, or null.
  Future<String?> read(String kind) async {
    await _changes;
    try {
      return (await _read())[kind]?.key;
    } on StorageFailure {
      return null;
    }
  }

  /// To be called before the write goes out: the app may be closed before the answer comes.
  Future<void> keep(String kind, String key) => _change((kept) => {...kept, kind: (key: key, sent: _now())});

  /// The write with this [key] has its answer. A newer write of the same [kind] keeps its own.
  Future<void> forget(String kind, String key) =>
      _change((kept) => kept[kind]?.key == key ? ({...kept}..remove(kind)) : kept);

  Future<void> _change(_Kept Function(_Kept kept) edit) => _changes = _changes.then((_) async {
    try {
      final kept = await _read();
      final next = edit(kept);
      if (identical(next, kept)) return;
      if (next.isEmpty) return await _store.delete(_name);
      await _store.write(
        _name,
        jsonEncode({
          for (final MapEntry(key: kind, value: (:key, :sent)) in next.entries)
            kind: {'key': key, 'sent': sent.toUtc().toIso8601String()},
        }),
      );
    } on StorageFailure {
      // Said above.
    }
  });

  Future<_Kept> _read() async {
    final text = await _store.read(_name);
    if (text == null) return const {};
    try {
      final oldest = _now().subtract(_life);
      return {
        for (final MapEntry(key: kind, :value) in (jsonDecode(text) as Map<String, dynamic>).entries)
          if (value case {'key': final String key, 'sent': final String sent})
            if (DateTime.parse(sent).isAfter(oldest)) kind: (key: key, sent: DateTime.parse(sent)),
      };
    } on FormatException {
      return const {};
    }
  }
}

typedef _Kept = Map<String, ({String key, DateTime sent})>;
