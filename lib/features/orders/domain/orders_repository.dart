import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_dashboard.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/domain/retail_order.dart';
import 'package:imei_hub/features/orders/domain/tracked_order.dart';

/// The app's own code for a file with more orders than the API writes.
const exportTooLargeCode = 'EXPORT_TOO_LARGE';

abstract interface class OrdersRepository {
  Future<OrderDashboard> dashboard({RequestCancellation? cancellation});

  /// How many orders of an account of this [family] are pending or processing.
  Future<int> ordersInProgress(AccountFamily family, {RequestCancellation? cancellation});

  Future<Page<MerchantOrder>> merchantOrders(
    MerchantOrderFilter filter, {
    required int start,
    required int limit,
    RequestCancellation? cancellation,
  });

  Future<MerchantOrderDetail> merchantOrder(int id, {RequestCancellation? cancellation});

  /// The CSV file of the orders of a filter.
  Future<DownloadedFile> export(MerchantOrderFilter filter);

  /// Orders with a merchant's wallet and returns the order. [body] is the body of an order draft. With `isReplay` the order was
  /// placed by an earlier send with the same key, and nothing was ordered now.
  Future<({MerchantOrder order, bool isReplay})> place(Map<String, Object?> body, {required String idempotencyKey});

  Future<void> cancel(int id);

  Future<void> verify(int id);

  /// The orders with any of these [statuses], or all of them for none.
  Future<Page<RetailOrder>> retailOrders(
    Set<OrderStatus> statuses, {
    required int start,
    required int limit,
    RequestCancellation? cancellation,
  });

  /// The order a tracking token opens.
  Future<TrackedOrder> trackedOrder(String token, {RequestCancellation? cancellation});

  /// The receipt of a tracked order as a PDF.
  Future<DownloadedFile> receipt(String token);
}

/// Goes from the id of a customer's order to its token, or back.
extension FindRetailOrder on OrdersRepository {
  static const _atOnce = 200;

  /// The newest order from the row [start] on for which [isIt] says yes, or null. Only the list of the account knows both names of
  /// an order, so it is read until the order is there.
  Future<RetailOrder?> findRetailOrder(
    bool Function(RetailOrder order) isIt, {
    int start = 0,
    RequestCancellation? cancellation,
  }) async {
    var next = start;
    while (true) {
      final page = await retailOrders(const {}, start: next, limit: _atOnce, cancellation: cancellation);
      if (page.items.where(isIt).firstOrNull case final order?) return order;
      next += page.items.length;
      if (page.items.isEmpty || next >= page.total) return null;
    }
  }
}
