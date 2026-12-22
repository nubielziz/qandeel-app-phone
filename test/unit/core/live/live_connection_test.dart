import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/live/live_connection.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';

/// One request the connection made, answered by hand.
final class _Attempt {
  _Attempt(this._time, this.cursor, this.cancellation);

  final FakeAsync _time;
  final String? cursor;
  final RequestCancellation cancellation;
  final controller = StreamController<ServerEvent>();

  bool get closed => cancellation.isCancelled && !controller.hasListener;

  void raw(String name, String data, {String? id}) {
    controller.add(ServerEvent(name: name, data: data, id: id));
    _time.flushMicrotasks();
  }

  void frame(String name, Object? data, {String? id}) => raw(name, jsonEncode(data), id: id);

  void ready({bool resumed = false}) => frame('ready', {'v': 1, 'heartbeatMs': 15000, 'resumed': resumed});

  void bye(String reason) => frame('bye', {'reason': reason});

  void end() {
    unawaited(controller.close());
    _time.flushMicrotasks();
  }

  void fail(Object error) {
    controller.addError(error);
    end();
  }

  void refuse(int status, {Duration? retryAfter}) =>
      fail(ApiFailure(status: status, code: 'REFUSED', retryAfter: retryAfter));
}

/// A connection over a stream the test plays, on fake time.
final class _Harness {
  _Harness(this.time, {EventKey? keyOf}) {
    final clock = time.getClock(DateTime.utc(2026, 11, 15));
    connection = LiveConnection(
      open: (cursor, cancellation) {
        final attempt = _Attempt(time, cursor, cancellation);
        attempts.add(attempt);
        return attempt.controller.stream;
      },
      clock: () => clock.now().add(clockError),
      random: () => random,
      keyOf: keyOf,
    );
    connection.statusChanges.listen(statuses.add);
    connection.events.listen(events.add);
    connection.readAgain.listen(readAgain.add);
  }

  final FakeAsync time;
  late final LiveConnection connection;
  final attempts = <_Attempt>[];
  final statuses = <LiveStatus>[];
  final events = <LiveStreamEvent>[];
  final readAgain = <ReadAgainReason>[];

  /// 0.5 is the middle of every spread, so the waits are exact.
  double random = 0.5;

  /// How far the device clock is off; timers do not care.
  Duration clockError = Duration.zero;

  _Attempt get last => attempts.last;

  List<int> get ids => [for (final event in events) (event.data! as Map<String, dynamic>)['id'] as int];

  void start() {
    connection.start();
    time.flushMicrotasks();
  }

  void open() {
    start();
    last.ready();
  }

  void elapse(Duration duration) => time.elapse(duration);

  /// How long it takes until the next attempt is made.
  Duration untilNextAttempt() {
    final before = attempts.length;
    var waited = Duration.zero;
    const step = Duration(milliseconds: 100);
    while (attempts.length == before) {
      if (waited > const Duration(minutes: 10)) fail('No new attempt');
      elapse(step);
      waited += step;
    }
    return waited;
  }

  /// Makes no attempt for [wait] less a millisecond, and one right after.
  void expectNextAttemptAfter(Duration wait) {
    final before = attempts.length;
    elapse(wait - const Duration(milliseconds: 1));
    expect(attempts, hasLength(before), reason: 'too early for $wait');
    elapse(const Duration(milliseconds: 1));
    expect(attempts, hasLength(before + 1), reason: 'nothing after $wait');
  }
}

Duration _seconds(int seconds) => Duration(seconds: seconds);

String? _itemKey(LiveStreamEvent event) =>
    event.name == 'notification.created' ? '${(event.data! as Map<String, dynamic>)['id']}' : null;

void _test(String description, void Function(_Harness harness) body, {EventKey? keyOf}) {
  test(description, () {
    fakeAsync((time) {
      final harness = _Harness(time, keyOf: keyOf);
      body(harness);
      harness.connection.dispose();
      time.flushMicrotasks();
      expect(time.pendingTimers, isEmpty);
    });
  });
}

