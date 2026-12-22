import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/live/live_connection.dart';
import 'package:imei_hub/core/live/live_events.dart';

extension LiveConnectionRef on Ref {
  /// Starts [connection] and ties it to this provider: it runs while the app is active and is disposed with the provider.
  /// Call it in `build` with a new connection.
  void runLive(LiveConnection connection) {
    listen(appActiveProvider, (_, active) {
      if (!active) return connection.pause();
      connection.resume();
      // The refusal can have come from the network the phone was in, so a return asks once more.
      if (connection.status == LiveStatus.stopped) connection.start();
    }, fireImmediately: true);
    onDispose(connection.dispose);
    connection.start();
  }
}
