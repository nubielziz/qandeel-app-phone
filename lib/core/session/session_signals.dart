import 'dart:async';

import 'package:imei_hub/core/error/failure.dart';

/// How the network layer tells the session that the API ended it, without the two knowing each other.
final class SessionSignals {
  final StreamController<Failure> _ended = StreamController.broadcast(sync: true);

  /// The refusal (`401`, `ACCOUNT_SUSPENDED`, `IP_NOT_ALLOWED`) that ended the current session.
  Stream<Failure> get ended => _ended.stream;

  void end(Failure reason) => _ended.add(reason);

  void dispose() => unawaited(_ended.close());
}
