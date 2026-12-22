import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/features/checkout/domain/countdown.dart';

/// The seconds left until a price lock ends, counted down while somebody watches.
final class CountdownController extends Notifier<int> {
  CountdownController(this.expiresAt);

  final DateTime expiresAt;

  @override
  int build() {
    final now = ref.watch(clockProvider);
    final left = secondsLeft(expiresAt, now());
    if (left > 0) {
      final timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        state = secondsLeft(expiresAt, now());
        if (state == 0) timer.cancel();
      });
      ref.onDispose(timer.cancel);
    }
    return left;
  }
}

final countdownProvider = NotifierProvider.autoDispose.family<CountdownController, int, DateTime>(
  CountdownController.new,
);
