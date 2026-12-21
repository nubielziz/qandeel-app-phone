import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:json_annotation/json_annotation.dart';

part 'invoice_dto.g.dart';

/// A row of `GET /client/invoices`, and the invoice of the other invoice answers.
@JsonSerializable(createToJson: false)
final class InvoiceDto {
  const InvoiceDto({
    required this.id,
    required this.number,
    required this.kind,
    required this.status,
    required this.amount,
    required this.fee,
    required this.netAmount,
    required this.taxAmount,
    required this.taxRate,
    required this.total,
    required this.currency,
    required this.description,
    required this.gateway,
    required this.dueAt,
    required this.paidAt,
    required this.pdfFileId,
    required this.createdAt,
  });

  factory InvoiceDto.fromJson(Json json) => _$InvoiceDtoFromJson(json);

  final int id;
  final String number;
  final String kind;
  final String status;
  final String amount;
  final String fee;
  final String netAmount;
  final String taxAmount;
  final String taxRate;
  final String total;
  final String currency;
  final String? description;
  final InvoiceGatewayDto? gateway;
  final String? dueAt;
  final String? paidAt;
  final int? pdfFileId;
  final String createdAt;

  Invoice toDomain() => Invoice(
    id: id,
    number: number,
    kind: wireValue(InvoiceKind.values, kind, InvoiceKind.unknown),
    status: wireValue(InvoiceStatus.values, status, InvoiceStatus.unknown),
    amount: Money.parse(amount, currency),
    fee: Money.parse(fee, currency),
    netAmount: Money.parse(netAmount, currency),
    taxAmount: Money.parse(taxAmount, currency),
    taxRate: DecimalValue.parse(taxRate),
    total: Money.parse(total, currency),
    description: description,
    gatewayName: gateway?.name,
    gatewayId: gateway?.id,
    dueAt: parseTimeOrNull(dueAt),
    paidAt: parseTimeOrNull(paidAt),
    pdfFileId: pdfFileId,
    createdAt: parseTime(createdAt),
  );
}

@JsonSerializable(createToJson: false)
final class InvoiceGatewayDto {
  const InvoiceGatewayDto({required this.id, required this.name});

  factory InvoiceGatewayDto.fromJson(Json json) => _$InvoiceGatewayDtoFromJson(json);

  final int id;
  final String name;
}

/// A payment of an invoice, also the answer of `POST /client/invoices/{id}/receipt`.
@JsonSerializable(createToJson: false)
final class InvoicePaymentDto {
  const InvoicePaymentDto({
    required this.id,
    required this.amount,
    required this.feeAmount,
    required this.currency,
    required this.status,
    required this.methodType,
    required this.reference,
    required this.receiptFileId,
    required this.capturedAt,
    required this.createdAt,
  });

  factory InvoicePaymentDto.fromJson(Json json) => _$InvoicePaymentDtoFromJson(json);

  final int id;
  final String amount;
  final String feeAmount;
  final String currency;
  final String status;
  final String methodType;
  final String reference;
  final int? receiptFileId;
  final String? capturedAt;
  final String createdAt;

  InvoicePayment toDomain() => InvoicePayment(
    id: id,
    amount: Money.parse(amount, currency),
    fee: Money.parse(feeAmount, currency),
    status: wireValue(PaymentStatus.values, status, PaymentStatus.unknown),
    methodType: wireValue(MethodType.values, methodType, MethodType.unknown),
    reference: reference.isEmpty ? null : reference,
    receiptFileId: receiptFileId,
    capturedAt: parseTimeOrNull(capturedAt),
    createdAt: parseTime(createdAt),
  );
}

/// `GET /client/invoices/{id}`.
@JsonSerializable(createToJson: false)
final class InvoiceDetailDto {
  const InvoiceDetailDto({required this.invoice, required this.payments, this.instructions, this.paymentUrl});

  factory InvoiceDetailDto.fromJson(Json json) => _$InvoiceDetailDtoFromJson(json);

  final InvoiceDto invoice;
  final List<InvoicePaymentDto> payments;
  final String? instructions;
  final String? paymentUrl;

  InvoiceDetail toDomain() => InvoiceDetail(
    invoice: invoice.toDomain(),
    payments: [for (final payment in payments) payment.toDomain()],
    instructions: instructions == '' ? null : instructions,
    paymentUrl: paymentUrl,
  );
}

/// The answer of `POST /client/invoices`.
@JsonSerializable(createToJson: false)
final class CreatedInvoiceDto {
  const CreatedInvoiceDto({required this.invoice, this.instructions, this.paymentUrl});

  factory CreatedInvoiceDto.fromJson(Json json) => _$CreatedInvoiceDtoFromJson(json);

  final InvoiceDto invoice;
  final String? instructions;
  final String? paymentUrl;

  InvoiceDetail toDomain() => InvoiceDetail(
    invoice: invoice.toDomain(),
    payments: const [],
    instructions: instructions == '' ? null : instructions,
    paymentUrl: paymentUrl,
  );
}