void main() {
  group('a stream', () {
    _test('opens without a cursor, is open after ready and hands on what it gets', (h) {
      expect(h.connection.status, LiveStatus.idle);
      h.start();
      expect(h.last.cursor, isNull);
      expect(h.connection.status, LiveStatus.connecting);
      h.last.ready();
      expect(h.connection.status, LiveStatus.open);
      expect(h.statuses, [LiveStatus.connecting, LiveStatus.open]);

      h.last.frame('notification.created', {'id': 7}, id: 'i7');
      h.last.frame('hb', 1794735015, id: 'i7');
      final event = h.events.single;
      expect((event.name, event.id), ('notification.created', 'i7'));
      expect(event.data, {'id': 7});
      expect(h.readAgain, isEmpty);
    });

    _test('starts only once', (h) {
      h.start();
      h.start();
      expect(h.attempts, hasLength(1));
    });

    _test('drops data that is not JSON and keeps going', (h) {
      h.open();
      h.last.raw('unread.changed', '{not json');
      h.last.raw('ready', '{not json');
      h.last.frame('unread.changed', {'unread': 2});
      expect(h.events.single.data, {'unread': 2});
      expect(h.connection.status, LiveStatus.open);
    });

    _test('drops a ready, resync or bye of the wrong shape', (h) {
      h.start();
      h.last.frame('ready', <Object>[]);
      expect(h.connection.status, LiveStatus.connecting);
      h.last.ready();
      h.last.frame('resync', <String, Object>{});
      h.last.frame('resync', {'topics': 'inbox'});
      h.last.frame('bye', 'max_age');
      h.last.frame('bye', {'reason': 5});
      h.last.frame('hb', 'not a number');
      expect(h.readAgain, isEmpty);
      expect(h.events, isEmpty);
      expect(h.connection.status, LiveStatus.open);
      expect(h.attempts, hasLength(1));
    });

    test('goes on when a listener throws', () {
      final errors = <Object>[];
      fakeAsync((time) {
        final h = _Harness(time);
        runZonedGuarded(() {
          h.connection.events.listen((_) => throw StateError('events'));
          h.connection.readAgain.listen((_) => throw StateError('readAgain'));
          h.connection.statusChanges.listen((_) => throw StateError('status'));
        }, (error, _) => errors.add(error));
        final counts = <Object?>[];
        h.connection.events.listen((event) => counts.add(event.data));
        h.open();
        h.last.frame('unread.changed', 1);
        h.last.frame('unread.changed', 2);
        h.last.frame('resync', {'topics': <String>[]});
        expect(counts, [1, 2]);
        expect(h.readAgain, [ReadAgainReason.resync]);
        expect(h.connection.status, LiveStatus.open);
        expect(errors, hasLength(5));
        h.connection.dispose();
      });
    });

    _test('ignores what a connection it left still sends', (h) {
      h.open();
      final old = h.last;
      old.controller.add(const ServerEvent(name: 'unread.changed', data: '1'));
      h.connection.stop();
      h.time.flushMicrotasks();
      old.frame('unread.changed', 9);
      old.refuse(503);
      expect(old.closed, isTrue);
      expect(h.events, isEmpty);
      expect(h.connection.status, LiveStatus.idle);
      expect(h.time.pendingTimers, isEmpty);
    });
  });

  group('the cursor', () {
    _test('is the last event id, sent on every reconnect', (h) {
      h.open();
      h.last.frame('notification.created', {'id': 12}, id: 'i12');
      h.last.frame('unread.changed', 1, id: '');
      h.last.end();
      h.elapse(_seconds(5));
      expect(h.last.cursor, 'i12');
      // A new connection that has sent no id yet does not take the cursor away.
      h.last.ready();
      h.last.end();
      h.elapse(_seconds(5));
      expect(h.last.cursor, 'i12');
    });

    _test('moves with a frame that is dropped, and never takes an id the API would refuse', (h) {
      h.open();
      h.last.raw('unread.changed', '{', id: 'i' * 64);
      h.last.frame('hb', 1, id: 'i' * 65);
      h.last.end();
      h.elapse(_seconds(5));
      expect(h.last.cursor, 'i' * 64);
    });

    _test('is forgotten by stop, with the history of ready and of events', (h) {
      h.open();
      h.last.frame('notification.created', {'id': 1}, id: 'i1');
      h.connection.stop();
      h.time.flushMicrotasks();
      expect(h.connection.status, LiveStatus.idle);
      expect(h.last.closed, isTrue);
      expect(h.time.pendingTimers, isEmpty);

      h.open();
      expect(h.last.cursor, isNull);
      h.last.frame('notification.created', {'id': 1}, id: 'i1');
      expect(h.readAgain, isEmpty);
      expect(h.ids, [1, 1]);
    }, keyOf: _itemKey);
  });

  group('bye', () {
    for (final reason in ['max_age', 'reauth']) {
      _test('$reason comes back within two seconds, with the cursor', (h) {
        h.open();
        h.last.frame('notification.created', {'id': 3}, id: 'i3');
        final first = h.last;
        h.random = 0.25;
        first.bye(reason);
        expect(first.closed, isTrue);
        expect(h.connection.status, LiveStatus.waiting);
        h.expectNextAttemptAfter(const Duration(milliseconds: 500));
        expect(h.last.cursor, 'i3');
      });
    }

    for (final reason in ['shutdown', 'session_ended', 'something_new']) {
      _test('$reason backs off', (h) {
        h.open();
        h.last.bye(reason);
        h.expectNextAttemptAfter(_seconds(5));
      });
    }

    _test('for session_ended is followed by a 401 that stops the connection', (h) {
      h.open();
      h.last.bye('session_ended');
      h.elapse(_seconds(5));
      h.last.refuse(401);
      expect(h.connection.status, LiveStatus.stopped);
      h.elapse(const Duration(minutes: 10));
      expect(h.attempts, hasLength(2));
    });
  });

  group('back-off', () {
    _test('is 5 s after a stream that was open, then 10, 20 and 60 s for refusals in a row; ready resets it', (h) {
      h.open();
      final waits = <Duration>[];
      h.last.end();
      waits.add(h.untilNextAttempt());
      for (var refusal = 0; refusal < 4; refusal++) {
        h.last.refuse(503);
        waits.add(h.untilNextAttempt());
      }
      expect(waits, [_seconds(5), _seconds(10), _seconds(20), _seconds(60), _seconds(60)]);

      h.last.ready();
      h.last.end();
      expect(h.untilNextAttempt(), _seconds(5));
      // And the count of refusals started over too.
      h.last.refuse(500);
      expect(h.untilNextAttempt(), _seconds(10));
    });

    _test('doubles up to 60 s when the network fails, which is not a refusal', (h) {
      h.open();
      final waits = <Duration>[];
      for (var i = 0; i < 7; i++) {
        h.last.fail(const NetworkFailure());
        waits.add(h.untilNextAttempt());
      }
      expect(waits, [
        for (final s in [5, 10, 20, 40, 60, 60, 60]) _seconds(s),
      ]);
    });

    _test('also follows an error of the body that is no failure of the app', (h) {
      h.open();
      h.last.fail(const FormatException('cut in the middle of a character'));
      h.expectNextAttemptAfter(_seconds(5));
    });

    for (final (random, wait) in [(0.0, const Duration(seconds: 4)), (1.0, const Duration(seconds: 6))]) {
      _test('varies by plus or minus 20 % ($wait)', (h) {
        h.open();
        h.random = random;
        h.last.end();
        h.expectNextAttemptAfter(wait);
      });
    }
  });

  group('the watchdog', () {
    _test('reconnects when nothing, not even hb, arrived for 45 s; any frame starts the count again', (h) {
      h.open();
      h.elapse(_seconds(30));
      h.last.frame('hb', 1);
      h.elapse(_seconds(30));
      h.last.raw('something', 'not even JSON');
      h.elapse(const Duration(milliseconds: 44999));
      expect(h.connection.status, LiveStatus.open);
      h.elapse(const Duration(milliseconds: 1));
      h.time.flushMicrotasks();
      expect(h.attempts.single.closed, isTrue);
      expect(h.connection.status, LiveStatus.waiting);
      h.expectNextAttemptAfter(_seconds(5));
    });

    _test('also guards a connection that never says ready', (h) {
      h.start();
      h.elapse(_seconds(45));
      expect(h.attempts.single.closed, isTrue);
      h.expectNextAttemptAfter(_seconds(5));
    });
  });

  group('a refusal', () {
    for (final status in [401, 403, 404, 422]) {
      _test('$status stops the connection until it is started again', (h) {
        h.open();
        h.last.frame('unread.changed', 1, id: 'i1');
        h.last.end();
        h.elapse(_seconds(5));
        h.last.refuse(status);
        expect(h.connection.status, LiveStatus.stopped);
        expect(h.statuses.last, LiveStatus.stopped);
        expect(h.time.pendingTimers, isEmpty);
        h.connection
          ..pause()
          ..resume();
        h.elapse(const Duration(minutes: 10));
        expect(h.connection.status, LiveStatus.stopped);
        expect(h.attempts, hasLength(2));

        h.start();
        expect(h.attempts, hasLength(3));
        expect(h.last.cursor, isNull);
      });
    }

    for (final (retryAfter, wait) in [
      (null, const Duration(seconds: 60)),
      (const Duration(seconds: 10), const Duration(seconds: 60)),
      (const Duration(seconds: 120), const Duration(seconds: 120)),
    ]) {
      _test('429 with Retry-After $retryAfter waits $wait', (h) {
        h.random = 0;
        h.start();
        h.last.refuse(429, retryAfter: retryAfter);
        h.expectNextAttemptAfter(wait);
      });
    }

    _test('429 adds up to 20 % to its wait, never takes from it', (h) {
      h.random = 1;
      h.start();
      h.last.refuse(429, retryAfter: _seconds(100));
      h.expectNextAttemptAfter(_seconds(120));
    });
  });

  group('the app', () {
    _test('that is left closes the connection at once; coming back opens it again with the cursor', (h) {
      h.open();
      h.last.frame('hb', 1, id: 'i3');
      h.connection
        ..pause()
        ..pause();
      h.time.flushMicrotasks();
      expect(h.last.closed, isTrue);
      expect(h.connection.status, LiveStatus.idle);
      expect(h.time.pendingTimers, isEmpty);

      h.elapse(const Duration(minutes: 10));
      h.connection.resume();
      expect(h.attempts, hasLength(2));
      expect(h.last.cursor, 'i3');
      h.last.ready(resumed: true);
      expect(h.readAgain, [ReadAgainReason.ready]);
    });

    _test('cuts a back-off short when it comes back', (h) {
      h.start();
      for (var i = 0; i < 3; i++) {
        h.last.fail(const NetworkFailure());
        h.untilNextAttempt();
      }
      h.last.fail(const NetworkFailure());
      h.elapse(_seconds(6));
      h.connection
        ..pause()
        ..resume();
      expect(h.attempts, hasLength(5));
    });

    _test('never makes it connect more often than every 5 s', (h) {
      h.open();
      for (var i = 0; i < 4; i++) {
        h.elapse(_seconds(1));
        h.connection
          ..pause()
          ..resume();
      }
      expect(h.attempts, hasLength(1));
      expect(h.connection.status, LiveStatus.waiting);
      h.expectNextAttemptAfter(_seconds(1));
    });

    // The random value of each case makes its wait exactly 60 s.
    for (final (name, status, earlier, random) in [('a 429 wait', 429, 0, 0.0), ('the third refusal', 503, 2, 0.5)]) {
      _test('does not cut the minute after $name short', (h) {
        h.random = random;
        h.start();
        for (var i = 0; i < earlier; i++) {
          h.last.refuse(503);
          h.untilNextAttempt();
        }
        h.last.refuse(status);
        h.elapse(_seconds(20));
        h.connection
          ..pause()
          ..resume()
          ..pause();
        h.elapse(_seconds(10));
        h.connection.resume();
        expect(h.connection.status, LiveStatus.waiting);
        h.expectNextAttemptAfter(_seconds(30));
      });
    }

    _test('waits at most 5 s when the device clock was set back while it was away', (h) {
      h.open();
      h.connection.pause();
      h.clockError = const Duration(days: -1);
      h.connection.resume();
      h.expectNextAttemptAfter(_seconds(5));
    });

    _test('waits at most the whole long wait again when the device clock was set back', (h) {
      h.random = 0;
      h.start();
      h.last.refuse(429, retryAfter: _seconds(120));
      h.connection.pause();
      h.clockError = const Duration(days: -1);
      h.connection.resume();
      h.expectNextAttemptAfter(_seconds(120));
    });

    _test('coming back starts the back-off over', (h) {
      h.start();
      for (var i = 0; i < 5; i++) {
        h.last.fail(const NetworkFailure());
        h.untilNextAttempt();
      }
      h.connection.pause();
      h.elapse(const Duration(hours: 1));
      h.connection.resume();
      h.last.fail(const NetworkFailure());
      h.expectNextAttemptAfter(_seconds(5));
    });

    _test('that is away when the connection starts keeps it closed until it comes back', (h) {
      h.connection.pause();
      h.start();
      expect(h.attempts, isEmpty);
      expect(h.connection.status, LiveStatus.idle);
      h.connection.resume();
      expect(h.attempts, hasLength(1));
    });

    _test('coming back does not start a connection that was stopped', (h) {
      h.open();
      h.connection
        ..pause()
        ..stop()
        ..resume();
      h.elapse(const Duration(minutes: 1));
      expect(h.attempts, hasLength(1));
    });
  });

  group('events', () {
    _test('are delivered once by their key, also across reconnects', (h) {
      h.open();
      h.last.frame('notification.created', {'id': 5});
      h.last.frame('notification.created', {'id': 5});
      h.last.frame('notification.created', {'id': 6});
      h.last.end();
      h.elapse(_seconds(5));
      h.last.ready(resumed: true);
      h.last.frame('notification.created', {'id': 5});
      expect(h.ids, [5, 6]);
    }, keyOf: _itemKey);

    _test('without a key are never duplicates, and names keep their keys apart', (h) {
      h.open();
      h.last.frame('unread.changed', 3);
      h.last.frame('unread.changed', 3);
      h.last.frame('ticket.read', 3);
      expect(h.events, hasLength(3));
    }, keyOf: (event) => event.name == 'ticket.read' ? 'same' : null);

    _test('are remembered for the last 500 keys only', (h) {
      h.open();
      for (var id = 0; id <= 500; id++) {
        h.last.frame('notification.created', {'id': id});
      }
      h.events.clear();
      h.last.frame('notification.created', {'id': 1});
      h.last.frame('notification.created', {'id': 500});
      h.last.frame('notification.created', {'id': 0});
      expect(h.ids, [0]);
    }, keyOf: _itemKey);
  });

  group('read again', () {
    _test('after a resync, and after every ready but the first', (h) {
      h.open();
      expect(h.readAgain, isEmpty);
      h.last.frame('resync', {
        'topics': ['inbox'],
      });
      expect(h.readAgain, [ReadAgainReason.resync]);
      h.last.end();
      h.elapse(_seconds(5));
      h.last.ready();
      expect(h.readAgain, [ReadAgainReason.resync, ReadAgainReason.ready]);
    });

    _test('after a first ready that resumed', (h) {
      h.start();
      h.last.ready(resumed: true);
      expect(h.readAgain, [ReadAgainReason.ready]);
    });

    for (final (what, missed) in <(String, void Function(_Harness))>[
      ('the network failed', (h) => h.last.fail(const NetworkFailure())),
      ('the API was in maintenance', (h) => h.last.refuse(503)),
      ('the API asked for a wait', (h) => h.last.refuse(429)),
      ('the API said goodbye', (h) => h.last.bye('shutdown')),
      (
        'the app was left',
        (h) => h.connection
          ..pause()
          ..resume(),
      ),
    ]) {
      _test('after a first ready that came late because $what', (h) {
        h.start();
        missed(h);
        h.untilNextAttempt();
        h.last.ready();
        expect(h.readAgain, [ReadAgainReason.ready]);
      });
    }

    _test('after a first ready that came late because the app was left for minutes', (h) {
      h.start();
      h.connection.pause();
      h.elapse(const Duration(minutes: 10));
      h.connection.resume();
      expect(h.attempts, hasLength(2));
      h.last.ready();
      expect(h.readAgain, [ReadAgainReason.ready]);
    });

    _test('after a start that follows a refusal, but not after one that follows a stop', (h) {
      h.start();
      h.last.refuse(403);
      h.open();
      expect(h.readAgain, [ReadAgainReason.ready]);
      h.connection.stop();
      h.open();
      expect(h.readAgain, hasLength(1));
    });
  });

  group('after dispose', () {
    _test('the request is cancelled and nothing happens any more', (h) {
      h.open();
      final attempt = h.last;
      h.connection.dispose();
      h.time.flushMicrotasks();
      attempt.frame('unread.changed', 1);
      h.connection
        ..pause()
        ..resume()
        ..stop();
      h.elapse(const Duration(minutes: 10));
      expect(attempt.closed, isTrue);
      expect(h.attempts, hasLength(1));
      expect(h.events, isEmpty);
      expect(h.time.pendingTimers, isEmpty);
    });

    _test('no status arrives, not even one published just before', (h) {
      h.connection.start();
      h.connection.dispose();
      h.time.flushMicrotasks();
      h.connection.start();
      h.time.flushMicrotasks();
      expect(h.statuses, isEmpty);
      expect(h.connection.status, LiveStatus.idle);
      expect(h.attempts, hasLength(1));
    });

    _test('a listener may dispose from inside an event', (h) {
      h.connection.events.listen((_) => h.connection.dispose());
      h.open();
      h.last.frame('unread.changed', 1);
      expect(h.last.closed, isTrue);
      expect(h.time.pendingTimers, isEmpty);
    });
  });
}
