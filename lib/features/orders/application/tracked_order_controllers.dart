import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/core/storage/access_tokens.dart';
import 'package:imei_hub/features/orders/application/open_order_notifier.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/domain/tracked_order.dart';
import 'package:imei_hub/features/session/application/account_action.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The orders a guest opened on this device, newest first; none while someone is signed in.
final guestOrderListProvider = FutureProvider.autoDispose<List<AccessToken>>((ref) async {
  if (!ref.watch(signedOutProvider)) return const [];
  final orders = ref.watch(guestOrdersProvider);
  ref.onDispose(orders.changed.listen((_) => ref.invalidateSelf()).cancel);
  return orders.all();
});

/// The order a tracking token opens, for a visitor and for every account; null when there is no such order. A visitor's
/// device keeps the token of an order it could open, unless an account had it open in this run of the app.
final class TrackedOrderController extends OpenOrderNotifier<TrackedOrder?> {
  TrackedOrderController(this.token);

  final String token;

  @override
  Read<TrackedOrder?> orderSource() {
    final ref = this.ref;
    // Sign-in and sign-out start it again, so nothing read before stays on screen.
    final account = ref.watch(accountScopeOrNullProvider);
    final signedOut = ref.watch(signedOutProvider);
    final repository = ref.watch(ordersRepositoryProvider);
    final guestOrders = ref.watch(guestOrdersProvider);
    // It stays the account's order when the session ends and it is read again without one.
    if (account != null) guestOrders.keepOut(token);
    var kept = false;
    // The device's list is changed on the side: a secure store that fails must not keep the answer off the screen.
    return (cancellation) async {
      try {
        final order = await repository.trackedOrder(token, cancellation: cancellation);
        if (signedOut && !kept && !cancellation.isCancelled) {
          kept = true;
          guestOrders.remember(token, label: order.serviceName).ignore();
        }
        return order;
      } on ApiFailure catch (failure) {
        // A token the API cannot read is no order either.
        if (failure.status != 404 && failure.status != 422) rethrow;
        if (signedOut && !cancellation.isCancelled) guestOrders.forget(token).ignore();
        return null;
      }
    };
  }

  @override
  OrderStatus? statusOf(TrackedOrder? order) => order?.status;

  @override
  OrderStatus? listedStatus() {
    final listed = [
      if (ref.read(retailOrdersProvider.exists)) ...?ref.read(retailOrdersProvider).value?.items,
      if (ref.read(latestRetailOrdersProvider.exists)) ...?ref.read(latestRetailOrdersProvider).value?.items,
      if (ref.read(retailOrdersInProgressProvider.exists)) ...?ref.read(retailOrdersInProgressProvider).value?.items,
    ];
    return listed.where((order) => order.trackingToken == token).firstOrNull?.status;
  }
}

final trackedOrderProvider = NotifierProvider.autoDispose
    .family<TrackedOrderController, AsyncValue<TrackedOrder?>, String>(TrackedOrderController.new);

/// The receipt of a tracked order. `NOT_FOUND` means the order has none, `UNAVAILABLE` to try again.
final class ReceiptController extends AccountActionNotifier<DownloadedFile> {
  ReceiptController(this.token);

  final String token;

  Future<DownloadedFile?> download() => perform(() => ref.read(ordersRepositoryProvider).receipt(token));
}

final receiptProvider = NotifierProvider.autoDispose.family<ReceiptController, ActionState<DownloadedFile>, String>(
  ReceiptController.new,
);
