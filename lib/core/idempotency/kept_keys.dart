import 'dart:async';
import 'dart:convert';

import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/idempotency/idempotency_keys.dart';
import 'package:imei_hub/core/storage/secure_store.dart';

/// The `Idempotency-Key`s of writes without an answer, kept on the device. What was sent may have been done, so the next write of
/// the same kind takes the same key, also from another page and after a restart: the API then never does both.
///
/// Only the key is kept, never what was sent. Where the device refuses to store it, it counts until the app ends.
final class KeptKeys {
  KeptKeys(this._store, this._now);

  static const _name = 'idempotency.kept';

  /// The refusals of invoices and top-ups that come after the API has looked for the key.
  static const _afterKey = {
    ApiCodes.idempotencyKeyReused,
    ApiCodes.validationFailed,
    ApiCodes.conflict,
    ApiCodes.walletFrozen,
  };

  /// So long the API remembers a key.
  static const _life = Duration(days: 7);

  final SecureStore _store;
  final DateTime Function() _now;

  /// What changed since the app started; null for a key that was forgotten.
  final _changed = <String, _Kept?>{};

  /// The last change: each one reads what is kept, so two at a time would lose one.
  Future<void> _changes = Future.value();

  /// The key of the last write of this [kind] that got no answer, or null.
  Future<String?> read(String kind) async {
    await _changes;
    return _all(await _stored())[kind]?.key;
  }

  /// To be called before the write goes out: the app may be closed before the answer comes.
  Future<void> keep(String kind, String key) => _change((_) => {kind: (key: key, sent: _now())});

  /// The write with this [key] has its answer. A newer write of the same [kind] keeps its own.
  Future<void> forget(String kind, String key) => _change((kept) => {if (kept[kind]?.key == key) kind: null});

  /// Sends a write of this [kind], whatever is in it, under the key of the last one that got no answer, else under a new one.
  ///
  /// The answer can then be about that last write. When it [isSpent], so of no use for this one any more, this one goes out under a
  /// new key. When that last write was a different one, the API refuses with `IDEMPOTENCY_KEY_REUSED`: it was done after all, and the
  /// next one takes a new key, as after every other refusal that the API gives only once it knows that nothing has this key.
  Future<T> guard<T>(
    String kind,
    Future<T> Function(String key) send, {
    required bool Function(T answer) isSpent,
  }) async {
    final earlier = await read(kind);
    final key = earlier ?? newIdempotencyKey();
    await keep(kind, key);
    try {
      final answer = await send(key);
      unawaited(forget(kind, key));
      if (earlier == null || !isSpent(answer)) return answer;
    } on ApiFailure catch (failure) {
      if (_afterKey.contains(failure.code)) unawaited(forget(kind, key));
      rethrow;
    }
    return guard(kind, send, isSpent: isSpent);
  }

  Future<void> _change(Map<String, _Kept?> Function(Map<String, _Kept> kept) edit) =>
      _changes = _changes.then((_) async {
        final stored = await _stored();
        final change = edit(_all(stored));
        if (change.isEmpty) return;
        _changed.addAll(change);
        // What could not be read would be lost by writing now.
        if (stored == null) return;
        final kept = _all(stored);
        try {
          if (kept.isEmpty) return await _store.delete(_name);
          await _store.write(
            _name,
            jsonEncode({
              for (final MapEntry(key: kind, value: (:key, :sent)) in kept.entries)
                kind: {'key': key, 'sent': sent.toUtc().toIso8601String()},
            }),
          );
        } on StorageFailure {
          // Said above.
        }
      });

  /// What is [stored] with every change since then, without what the API no longer remembers.
  Map<String, _Kept> _all(Map<String, _Kept>? stored) {
    final oldest = _now().subtract(_life);
    return {
      for (final MapEntry(key: kind, :value) in <String, _Kept?>{...?stored, ..._changed}.entries)
        if (value != null && value.sent.isAfter(oldest)) kind: value,
    };
  }

  /// Null while the device refuses to say.
  Future<Map<String, _Kept>?> _stored() async {
    try {
      final text = await _store.read(_name);
      if (text == null) return const {};
      return {
        for (final MapEntry(key: kind, :value) in (jsonDecode(text) as Map<String, dynamic>).entries)
          if (value case {'key': final String key, 'sent': final String sent})
            kind: (key: key, sent: DateTime.parse(sent)),
      };
    } on StorageFailure {
      return null;
    } on FormatException {
      return const {};
    }
  }
}

typedef _Kept = ({String key, DateTime sent});
