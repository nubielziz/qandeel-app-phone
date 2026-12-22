import 'dart:async';

import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:meta/meta.dart';

/// How often an open order is read again.
const _period = Duration(seconds: 30);

/// The API sends the order when the window to cancel ends: a read right then could still get the old answer.
const _afterDeadline = Duration(seconds: 2);

/// An order on screen that reads itself again while it can still change by itself. These reads keep what is shown, also
/// when they fail. A read that finds another status than the app shows elsewhere says so to the lists and the wallet.
abstract class OpenOrderNotifier<T> extends RefreshableNotifier<T> {
  final _holds = <Object>{};

  /// The status the rest of the app shows for this order; null when that is not known.
  OrderStatus? _known;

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

  /// The status a list on screen shows for this order when it opens; null when nothing shows it.
  @protected
  OrderStatus? listedStatus();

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

    _known = listedStatus();
    // These make everybody read again, so what is found next is no news to anyone. When that read fails, the others'
    // reads may have failed too: they are told what another read found meanwhile, or else what a later one finds.
    ref.refreshOnLive({'order'}, () async {
      final before = _known;
      _known = null;
      if (await refresh() == null || !ref.mounted) return;
      final found = _known;
      if (found == null) {
        _known = before;
      } else if (before != null && found != before) {
        ref.read(liveBusProvider).add(ordersChanged);
      }
    });

    OrderStatus? status() => switch (state.value) {
      final order? => statusOf(order),
      _ => null,
    };

    void readUnlessHeld() {
      if (ref.read(appActiveProvider) && !isBusy && _holds.isEmpty) unawaited(refresh());
    }

    final period = Timer.periodic(_period, (_) {
      if (status()?.isOpen ?? false) readUnlessHeld();
    });

    DateTime? deadline;
    Timer? atDeadline;
    listenSelf((_, next) {
      final order = next.value;
      final found = order == null ? null : statusOf(order);
      if (found != null) {
        final before = _known;
        _known = found;
        // The API sends a merchant no live event for the result of an order, and a customer's stream may be closed.
        if (before != null && before != found) ref.read(liveBusProvider).add(ordersChanged);
      }
      final until = order == null ? null : cancelDeadline(order);
      if (until == deadline) return;
      deadline = until;
      atDeadline?.cancel();
      if (until == null) return;
      final wait = until.add(_afterDeadline).difference(ref.read(clockProvider)());
      atDeadline = Timer(wait.isNegative ? Duration.zero : wait, readUnlessHeld);
    });

    ref.onDispose(() {
      period.cancel();
      atDeadline?.cancel();
    });
    return read;
  }
}
