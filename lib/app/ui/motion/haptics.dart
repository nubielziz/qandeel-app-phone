import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// The few moments the phone answers with a touch: something was completed, refused or found.
abstract final class Haptics {
  static Duration? _lastRefusal;

  static void success() => unawaited(HapticFeedback.successNotification());

  /// Several fields that turn red at once are one refusal.
  static void refusal() {
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    if (now == _lastRefusal) return;
    _lastRefusal = now;
    unawaited(HapticFeedback.errorNotification());
  }

  static void found() => unawaited(HapticFeedback.lightImpact());
}
