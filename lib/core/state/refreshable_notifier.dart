import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:meta/meta.dart';

/// Asks the API for the newest version of a value.
typedef Read<T> = Future<T> Function(RequestCancellation cancellation);

/// One answer of the API that is read again while it is on screen: a wallet, an order, a dashboard.
///
/// It is not an `AsyncNotifier` on purpose. That one carries its last value into the state after the next `build`, so the data of
/// an account would still be there after a sign-out. This one starts empty every time.
abstract class RefreshableNotifier<T> extends Notifier<AsyncValue<T>> {
  late Read<T> _read;
  RequestCancellation _reads = RequestCancellation();

  /// The number of the last read that started, and of the last one that counts: an older answer never replaces a newer one.
  int _started = 0;
  int _shown = 0;

  /// What to read. It runs in every `build`: watch here what the answer depends on (`ref.watchAccountScope()` first), and use
  /// only what was watched in the function you return. A `Failure` thrown here becomes the state.
  @protected
  Read<T> source();

  @override
  AsyncValue<T> build() {
    final reads = _reads = RequestCancellation();
    ref.onDispose(reads.cancel);
    try {
      _read = source();
    } on Failure catch (failure, stack) {
      _read = (_) => Future.error(failure, stack);
      return AsyncError(failure, stack);
    }
    unawaited(refresh());
    return AsyncLoading<T>();
  }

  /// Reads again. What is on screen stays until the new answer is there; a failure keeps it too, and is returned.
  Future<Failure?> refresh() async {
    final reads = _reads;
    final number = ++_started;
    try {
      final value = await _read(reads);
      if (!_isOver(reads) && number > _shown) {
        _shown = number;
        state = AsyncData(value);
      }
      return null;
    } on CancelledFailure {
      return null;
    } on Failure catch (failure, stack) {
      // While a newer read still runs, that one decides.
      if (!_isOver(reads) && number == _started && !state.hasValue) state = AsyncError(failure, stack);
      return failure;
    }
  }

  /// Whether the `build` that started [reads] is over. A change that it watched ends it only when `build` runs again, which can
  /// wait for the next frame; reading the state runs it now.
  bool _isOver(RequestCancellation reads) {
    // Without a screen there may be no state left to read.
    if (!reads.isCancelled) state;
    return reads.isCancelled;
  }

  /// Shows a newer version that came another way: an action's answer, a live event. Reads that already run are dropped.
  @protected
  void show(T value) {
    _shown = _started;
    state = AsyncData(value);
  }
}
