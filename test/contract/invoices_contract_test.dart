import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/invoices/data/invoice_dto.dart';

import '../support/contract.dart';

void main() {
  checkContract(
    'GET',
    '/client/invoices',
    (json) => [for (final invoice in listOf(InvoiceDto.fromJson)(json)) invoice.toDomain()],
  );
  checkContract('GET', '/client/invoices/{id}', (json) => object(InvoiceDetailDto.fromJson)(json).toDomain());
  checkContract('POST', '/client/invoices', (json) => object(CreatedInvoiceDto.fromJson)(json).toDomain());
  checkContract('POST', '/client/invoices/{id}/receipt', (json) => object(InvoicePaymentDto.fromJson)(json).toDomain());
}
