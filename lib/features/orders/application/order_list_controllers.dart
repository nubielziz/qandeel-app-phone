import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_dashboard.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/domain/retail_order.dart';
import 'package:imei_hub/features/session/application/account_action.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// Which orders the merchant list shows. Another account starts with all of them.
final class MerchantOrderFilterController extends Notifier<MerchantOrderFilter> {
  @override
  MerchantOrderFilter build() {
    ref.watch(accountScopeOrNullProvider);
    return const MerchantOrderFilter();
  }

  void apply(MerchantOrderFilter filter) => state = filter;
}

final merchantOrderFilterProvider = NotifierProvider.autoDispose<MerchantOrderFilterController, MerchantOrderFilter>(
  MerchantOrderFilterController.new,
);

/// The orders of a merchant, as [merchantOrderFilterProvider] asks.
final class MerchantOrdersController extends PagedNotifier<MerchantOrder> {
  @override
  ReadPage<MerchantOrder> source() {
    final repository = watchOrdersOf(ref, AccountFamily.client);
    final filter = ref.watch(merchantOrderFilterProvider);
    ref.refreshOnLive({'order'}, () => unawaited(reread()));
    return (start, limit, cancellation) =>
        repository.merchantOrders(filter, start: start, limit: limit, cancellation: cancellation);
  }

  @override
  Object idOf(MerchantOrder item) => item.id;
}

final merchantOrdersProvider =
    NotifierProvider.autoDispose<MerchantOrdersController, AsyncValue<PagedState<MerchantOrder>>>(
      MerchantOrdersController.new,
    );

/// The CSV file of the orders the merchant list shows.
final class OrderExportController extends AccountActionNotifier<DownloadedFile> {
  Future<DownloadedFile?> export() => perform(() {
    ref.requireFamily(AccountFamily.client);
    return ref.read(ordersRepositoryProvider).export(ref.read(merchantOrderFilterProvider));
  });
}

final orderExportProvider = NotifierProvider.autoDispose<OrderExportController, ActionState<DownloadedFile>>(
  OrderExportController.new,
);

/// The statuses the retail list shows; empty for all of them.
final class RetailOrderStatusesController extends Notifier<Set<OrderStatus>> {
  @override
  Set<OrderStatus> build() {
    ref.watch(accountScopeOrNullProvider);
    return const {};
  }

  void choose(Set<OrderStatus> statuses) {
    // The same choice once more does not start the list again.
    if (statuses.length == state.length && state.containsAll(statuses)) return;
    state = Set.unmodifiable(statuses);
  }
}

final retailOrderStatusesProvider = NotifierProvider.autoDispose<RetailOrderStatusesController, Set<OrderStatus>>(
  RetailOrderStatusesController.new,
);

/// The orders of a retail account, newest first.
final class RetailOrdersController extends PagedNotifier<RetailOrder> {
  @override
  int get pageSize => 20;

  @override
  ReadPage<RetailOrder> source() {
    final repository = watchOrdersOf(ref, AccountFamily.store);
    final statuses = ref.watch(retailOrderStatusesProvider);
    ref.refreshOnLive({'order'}, () => unawaited(reread()));
    return (start, limit, cancellation) =>
        repository.retailOrders(statuses, start: start, limit: limit, cancellation: cancellation);
  }

  @override
  Object idOf(RetailOrder item) => item.id;
}

final retailOrdersProvider = NotifierProvider.autoDispose<RetailOrdersController, AsyncValue<PagedState<RetailOrder>>>(
  RetailOrdersController.new,
);

/// The front page of a merchant account.
final class OrderDashboardController extends RefreshableNotifier<OrderDashboard> {
  @override
  Read<OrderDashboard> source() {
    final repository = watchOrdersOf(ref, AccountFamily.client);
    // It shows the wallet too, so what moves money reads it again.
    ref.refreshOnLive({'order', 'wallet', 'payment', 'billing'}, () => unawaited(refresh()));
    return (cancellation) => repository.dashboard(cancellation: cancellation);
  }
}

final orderDashboardProvider = NotifierProvider.autoDispose<OrderDashboardController, AsyncValue<OrderDashboard>>(
  OrderDashboardController.new,
);

/// The newest orders of a merchant that are on their way, at most 20 of them, with how many there are.
final class MerchantOrdersInProgressController extends RefreshableNotifier<Page<MerchantOrder>> {
  @override
  Read<Page<MerchantOrder>> source() {
    final repository = watchOrdersOf(ref, AccountFamily.client);
    ref.refreshOnLive({'order'}, () => unawaited(refresh()));
    return (cancellation) => repository.merchantOrders(
      const MerchantOrderFilter(statuses: OrderStatus.inProgress),
      start: 0,
      limit: 20,
      cancellation: cancellation,
    );
  }
}

final merchantOrdersInProgressProvider =
    NotifierProvider.autoDispose<MerchantOrdersInProgressController, AsyncValue<Page<MerchantOrder>>>(
      MerchantOrdersInProgressController.new,
    );

/// The five newest orders of a retail account with their total, for its front page, whatever the list is narrowed to.
final class LatestRetailOrdersController extends RefreshableNotifier<Page<RetailOrder>> {
  @override
  Read<Page<RetailOrder>> source() {
    final repository = watchOrdersOf(ref, AccountFamily.store);
    ref.refreshOnLive({'order'}, () => unawaited(refresh()));
    return (cancellation) => repository.retailOrders(const {}, start: 0, limit: 5, cancellation: cancellation);
  }
}

final latestRetailOrdersProvider =
    NotifierProvider.autoDispose<LatestRetailOrdersController, AsyncValue<Page<RetailOrder>>>(
      LatestRetailOrdersController.new,
    );

/// The newest orders of a retail account that are on their way, at most 20 of them, with how many there are.
final class RetailOrdersInProgressController extends RefreshableNotifier<Page<RetailOrder>> {
  @override
  Read<Page<RetailOrder>> source() {
    final repository = watchOrdersOf(ref, AccountFamily.store);
    ref.refreshOnLive({'order'}, () => unawaited(refresh()));
    return (cancellation) =>
        repository.retailOrders(OrderStatus.inProgress, start: 0, limit: 20, cancellation: cancellation);
  }
}

final retailOrdersInProgressProvider =
    NotifierProvider.autoDispose<RetailOrdersInProgressController, AsyncValue<Page<RetailOrder>>>(
      RetailOrdersInProgressController.new,
    );

/// How many orders of the signed-in account are pending or processing.
final class OrdersInProgressController extends RefreshableNotifier<int> {
  @override
  Read<int> source() {
    final family = ref.watchAccountScope().family;
    final repository = ref.watch(ordersRepositoryProvider);
    ref.refreshOnLive({'order'}, () => unawaited(refresh()));
    return (cancellation) => repository.ordersInProgress(family, cancellation: cancellation);
  }
}

final ordersInProgressProvider = NotifierProvider.autoDispose<OrdersInProgressController, AsyncValue<int>>(
  OrdersInProgressController.new,
);
