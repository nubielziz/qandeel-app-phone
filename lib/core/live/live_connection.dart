import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';

/// Makes one attempt to open a stream. [cursor] is the `cursor` query; null until the stream sent an event id.
typedef OpenStream = Stream<ServerEvent> Function(String? cursor, RequestCancellation cancellation);

/// Names an event for the duplicate check, or null for an event that is never a duplicate.
typedef EventKey = String? Function(LiveStreamEvent event);

/// Keeps one live stream of the API open: it reconnects with a back-off and the cursor, drops repeated events and says when
/// whatever is on screen must be read again.
final class LiveConnection {
  LiveConnection({required this._open, required this._clock, this._keyOf, double Function()? random})
    : _random = random ?? Random().nextDouble;

  static const _firstBackoff = Duration(seconds: 5);
  static const _longestBackoff = Duration(seconds: 60);

  /// The least wait after a 429, and the wait from the third refusal in a row.
  static const _longWait = Duration(seconds: 60);
  static const _jitter = 0.2;

  /// The API sends a heartbeat every 15 seconds: this much silence means the connection is dead.
  static const _silence = Duration(seconds: 45);

  /// After a planned end the apps come back within this spread, so they do not all return at one instant.
  static const _spread = Duration(seconds: 2);

  /// The API limits how often a stream may be opened, and a person can switch between apps quickly.
  static const _resumeGap = Duration(seconds: 5);
  static const _seenLimit = 500;
  static const _longestCursor = 64;

  /// Refusals that no later try can change by itself.
  static const _hopeless = {401, 403, 404, 422};

  final OpenStream _open;
  final DateTime Function() _clock;
  final EventKey? _keyOf;
  final double Function() _random;

  final _events = StreamController<LiveStreamEvent>.broadcast(sync: true);
  final _readAgain = StreamController<ReadAgainReason>.broadcast(sync: true);
  final _statusChanges = StreamController<LiveStatus>.broadcast();
  final _seen = <String>{};

  LiveStatus _status = LiveStatus.idle;
  bool _started = false;
  bool _paused = false;
  bool _disposed = false;
  RequestCancellation? _request;
  StreamSubscription<ServerEvent>? _subscription;
  Timer? _retry;
  Timer? _watchdog;
  String? _cursor;

  /// Events may have passed unheard: the connection was open before, had to wait for its turn, or the app was away. The next
  /// `ready` then has everything on screen read again.
  bool _hasGap = false;
  int _attempts = 0;
  int _refusals = 0;
  DateTime? _lastAttempt;

  /// The long wait that is running: coming back to the app does not cut it short.
  DateTime? _heldSince;
  Duration _heldFor = Duration.zero;

  LiveStatus get status => _status;
  Stream<LiveStatus> get statusChanges => _statusChanges.stream.where((_) => !_disposed);

  /// Every event but the connection's own (`ready`, `hb`, `resync`, `bye`).
  Stream<LiveStreamEvent> get events => _events.stream;
  Stream<ReadAgainReason> get readAgain => _readAgain.stream;

  /// Connects and stays connected until [stop]. Does nothing while it already does; after [stop] or a refusal it begins
  /// afresh, without the cursor and history of before.
  void start() {
    if (_started || _disposed) return;
    _started = true;
    _cursor = null;
    _seen.clear();
    _hasGap = _status == LiveStatus.stopped;
    _attempts = 0;
    _refusals = 0;
    _lastAttempt = null;
    _heldSince = null;
    if (_paused) {
      _publish(LiveStatus.idle);
    } else {
      _connect();
    }
  }

  /// Leaves the stream.
  void stop() {
    _started = false;
    _drop();
    _publish(LiveStatus.idle);
  }

  /// Closes the connection while the app is not active; the cursor and history stay.
  void pause() {
    if (_paused) return;
    _paused = true;
    if (!_started) return;
    _hasGap = true;
    _drop();
    _publish(LiveStatus.idle);
  }

  /// Connects again after [pause]: at once, unless a long wait is running or the last try was a moment ago. The back-off
  /// starts over.
  void resume() {
    if (!_paused) return;
    _paused = false;
    if (!_started) return;
    _attempts = 0;
    _refusals = 0;
    final gap = _left(_lastAttempt, _resumeGap);
    final held = _left(_heldSince, _heldFor);
    final wait = gap > held ? gap : held;
    if (wait > Duration.zero) {
      _waitFor(wait);
    } else {
      _connect();
    }
  }

