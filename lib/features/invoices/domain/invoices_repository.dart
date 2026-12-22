import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/invoices/domain/invoice_filter.dart';

/// The invoices of a merchant.
abstract interface class InvoicesRepository {
  Future<Page<Invoice>> invoices({
    required int start,
    required int limit,
    required InvoiceFilter filter,
    RequestCancellation? cancellation,
  });

  Future<InvoiceDetail> invoice(int id, {RequestCancellation? cancellation});

  /// A new top-up invoice. It has no payments yet.
  Future<InvoiceDetail> create({required Money amount, required int methodId, required String idempotencyKey});

  /// Sends the transfer receipt of an invoice. An empty [reference] is not sent; [methodId] is for an invoice without a method.
  Future<InvoicePayment> sendReceipt(int id, {required int fileId, required String reference, int? methodId});
}
