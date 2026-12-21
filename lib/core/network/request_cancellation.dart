/// Cancels one or more running requests, without tying callers to the HTTP package.
///
/// A cancelled request fails with `CancelledFailure`. In a provider: `ref.onDispose(cancellation.cancel)`.
final class RequestCancellation {
  final List<void Function()> _listeners = [];
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final listener in List.of(_listeners)) {
      listener();
    }
    _listeners.clear();
  }

  /// Calls [listener] on cancel (at once when it already happened). Returns the function that stops listening.
  void Function() onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
      return () {};
    }
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }
}
