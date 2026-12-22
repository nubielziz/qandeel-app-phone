import 'dart:async';
import 'dart:convert';

import 'package:imei_hub/core/storage/secure_store.dart';
import 'package:meta/meta.dart';

/// What opens one order or one ticket of a guest. Whoever holds [token] sees it all: it is never logged and never leaves the
/// secure store but for its own request.
@immutable
final class AccessToken {
  const AccessToken({required this.token, required this.label, required this.savedAt});

  final String token;

  /// What the person knows the thing by, like the number of the order.
  final String label;
  final DateTime savedAt;
}

/// The tokens this device got as a guest. They have no account, so they stay after a sign-out; what belongs to an account is
/// never kept here, because the account lists it.
final class AccessTokens {
  AccessTokens(this._store, this._key, this._now);

  static const _limit = 20;

  final SecureStore _store;
  final String _key;
  final DateTime Function() _now;
  final StreamController<void> _changed = StreamController.broadcast();

  /// What an account owns, for this run of the app.
  final Set<String> _keptOut = {};

  /// The last change: each one reads the list, so two at a time would lose one.
  Future<void> _changes = Future.value();

  /// Speaks after every change, whoever made it, so that a list on screen is read again.
  Stream<void> get changed => _changed.stream;

  /// Newest first.
  Future<List<AccessToken>> all() async {
    await _changes;
    return _read();
  }

  /// Keeps a token, or renews its label. The oldest ones make room. Nothing happens for a token that was kept out.
  Future<void> remember(String token, {required String label}) => _keptOut.contains(token)
      ? Future.value()
      : _change(
          (kept) => [
            AccessToken(token: token, label: label, savedAt: _now()),
            ...kept.where((other) => other.token != token).take(_limit - 1),
          ],
        );

  /// Marks the token of something an account owns, so that this run of the app never keeps it: whoever uses the device after
  /// a sign-out must not find it. What is already kept stays.
  void keepOut(String token) => _keptOut.add(token);

  /// Drops a token that opens nothing any more, or that the person removed.
  Future<void> forget(String token) => _change((kept) => [...kept.where((other) => other.token != token)]);

  void dispose() => unawaited(_changed.close());

  Future<void> _change(List<AccessToken> Function(List<AccessToken> kept) edit) {
    final change = _changes.then((_) async {
      final next = [
        for (final AccessToken(:token, :label, :savedAt) in edit(await _read()))
          {'token': token, 'label': label, 'savedAt': savedAt.toUtc().toIso8601String()},
      ];
      await _store.write(_key, jsonEncode(next));
      if (!_changed.isClosed) _changed.add(null);
    });
    _changes = change.then((_) {}, onError: (_) {});
    return change;
  }

  Future<List<AccessToken>> _read() async {
    final text = await _store.read(_key);
    if (text == null) return const [];
    try {
      return [
        for (final entry in jsonDecode(text) as List)
          if (entry case {'token': final String token, 'label': final String label, 'savedAt': final String savedAt})
            AccessToken(token: token, label: label, savedAt: DateTime.parse(savedAt)),
      ];
    } on FormatException {
      return const [];
    }
  }
}
