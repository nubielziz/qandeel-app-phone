import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/live/live_connection.dart';

extension LiveConnectionRef on Ref {
  /// Starts [connection] and ties it to this provider: it runs while the app is active and is disposed with the provider.
  /// Call it in `build` with a new connection.
  void runLive(LiveConnection connection) {
    listen(appActiveProvider, (_, active) => active ? connection.resume() : connection.pause(), fireImmediately: true);
    onDispose(connection.dispose);
    connection.start();
  }
}
