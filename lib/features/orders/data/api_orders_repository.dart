import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/orders/data/buyer_order_dto.dart';
import 'package:imei_hub/features/orders/data/merchant_order_dto.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_dashboard.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/domain/orders_repository.dart';
import 'package:imei_hub/features/orders/domain/retail_order.dart';
import 'package:imei_hub/features/orders/domain/tracked_order.dart';

final class ApiOrdersRepository implements OrdersRepository {
  const ApiOrdersRepository(this._api);

  final ApiClient _api;

  @override
  Future<OrderDashboard> dashboard({RequestCancellation? cancellation}) => _api.get(
    '/client/dashboard',
    decode: (json) => object(OrderDashboardDto.fromJson)(json).toDomain(),
    cancellation: cancellation,
  );

  @override
  Future<int> ordersInProgress(AccountFamily family, {RequestCancellation? cancellation}) async {
    final page = await _api.list(
      switch (family) {
        AccountFamily.client => '/client/orders',
        AccountFamily.store => '/store/v1/me/orders',
      },
      // Only the total counts: the one row asked for is not read.
      decodeItem: (_) {},
      query: listQuery(start: 0, limit: 1, filters: {'status': OrderStatus.inProgress.map((status) => status.wire)}),
      cancellation: cancellation,
    );
    return page.total;
  }

  @override
  Future<Page<MerchantOrder>> merchantOrders(
    MerchantOrderFilter filter, {
    required int start,
    required int limit,
    RequestCancellation? cancellation,
  }) => _api.list(
    '/client/orders',
    decodeItem: (json) => object(MerchantOrderDto.fromJson)(json).toDomain(),
    query: filter.query(start: start, limit: limit),
    cancellation: cancellation,
  );

  @override
  Future<MerchantOrderDetail> merchantOrder(int id, {RequestCancellation? cancellation}) => _api.get(
    '/client/orders/${segment(id)}',
    decode: (json) => object(MerchantOrderDetailDto.fromJson)(json).toDomain(),
    cancellation: cancellation,
  );

  @override
  Future<DownloadedFile> export(MerchantOrderFilter filter) async {
    try {
      return await _api.download('/client/orders/export', fallbackName: 'orders.csv', query: filter.exportQuery);
    } on ApiFailure catch (failure) {
      // A refusal that names no parameter is about the number of rows.
      if (failure.status != 422 || failure.fields.isNotEmpty) rethrow;
      throw ApiFailure(status: 422, code: exportTooLargeCode, requestId: failure.requestId);
    }
  }

  @override
  Future<({MerchantOrder order, bool isReplay})> place(
    Map<String, Object?> body, {
    required String idempotencyKey,
  }) async {
    var isReplay = false;
    final order = await _api.write(
      WriteMethod.post,
      '/client/orders',
      body: body,
      options: WriteOptions(idempotencyKey: idempotencyKey, onReplay: () => isReplay = true),
      decode: (json) {
        final orders = (json! as Json)['orders'] as List<dynamic>;
        // One request places one order: an answer without it says nothing of what happened.
        if (orders.isEmpty) throw const FormatException('No order in the answer');
        return object(MerchantOrderDto.fromJson)(orders.first).toDomain();
      },
    );
    return (order: order, isReplay: isReplay);
  }

  @override
  Future<void> cancel(int id) =>
      _api.run(WriteMethod.post, '/client/orders/${segment(id)}/cancel', body: const <String, Object?>{});

  @override
  Future<void> verify(int id) =>
      _api.run(WriteMethod.post, '/client/orders/${segment(id)}/verify', body: const <String, Object?>{});

  @override
  Future<Page<RetailOrder>> retailOrders(
    Set<OrderStatus> statuses, {
    required int start,
    required int limit,
    RequestCancellation? cancellation,
  }) => _api.list(
    '/store/v1/me/orders',
    decodeItem: (json) => object(RetailOrderDto.fromJson)(json).toDomain(),
    query: retailOrdersQuery(statuses, start: start, limit: limit),
    cancellation: cancellation,
  );

  @override
  Future<TrackedOrder> trackedOrder(String token, {RequestCancellation? cancellation}) => _api.get(
    '/store/v1/orders/${segment(token)}',
    decode: (json) => object(TrackedOrderDto.fromJson)(json).toDomain(),
    cancellation: cancellation,
    // The token opens the order, not the session.
    endsSession: false,
  );

  @override
  Future<DownloadedFile> receipt(String token) =>
      _api.download('/store/v1/orders/${segment(token)}/receipt', fallbackName: 'receipt.pdf');
}
