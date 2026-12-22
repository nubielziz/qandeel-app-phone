import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/application/notification_controllers.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/notifications/domain/notification_event.dart';
import 'package:imei_hub/features/notifications/domain/notifications_repository.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The unread count of the signed-in account, 0 to 100; null until it is known.
///
/// It asks only while somebody listens and the app is active, at most once a minute, and every five minutes while the live
/// stream is open, which brings every change by itself.
final class UnreadCountController extends Notifier<int?> {
  static const _floor = Duration(minutes: 1);
  static const _liveFloor = Duration(minutes: 5);
  static const _longestWait = Duration(minutes: 10);

  /// Answers that asking again cannot change. A count of the stream shows that asking works again.
  static const _refusals = {401, 403};

  late NotificationsRepository _repository;
  late DateTime Function() _clock;
  AccountFamily? _family;
  late RequestCancellation _reads;
  Timer? _timer;
  Future<void>? _running;
  bool _again = false;
  bool _stopped = false;
  bool _live = false;
  int _failures = 0;

  /// Counts of the stream so far: an answer that was asked for before one of them is older than it.
  int _told = 0;

  /// When the count was last asked or told.
  DateTime? _knownAt;

  /// The wait after a failure, which also holds back [refresh].
  DateTime? _heldSince;
  Duration _heldFor = Duration.zero;

  @override
  int? build() {
    _family = ref.watch(accountScopeOrNullProvider)?.family;
    _repository = ref.watch(notificationsRepositoryProvider);
    _clock = ref.watch(clockProvider);
    final feed = ref.watch(notificationFeedProvider);
    final reads = _reads = RequestCancellation();
    _running = null;
    _again = false;
    _stopped = false;
    _live = feed.isLive;
    _failures = 0;
    _told = 0;
    _knownAt = null;
    _heldSince = null;
    _heldFor = Duration.zero;

    final events = feed.events.listen(_onEvent);
    final status = feed.liveChanges.listen(_onLive);
    ref.listen(appActiveProvider, (_, active) {
      // A refusal can come from the network the phone was in, so a return asks once more.
      if (active) _stopped = false;
      _schedule();
    });
    ref.onAddListener(_schedule);
    ref.onResume(_schedule);
    ref.onDispose(() {
      _timer?.cancel();
      reads.cancel();
      unawaited(events.cancel());
      unawaited(status.cancel());
    });
    _schedule();
    return null;
  }

  /// Asks now, after an action: the minute does not count, a wait after a failure does. Never two requests at once: a call
  /// while one runs asks once more after it.
  Future<void> refresh() {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    final family = _family;
    if (family == null || _stopped || _left(_heldSince, _heldFor) > Duration.zero) return Future.value();
    // A poll that would fall due while this request runs would only ask for the same again.
    _timer?.cancel();
    return _running = _ask(family, _reads);
  }

  Future<void> _ask(AccountFamily family, RequestCancellation reads) async {
    do {
      _again = false;
      // Whatever wait there was is over: a device clock that is set back later must not bring it back.
      _heldSince = null;
      final told = _told;
      try {
        final count = await _repository.unreadCount(family, cancellation: reads);
        if (reads.isCancelled) return;
        _knownAt = _clock();
        _failures = 0;
        if (told == _told) state = count;
      } on Failure catch (failure) {
        if (reads.isCancelled) return;
        _knownAt = _clock();
        _onFailure(failure);
      }
    } while (_again && !_stopped && _left(_heldSince, _heldFor) == Duration.zero);
    _running = null;
    _schedule();
  }

  /// The last count stays on screen.
  void _onFailure(Failure failure) {
    if (failure case ApiFailure(:final status) when _refusals.contains(status)) {
      _stopped = true;
      return;
    }
    final Duration wait;
    if (failure case ApiFailure(isRateLimited: true, :final retryAfter)) {
      wait = retryAfter != null && retryAfter > _floor ? retryAfter : _floor;
    } else {
      // 1, 2, 4, 8 minutes and so on.
      wait = _floor * (1 << min(_failures++, 4));
    }
    _heldSince = _knownAt;
    _heldFor = wait < _longestWait ? wait : _longestWait;
  }

  void _onEvent(NotificationEvent event) {
    final count = switch (event) {
      NotificationArrived(:final unread) || UnreadChanged(:final unread) => unread,
      NotificationsRead(:final unread) => unread,
      NotificationsOutdated() => null,
    };
    if (count == null) return;
    _told++;
    _knownAt = _clock();
    _failures = 0;
    _heldSince = null;
    _stopped = false;
    state = count;
    _schedule();
  }

  void _onLive(bool live) {
    if (live == _live) return;
    _live = live;
    _schedule();
  }

  /// Sets the timer of the next read: the rest of the floor, or of a wait after a failure.
  void _schedule() {
    _timer?.cancel();
    if (_family == null || _stopped || _running != null) return;
    final floor = _left(_knownAt, _live ? _liveFloor : _floor);
    final held = _left(_heldSince, _heldFor);
    _timer = Timer(floor > held ? floor : held, () {
      // With nobody listening or the app away nothing is asked: the next listener or return schedules again.
      if (ref.isPaused || !ref.read(appActiveProvider)) return;
      // The timer is what ends a wait: the device clock can be set back and still show some of it left.
      _heldSince = null;
      unawaited(refresh());
    });
  }

  /// What is left of a wait of [length] that began at [since]. A device clock that was set back does not make it longer.
  Duration _left(DateTime? since, Duration length) {
    if (since == null) return Duration.zero;
    final passed = _clock().difference(since);
    if (passed.isNegative) return length;
    return passed < length ? length - passed : Duration.zero;
  }
}

final unreadCountProvider = NotifierProvider<UnreadCountController, int?>(UnreadCountController.new);
