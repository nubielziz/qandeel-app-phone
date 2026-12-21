import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/core/storage/access_tokens.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/orders/application/open_order_notifier.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/tracked_order.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

final _signedOutProvider = Provider<bool>((ref) => ref.watch(sessionControllerProvider) is SignedOut);

/// The orders a guest opened on this device, newest first; none while someone is signed in.
final guestOrderListProvider = FutureProvider.autoDispose<List<AccessToken>>((ref) async {
  if (!ref.watch(_signedOutProvider)) return const [];
  return ref.watch(guestOrdersProvider).all();
});

/// The order a tracking token opens, for a visitor and for every account; null when there is no such order. A visitor's
/// device keeps the token of an order it could open.
final class TrackedOrderController extends OpenOrderNotifier<TrackedOrder?> {
  TrackedOrderController(this.token);

  final String token;

  @override
  Read<TrackedOrder?> orderSource() {
    final ref = this.ref;
    // Sign-in and sign-out start it again, so nothing read before stays on screen.
    ref.watch(accountScopeOrNullProvider);
    final signedOut = ref.watch(_signedOutProvider);
    final repository = ref.watch(ordersRepositoryProvider);
    final guestOrders = ref.watch(guestOrdersProvider);
    ref.refreshOnLive({'order'}, () => unawaited(refresh()));
    var kept = false;
    // The device's list is changed on the side: a secure store that fails must not keep the answer off the screen.
    void listAgainAfter(Future<void> change) => change.then((_) {
      if (ref.mounted) ref.invalidate(guestOrderListProvider);
    }).ignore();
    return (cancellation) async {
      try {
        final order = await repository.trackedOrder(token, cancellation: cancellation);
        if (signedOut && !kept && !cancellation.isCancelled) {
          kept = true;
          listAgainAfter(guestOrders.remember(token, label: order.serviceName));
        }
        return order;
      } on ApiFailure catch (failure) {
        // A token the API cannot read is no order either.
        if (failure.status != 404 && failure.status != 422) rethrow;
        if (signedOut && !cancellation.isCancelled) listAgainAfter(guestOrders.forget(token));
        return null;
      }
    };
  }

  @override
  bool isOpen(TrackedOrder? order) => order?.status.isOpen ?? false;
}

final trackedOrderProvider = NotifierProvider.autoDispose
    .family<TrackedOrderController, AsyncValue<TrackedOrder?>, String>(TrackedOrderController.new);

/// The receipt of a tracked order. `NOT_FOUND` means the order has none, `UNAVAILABLE` to try again.
final class ReceiptController extends ActionNotifier<DownloadedFile> {
  ReceiptController(this.token);

  final String token;

  @override
  ActionState<DownloadedFile> build() {
    ref.watch(accountScopeOrNullProvider);
    return const ActionIdle();
  }

  Future<void> download() async {
    await perform(() => ref.read(ordersRepositoryProvider).receipt(token));
  }
}

final receiptProvider = NotifierProvider.autoDispose.family<ReceiptController, ActionState<DownloadedFile>, String>(
  ReceiptController.new,
);
