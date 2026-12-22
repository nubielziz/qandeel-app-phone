import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/live/live_connection.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/features/notifications/application/account_stream.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/data/stream_frames.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/notifications/domain/notification_event.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// What the inbox of the signed-in account is told: the frames of its live stream and the reads made in this app. It closes
/// when the account changes.
final class NotificationFeed {
  NotificationFeed(this._connection);

  final LiveConnection? _connection;
  final StreamController<NotificationEvent> _events = StreamController.broadcast(sync: true);
  bool _closed = false;

  Stream<NotificationEvent> get events => _events.stream;

  bool get isLive => _connection?.status == LiveStatus.open;

  /// Whether the live stream is open, after each change.
  Stream<bool> get liveChanges =>
      _connection?.statusChanges.map((status) => status == LiveStatus.open) ?? const Stream.empty();

  /// True once its account is gone: what was asked for that account concerns nobody any more.
  bool get isClosed => _closed;

  void add(NotificationEvent event) {
    if (!isClosed) _events.add(event);
  }

  void dispose() {
    _closed = true;
    // A listener may cause this from inside an event, and a stream cannot be closed while it delivers.
    scheduleMicrotask(() => unawaited(_events.close()));
  }
}

/// The one reader of the account's stream for notifications, which also feeds the [LiveBus]. Keep it listened to for as long
/// as the app runs, so that it works while no notification screen is open.
final notificationFeedProvider = Provider<NotificationFeed>((ref) {
  final bus = ref.watch(liveBusProvider);
  final connection = ref.watch(accountStreamProvider);
  final feed = NotificationFeed(connection);
  ref.onDispose(feed.dispose);
  if (connection == null) return feed;

  final frames = connection.events.listen((frame) {
    final event = notificationEventOf(frame);
    if (event == null) return;
    if (event case NotificationArrived(:final item, :final category)) {
      bus.add(LiveNotice(category: category, event: item.event, link: item.link));
    }
    feed.add(event);
  });
  final gaps = connection.readAgain.listen((_) {
    bus.add(const LiveResync());
    feed.add(const NotificationsOutdated());
  });
  ref
    // The account itself can have changed too: its rank, its name, a confirmed address.
    ..refreshOnLive(const {}, () => unawaited(ref.read(sessionControllerProvider.notifier).reloadAccount()))
    ..listen(appActiveProvider, (_, active) {
      if (active) feed.add(const NotificationsOutdated());
    })
    ..onDispose(() {
      unawaited(frames.cancel());
      unawaited(gaps.cancel());
    });
  return feed;
});
