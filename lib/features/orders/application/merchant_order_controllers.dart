import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/orders/application/open_order_notifier.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/orders_repository.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The refusals that say the order is no longer what the screen shows.
const _movedOn = {ApiCodes.orderNotOpen, ApiCodes.alreadySent, ApiCodes.invalidTransition, ApiCodes.orderNotCompleted};

/// One order of a merchant by its id.
final class MerchantOrderController extends OpenOrderNotifier<MerchantOrderDetail> {
  MerchantOrderController(this.orderId);

  final int orderId;

  @override
  Read<MerchantOrderDetail> orderSource() {
    final repository = watchOrdersOf(ref, AccountFamily.client);
    // The action lives as long as the order is on screen, so the timed reads see it running.
    ref.listen(orderActionProvider(orderId), (_, _) {});
    ref.refreshOnLive({'order'}, () => unawaited(refresh()));
    return (cancellation) => repository.merchantOrder(orderId, cancellation: cancellation);
  }

  @override
  bool isOpen(MerchantOrderDetail order) => order.order.status.isOpen;

  @override
  DateTime? cancelDeadline(MerchantOrderDetail order) => order.order.canCancel ? order.order.cancelUntil : null;

  @override
  bool get isBusy => ref.read(orderActionProvider(orderId)).isRunning;
}

final merchantOrderProvider = NotifierProvider.autoDispose
    .family<MerchantOrderController, AsyncValue<MerchantOrderDetail>, int>(MerchantOrderController.new);

/// Cancel and Verify of one order: one of them at a time, never repeated by itself.
final class OrderActionController extends ActionNotifier<void> {
  OrderActionController(this.orderId);

  final int orderId;

  @override
  ActionState<void> build() {
    ref.watch(accountScopeOrNullProvider);
    return const ActionIdle();
  }

  Future<void> cancel() => _act((repository) => repository.cancel(orderId));

  /// Asks the team to verify the result.
  Future<void> verify() => _act((repository) => repository.verify(orderId));

  Future<void> _act(Future<void> Function(OrdersRepository repository) action) async {
    if (ref.read(accountScopeOrNullProvider)?.isMerchant != true) return;
    final repository = ref.read(ordersRepositoryProvider);
    final bus = ref.read(liveBusProvider);
    await perform(() async {
      try {
        await action(repository);
      } on ApiFailure catch (failure) {
        if (_movedOn.contains(failure.code)) bus.add(ordersChanged);
        rethrow;
      }
      bus.add(ordersChanged);
    });
  }
}

final orderActionProvider = NotifierProvider.autoDispose.family<OrderActionController, ActionState<void>, int>(
  OrderActionController.new,
);
