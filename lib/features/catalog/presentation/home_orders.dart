import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

/// An order that is on its way, as the head of the home page shows it for both kinds of accounts.
@immutable
final class HomeOrder {
  const HomeOrder({
    required this.page,
    required this.isProcessing,
    required this.service,
    required this.art,
    required this.createdAt,
  });

  final AppDestination page;
  final bool isProcessing;
  final String service;
  final ServiceArt art;
  final DateTime createdAt;

  String get status => isProcessing ? 'Processing' : 'Pending';
  OrbitStage get stage => isProcessing ? OrbitStage.processing : OrbitStage.pending;
}

/// The running orders on the home page, and how many the account has in all.
typedef HomeOrders = ({List<HomeOrder> shown, int count});

const HomeOrders _none = (shown: [], count: 0);

/// The orders on their way of whoever is signed in; none for a visitor.
final homeOrdersProvider = Provider.autoDispose<AsyncValue<HomeOrders>>(
  (ref) => switch (ref.watch(accountProvider.select((account) => account?.family))) {
    null => const AsyncData(_none),
    AccountFamily.client => ref.watch(orderDashboardProvider).whenData((dashboard) {
      final shown = [
        for (final order in dashboard.latestOrders)
          if (_isRunning(order.status))
            HomeOrder(
              page: AppDestination.order('${order.id}'),
              isProcessing: order.status == OrderStatus.processing,
              service: order.serviceName,
              art: ServiceArt(type: order.serviceType, title: order.serviceName),
              createdAt: order.createdAt,
            ),
      ];
      return (shown: shown, count: dashboard.openOrders < shown.length ? shown.length : dashboard.openOrders);
    }),
    AccountFamily.store => ref.watch(retailOrdersInProgressProvider).whenData((orders) {
      final shown = [
        for (final order in orders.items)
          // Without its token an order has no page.
          if (_isRunning(order.status) && order.trackingToken != null)
            HomeOrder(
              page: AppDestination.order(order.trackingToken!),
              isProcessing: order.status == OrderStatus.processing,
              service: order.serviceName,
              art: ServiceArt(type: ServiceType.unknown, title: order.serviceName),
              createdAt: order.createdAt,
            ),
      ];
      return (shown: shown, count: orders.total < shown.length ? shown.length : orders.total);
    }),
  },
);

bool _isRunning(OrderStatus status) => OrderStatus.inProgress.contains(status);

/// Reads the orders of [homeOrdersProvider] again.
Future<Failure?> refreshHomeOrders(WidgetRef ref, AccountFamily family) => switch (family) {
  AccountFamily.client => ref.read(orderDashboardProvider.notifier).refresh(),
  AccountFamily.store => ref.read(retailOrdersInProgressProvider.notifier).refresh(),
};