  /// What is left of a wait of [length] that began at [since]. A device clock that was set back does not make it longer.
  Duration _left(DateTime? since, Duration length) {
    if (since == null) return Duration.zero;
    final passed = _clock().difference(since);
    return passed.isNegative ? length : length - passed;
  }

  /// Stops for good and closes the streams of this object. Nothing is heard after it.
  void dispose() {
    _disposed = true;
    stop();
    // A listener may dispose from inside an event, and a stream cannot be closed while it delivers.
    scheduleMicrotask(() {
      unawaited(_events.close());
      unawaited(_readAgain.close());
      unawaited(_statusChanges.close());
    });
  }

  void _connect() {
    _drop();
    _lastAttempt = _clock();
    _heldSince = null;
    _publish(LiveStatus.connecting);
    final request = _request = RequestCancellation();
    _subscription = _open(_cursor, request).listen(_onEvent, onError: _onError, onDone: _backOff);
    _expectFrame();
  }

  /// Forgets the running attempt and the timers: nothing of them is heard any more.
  void _drop() {
    _retry?.cancel();
    _watchdog?.cancel();
    // A request that is cancelled may still end in an error, which nobody needs.
    _subscription?.cancel().ignore();
    _subscription = null;
    _request?.cancel();
    _request = null;
  }

  void _expectFrame() {
    _watchdog?.cancel();
    _watchdog = Timer(_silence, _backOff);
  }

  void _onEvent(ServerEvent event) {
    _expectFrame();
    final id = event.id;
    if (id != null && id.isNotEmpty && id.length <= _longestCursor) _cursor = id;
    final Object? data;
    try {
      data = jsonDecode(event.data);
    } on FormatException {
      return;
    }
    switch (event.name) {
      case 'ready':
        if (data is Map) _onReady(resumed: data['resumed'] == true);
      case 'hb':
        break;
      case 'resync':
        if (data case {'topics': List<Object?> _}) _readAgain.add(ReadAgainReason.resync);
      case 'bye':
        if (data case {'reason': final String reason}) _onBye(reason);
      default:
        _deliver(LiveStreamEvent(name: event.name, data: data, id: event.id));
    }
  }

  void _onReady({required bool resumed}) {
    _attempts = 0;
    _refusals = 0;
    final again = _hasGap || resumed;
    _hasGap = true;
    _publish(LiveStatus.open);
    if (again) _readAgain.add(ReadAgainReason.ready);
  }

  void _onBye(String reason) {
    if (reason == 'max_age' || reason == 'reauth') {
      _waitFor(_spread * _random());
    } else {
      _backOff();
    }
  }

  void _deliver(LiveStreamEvent event) {
    if (_keyOf?.call(event) case final key?) {
      if (!_seen.add('${event.name}\u0000$key')) return;
      if (_seen.length > _seenLimit) _seen.remove(_seen.first);
    }
    _events.add(event);
  }

  void _onError(Object error) {
    // A connection that broke, not an answer of the API.
    if (error is! ApiFailure) {
      _backOff();
    } else if (_hopeless.contains(error.status)) {
      _started = false;
      _drop();
      _publish(LiveStatus.stopped);
    } else if (error.status == 429) {
      final asked = error.retryAfter ?? Duration.zero;
      _hold((asked > _longWait ? asked : _longWait) * (1 + _random() * _jitter));
    } else if (++_refusals >= 3) {
      _hold(_varied(_longWait));
    } else {
      _backOff();
    }
  }

  /// 5 s, 10 s, 20 s and so on, up to 60 s. Only `ready` starts it over.
  void _backOff() {
    final doubled = _firstBackoff * (1 << min(_attempts++, 4));
    _waitFor(_varied(doubled < _longestBackoff ? doubled : _longestBackoff));
  }

  Duration _varied(Duration wait) => wait * (1 + (_random() * 2 - 1) * _jitter);

  void _hold(Duration wait) {
    _heldSince = _clock();
    _heldFor = wait;
    _waitFor(wait);
  }

  void _waitFor(Duration wait) {
    _hasGap = true;
    _drop();
    _publish(LiveStatus.waiting);
    _retry = Timer(wait, _connect);
  }

  void _publish(LiveStatus next) {
    if (next == _status) return;
    _status = next;
    _statusChanges.add(next);
  }
}
