import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/orders/data/api_orders_repository.dart';
import 'package:imei_hub/features/orders/domain/orders_repository.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

final ordersRepositoryProvider = Provider<OrdersRepository>((ref) => ApiOrdersRepository(ref.watch(apiClientProvider)));

/// What the rest of the app is told after an order was placed or moved on: whatever shows orders or money reads again.
const ordersChanged = LiveNotice(category: 'order');

/// What a controller of one family reads with: call it first in `build`. An account of the other family sends nothing.
OrdersRepository watchOrdersOf(Ref ref, AccountFamily family) {
  if (ref.watchAccountScope().family != family) {
    throw const ApiFailure(status: 403, code: ApiCodes.rankNotAllowed);
  }
  return ref.watch(ordersRepositoryProvider);
}
