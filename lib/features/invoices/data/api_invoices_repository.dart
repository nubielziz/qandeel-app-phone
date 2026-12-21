import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/features/invoices/data/invoice_dto.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/invoices/domain/invoice_filter.dart';
import 'package:imei_hub/features/invoices/domain/invoices_repository.dart';

final class ApiInvoicesRepository implements InvoicesRepository {
  const ApiInvoicesRepository(this._api);

  final ApiClient _api;

  @override
  Future<Page<Invoice>> invoices({
    required int start,
    required int limit,
    required InvoiceFilter filter,
    RequestCancellation? cancellation,
  }) => _api.list(
    '/client/invoices',
    decodeItem: (json) => object(InvoiceDto.fromJson)(json).toDomain(),
    query: listQuery(
      start: start,
      limit: limit,
      sort: [(filter.sort.field, filter.sort.order)],
      search: filter.search,
      filters: filter.filters,
    ),
    cancellation: cancellation,
  );

  @override
  Future<InvoiceDetail> invoice(int id, {RequestCancellation? cancellation}) => _api.get(
    '/client/invoices/${segment(id)}',
    decode: (json) => object(InvoiceDetailDto.fromJson)(json).toDomain(),
    cancellation: cancellation,
  );

  @override
  Future<InvoiceDetail> create({required Money amount, required int methodId, required String idempotencyKey}) =>
      _api.write(
        WriteMethod.post,
        '/client/invoices',
        decode: (json) => object(CreatedInvoiceDto.fromJson)(json).toDomain(),
        body: {'amount': amount.amount, 'gatewayId': methodId},
        options: WriteOptions(idempotencyKey: idempotencyKey),
      );

  @override
  Future<InvoicePayment> sendReceipt(int id, {required int fileId, required String reference, int? methodId}) =>
      _api.write(
        WriteMethod.post,
        '/client/invoices/${segment(id)}/receipt',
        decode: (json) => object(InvoicePaymentDto.fromJson)(json).toDomain(),
        body: {'fileId': fileId, if (reference.isNotEmpty) 'reference': reference, 'gatewayId': ?methodId},
      );
}
