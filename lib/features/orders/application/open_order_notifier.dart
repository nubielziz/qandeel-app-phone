import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/state/build_life.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:meta/meta.dart';

/// How often an open order is read again.
const _period = Duration(seconds: 30);

/// The API sends the order when the window to cancel ends: a read right then could still get the old answer.
const _afterDeadline = Duration(seconds: 2);

/// An order on screen that reads itself again while it can still change by itself. These reads keep what is shown, also
/// when they fail.
abstract class OpenOrderNotifier<T> extends RefreshableNotifier<T> with BuildLife<AsyncValue<T>> {
  final _holds = <Object>{};

  /// Keeps the timed reads off until the returned function is called, for as long as a dialog is open. Holds add up,
  /// and each release counts once.
  void Function() hold() {
    final held = Object();
    _holds.add(held);
    return () => _holds.remove(held);
  }

  /// Like `source()` of [RefreshableNotifier].
  @protected
  Read<T> orderSource();

  /// The timed reads end with the status that closes the order.
  @protected
  OrderStatus? statusOf(T order);

  /// One of the reads that this order starts by itself found another status.
  @protected
  void movedOn() {}

  /// Until when the order can be cancelled, when that ends by itself.
  @protected
  DateTime? cancelDeadline(T order) => null;

  /// Whether an action on the order runs.
  @protected
  bool get isBusy => false;

  @override
  Read<T> source() {
    final read = orderSource();
    final ref = this.ref;

    OrderStatus? status() => switch (state.value) {
      final order? => statusOf(order),
      _ => null,
    };

    Future<void> readByItself() async {
      final before = status();
      await refresh();
      if (isOver(ref)) return;
      if (status() case final now? when before != null && now != before) movedOn();
    }

    void readUnlessHeld() {
      if (ref.read(appActiveProvider) && !isBusy && _holds.isEmpty) unawaited(readByItself());
    }

    final period = Timer.periodic(_period, (_) {
      if (status()?.isOpen ?? false) readUnlessHeld();
    });

    DateTime? deadline;
    Timer? atDeadline;
    listenSelf((_, next) {
      final order = next.value;
      final until = order == null ? null : cancelDeadline(order);
      if (until == deadline) return;
      deadline = until;
      atDeadline?.cancel();
      if (until == null) return;
      final wait = until.add(_afterDeadline).difference(ref.read(clockProvider)());
      atDeadline = Timer(wait.isNegative ? Duration.zero : wait, readUnlessHeld);
    });

    ref.listen(appActiveProvider, (_, active) {
      if (active) unawaited(readByItself());
    });
    ref.onDispose(() {
      period.cancel();
      atDeadline?.cancel();
    });
    return read;
  }
}
