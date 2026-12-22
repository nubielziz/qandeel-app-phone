import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:meta/meta.dart';

/// How one action (save, send, cancel) stands. A button reads it: disabled while [ActionRunning], a sentence on
/// [ActionFailed], and what comes next on [ActionDone].
@immutable
sealed class ActionState<T> {
  const ActionState();

  bool get isRunning => this is ActionRunning<T>;
  Failure? get failure => switch (this) {
    ActionFailed(:final failure) => failure,
    _ => null,
  };
}

final class ActionIdle<T> extends ActionState<T> {
  const ActionIdle();
}

final class ActionRunning<T> extends ActionState<T> {
  const ActionRunning();
}

final class ActionDone<T> extends ActionState<T> {
  const ActionDone(this.value);

  final T value;
}

final class ActionFailed<T> extends ActionState<T> {
  const ActionFailed(this.failure);

  @override
  final Failure failure;
}

/// A controller of one action. Subclasses add a method that calls [perform]; a second call while one runs does nothing, so a
/// double tap never sends twice.
abstract class ActionNotifier<T> extends Notifier<ActionState<T>> {
  @override
  ActionState<T> build() => const ActionIdle();

  /// Runs [action] and keeps its result in the state. Returns the value, or null when it failed, when another one is running and
  /// when nobody waits for it any more, because the screen was closed or the account changed.
  @protected
  Future<T?> perform(Future<T> Function() action) async {
    if (state.isRunning) return null;
    // Dead as soon as `build` runs again (another account), unlike `this.ref`: the answer then belongs to nobody on screen.
    final ref = this.ref;
    bool isOver() {
      // Runs a `build` that waits for the next frame. Without a screen there is no state left to read.
      if (ref.mounted) state;
      return !ref.mounted;
    }

    state = const ActionRunning();
    try {
      final value = await action();
      if (isOver()) return null;
      state = ActionDone(value);
      return value;
    } on Failure catch (failure) {
      if (!isOver()) state = failure is CancelledFailure ? const ActionIdle() : ActionFailed(failure);
      return null;
    }
  }

  /// [perform] for an action with a step after its answer, such as telling another controller: the controller then stays until
  /// that is done, although its screen is closed meanwhile.
  @protected
  Future<T?> performToEnd(Future<T> Function() action) async {
    final link = ref.keepAlive();
    try {
      return await perform(action);
    } finally {
      link.close();
    }
  }

  /// Forgets the last result (the form is opened again, the message was read).
  void reset() {
    if (!state.isRunning) state = const ActionIdle();
  }
}
