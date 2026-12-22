import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';

/// For a controller that goes on after an `await` with a state of its own.
///
/// The object stays the same when `build` runs again for another account, so what comes back must ask whether its `build` still
/// counts. `ref.mounted` alone answers too late: a change of the session ends the `build` only when it runs again, which can wait
/// for the next frame, and an app in the background draws none.
mixin BuildLife<T> on Notifier<T> {
  /// Whether the `build` that gave [ref] is over; one that waits to run again runs now. Capture `this.ref` before the first
  /// `await`, and ask after every one that is followed by a request, a change of the state or a word to another controller.
  @protected
  bool isOver(Ref ref) {
    // Without a screen there may be no state left to read.
    if (ref.mounted) state;
    return !ref.mounted;
  }
}
