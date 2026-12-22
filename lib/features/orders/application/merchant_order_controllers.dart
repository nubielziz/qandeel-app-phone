import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/orders/application/open_order_notifier.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/domain/orders_repository.dart';
import 'package:imei_hub/features/session/application/account_action.dart';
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
    return (cancellation) => repository.merchantOrder(orderId, cancellation: cancellation);
  }

  @override
  OrderStatus? statusOf(MerchantOrderDetail order) => order.order.status;

  @override
  OrderStatus? listedStatus() {
    final listed = ref.read(merchantOrdersProvider.exists) ? ref.read(merchantOrdersProvider).value?.items : null;
    final latest = ref.read(orderDashboardProvider.exists)
        ? ref.read(orderDashboardProvider).value?.latestOrders
        : null;
    return [...?listed, ...?latest].where((order) => order.id == orderId).firstOrNull?.status;
  }

  @override
  DateTime? cancelDeadline(MerchantOrderDetail order) => order.order.canCancel ? order.order.cancelUntil : null;

  @override
  bool get isBusy => ref.read(orderActionProvider(orderId)).isRunning;
}

final merchantOrderProvider = NotifierProvider.autoDispose
    .family<MerchantOrderController, AsyncValue<MerchantOrderDetail>, int>(MerchantOrderController.new);

/// Cancel and Verify of one order: one of them at a time, never repeated by itself.
final class OrderActionController extends AccountActionNotifier<void> {
  OrderActionController(this.orderId);

  final int orderId;

  Future<void> cancel() => _act((repository) => repository.cancel(orderId));

  /// Asks the team to verify the result.
  Future<void> verify() => _act((repository) => repository.verify(orderId));

  Future<void> _act(Future<void> Function(OrdersRepository repository) action) => perform(() async {
    ref.requireFamily(AccountFamily.client);
    final bus = ref.read(liveBusProvider);
    try {
      await action(ref.read(ordersRepositoryProvider));
    } on Failure catch (failure) {
      if (failure.isOutcomeUnknown || _movedOn.contains(failure.code)) bus.add(ordersChanged);
      rethrow;
    }
    bus.add(ordersChanged);
  });
}

final orderActionProvider = NotifierProvider.autoDispose.family<OrderActionController, ActionState<void>, int>(
  OrderActionController.new,
);
