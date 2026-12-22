import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:meta/meta.dart';

/// A stored copy and when it was read from the API.
@immutable
final class Cached<T> {
  const Cached(this.value, this.savedAt);

  final T value;
  final DateTime savedAt;
}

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

  /// The copy on disk, or null when there is none or it does not fit this version of the app.
  Future<Cached<T>?> stored() async {
    try {
      final entry = await _store.read(key);
      if (entry is! Map<String, dynamic>) return null;
      return Cached(_decode(entry['data']), DateTime.parse(entry['savedAt'] as String));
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
    unawaited(_store.write(key, {'savedAt': _now().toUtc().toIso8601String(), 'data': json}));
    return value;
  }

  bool isFresh(Cached<T> copy, Duration maxAge) => _now().difference(copy.savedAt).abs() < maxAge;
}

/// Shows the copy on disk at once and refreshes it in the background; without a copy it waits for the API.
abstract class CachedNotifier<T> extends AsyncNotifier<T> {
  /// How old a copy may be before it is read again. The API lets its public answers be kept for 30 seconds.
  Duration get maxAge => const Duration(seconds: 30);

  /// What to show. Watch everything it depends on here.
  CachedResource<T> resource();

  late CachedResource<T> _resource;

  @override
  Future<T> build() async {
    final resource = _resource = this.resource();
    final copy = await resource.stored();
    if (copy == null) return resource.refresh();
    if (!resource.isFresh(copy, maxAge)) unawaited(Future.microtask(() => _renew(resource)));
    return copy.value;
  }

  /// Reads again. What is on screen stays until the new answer is there. Returns why it failed, or null.
  Future<Failure?> refresh() => _renew(_resource);

  Future<Failure?> _renew(CachedResource<T> resource) async {
    try {
      final value = await resource.refresh();
      if (ref.mounted && identical(resource, _resource)) state = AsyncData(value);
      return null;
    } on Failure catch (failure, stack) {
      // The state first: reading it runs a `build` that waits, which may take another resource.
      if (ref.mounted && !state.hasValue && identical(resource, _resource)) state = AsyncError(failure, stack);
      return failure;
    }
  }
}
