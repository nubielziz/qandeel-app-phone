import 'dart:async';

/// Collects refresh wishes: many events give one refresh, and refreshes keep a distance.
final class RefreshScheduler {
  RefreshScheduler(
    this._run, {
    this.collect = const Duration(milliseconds: 400),
    this.minGap = const Duration(seconds: 2),
  });

  final void Function() _run;

  /// Wishes within this window share one refresh.
  final Duration collect;

  /// The least time between two refreshes.
  final Duration minGap;

  Timer? _timer;
  Timer? _gap;
  bool _wantedInGap = false;

  /// Asks for a refresh. Later wishes join it and do not push it back, so a steady stream cannot postpone it for ever.
  void request() {
    if (_gap != null) {
      _wantedInGap = true;
      return;
    }
    _timer ??= Timer(collect, _fire);
  }

  void _fire() {
    _timer = null;
    _gap = Timer(minGap, () {
      _gap = null;
      if (_wantedInGap) {
        _wantedInGap = false;
        _fire();
      }
    });
    _run();
  }

  void dispose() {
    _timer?.cancel();
    _gap?.cancel();
  }
}
