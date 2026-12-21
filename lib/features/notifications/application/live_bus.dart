import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/time/refresh_scheduler.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';

/// Where the live stream puts its events. Features listen here and never to the stream itself.
final class LiveBus {
  final StreamController<LiveEvent> _events = StreamController.broadcast(sync: true);

  Stream<LiveEvent> get events => _events.stream;

  void add(LiveEvent event) => _events.add(event);

  void dispose() => unawaited(_events.close());
}

final liveBusProvider = Provider<LiveBus>((ref) {
  final bus = LiveBus();
  ref.onDispose(bus.dispose);
  return bus;
});

extension LiveRefresh on Ref {
  /// Calls [refresh] after live events of these [categories], and after every [LiveResync]. Call it in `build`.
  ///
  /// Events are collected, so ten of them give one request.
  void refreshOnLive(Set<String> categories, void Function() refresh) {
    final scheduler = RefreshScheduler(refresh);
    final subscription = watch(liveBusProvider).events.listen((event) {
      final concerns = switch (event) {
        LiveResync() => true,
        LiveNotice(:final category) => categories.contains(category),
      };
      if (concerns) scheduler.request();
    });
    onDispose(() {
      unawaited(subscription.cancel());
      scheduler.dispose();
    });
  }
}
