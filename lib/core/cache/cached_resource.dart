import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/storage/json_store.dart';

/// One public answer of the API with its copy on disk. Never use it for anything of an account.
final class CachedResource<T> {
  CachedResource({
    required this._store,
    required this.key,
    required this._load,
    required this._decode,
    this._now = DateTime.now,
  });

  final JsonStore _store;

  /// Unique per answer: it holds everything the answer depends on (the currency, the filters).
  final String key;

  /// Reads the raw JSON from the API.
  final Future<Object?> Function() _load;
  final T Function(Object? json) _decode;
  final DateTime Function() _now;

  /// When the newest answer that was given out was read from the API.
  DateTime? _readAt;

  /// The copy on disk, or null when there is none or it does not fit this version of the app.
  Future<T?> stored() async {
    try {
      final entry = await _store.read(key);
      if (entry is! Map<String, dynamic>) return null;
      final value = _decode(entry['data']);
      _readAt = DateTime.parse(entry['savedAt'] as String);
      return value;
    } on FormatException {
      return null;
      // A copy written by an older version can lack a key.
      // ignore: avoid_catching_errors
    } on TypeError {
      return null;
    }
  }

  /// Reads from the API and keeps a copy. An answer that does not fit is a failure and is not kept.
  Future<T> refresh() async {
    final json = await _load();
    final T value;
    try {
      value = _decode(json);
    } on FormatException catch (error) {
      // Only its message: the text of the exception can quote the answer.
      throw InvalidResponseFailure(reason: error.message);
      // A key that is missing or has another type.
      // ignore: avoid_catching_errors
    } on TypeError catch (error) {
      throw InvalidResponseFailure(reason: error.toString());
    }
    final readAt = _readAt = _now().toUtc();
    unawaited(_store.write(key, {'savedAt': readAt.toIso8601String(), 'data': json}));
    return value;
  }

  /// Whether the newest answer is older than [maxAge], or there is none yet.
  bool isOlderThan(Duration maxAge) => switch (_readAt) {
    null => true,
    final readAt => _now().difference(readAt).abs() >= maxAge,
  };
}

/// Shows the copy on disk at once and refreshes it in the background; without a copy it waits for the API. The app can stay in
/// memory for days, so an old answer is read again too when the person comes back to it.
abstract class CachedNotifier<T> extends AsyncNotifier<T> {
  /// How old a copy may be before it is read again. The API lets its public answers be kept for 30 seconds.
  Duration get maxAge => const Duration(seconds: 30);

  /// What to show. Watch everything it depends on here, before anything is awaited.
  FutureOr<CachedResource<T>> resource();

  /// Null until what it depends on is known.
  CachedResource<T>? _resource;

  /// The newest answer of [_renew], with what it was read from.
  (CachedResource<T>, T)? _renewed;

  @override
  Future<T> build() async {
    final ref = this.ref;
    _resource = null;
    _renewed = null;
    ref.listen(appActiveProvider, (_, active) {
      if (_resource case final resource? when active && resource.isOlderThan(maxAge)) unawaited(_renew(resource));
    });
    final found = this.resource();
    final resource = found is CachedResource<T> ? found : await found;
    // What it depends on changed meanwhile: a newer `build` decides.
    if (!ref.mounted) throw const CancelledFailure();
    _resource = resource;
    final copy = await resource.stored();
    if (copy == null) {
      try {
        return await resource.refresh();
      } on Failure {
        // The person came back to the app meanwhile, and that read worked.
        if (_renewed case (final source, final value) when identical(source, resource)) return value;
        rethrow;
      }
    }
    if (resource.isOlderThan(maxAge)) unawaited(Future.microtask(() => _renew(resource)));
    return copy;
  }

  /// Reads again. What is on screen stays until the new answer is there. Returns why it failed, or null.
  Future<Failure?> refresh() async => switch (_resource) {
    null => null,
    final resource => _renew(resource),
  };

  Future<Failure?> _renew(CachedResource<T> resource) async {
    try {
      final value = await resource.refresh();
      if (ref.mounted && identical(resource, _resource)) {
        _renewed = (resource, value);
        state = AsyncData(value);
      }
      return null;
    } on Failure catch (failure, stack) {
      // The state first: reading it runs a `build` that waits, which may take another resource.
      if (ref.mounted && !state.hasValue && identical(resource, _resource)) state = AsyncError(failure, stack);
      return failure;
    }
  }
}
