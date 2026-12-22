import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The number on the Orders tab, null while it is not known yet. The shop counts the open orders of a merchant only, so nobody
/// else gets one.
final runningOrdersProvider = Provider.autoDispose<int?>(
  (ref) => ref.watch(accountProvider.select((account) => account?.family)) == AccountFamily.client
      ? ref.watch(orderDashboardProvider.select((dashboard) => dashboard.value?.openOrders))
      : 0,
);
