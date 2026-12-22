import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/format/text.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';

part 'invoice.freezed.dart';

enum InvoiceStatus implements WireEnum {
  open('open'),
  paid('paid'),
  voided('void'),
  unknown('');

  const InvoiceStatus(this.wire);

  @override
  final String wire;
}

enum InvoiceKind implements WireEnum {
  topup('topup'),
  manual('manual'),
  statement('statement'),
  unknown('');

  const InvoiceKind(this.wire);

  @override
  final String wire;
}

enum PaymentStatus implements WireEnum {
  pending('pending'),
  approved('approved'),
  rejected('rejected'),
  unknown('');

  const PaymentStatus(this.wire);

  @override
  final String wire;
}

/// An invoice of a merchant.
@freezed
abstract class Invoice with _$Invoice {
  const factory Invoice({
    required int id,
    required String number,
    required InvoiceKind kind,
    required InvoiceStatus status,
    required Money amount,
    required Money fee,
    required Money netAmount,
    required Money taxAmount,

    /// A percent.
    required DecimalValue taxRate,
    required Money total,
    required String? description,

    /// The method chosen when the invoice was made; null for one without it.
    required String? gatewayName,
    required int? gatewayId,
    required DateTime? dueAt,
    required DateTime? paidAt,

    /// The file of the document, for `features/files`.
    required int? pdfFileId,
    required DateTime createdAt,
  }) = _Invoice;
}

/// One payment of an invoice.
@freezed
abstract class InvoicePayment with _$InvoicePayment {
  const factory InvoicePayment({
    required int id,
    required Money amount,
    required Money fee,
    required PaymentStatus status,
    required MethodType methodType,
    required String? reference,

    /// The uploaded receipt, for `features/files`.
    required int? receiptFileId,
    required DateTime? capturedAt,
    required DateTime createdAt,
  }) = _InvoicePayment;
}

/// An invoice with what it takes to pay it.
@freezed
abstract class InvoiceDetail with _$InvoiceDetail {
  const factory InvoiceDetail({
    required Invoice invoice,
    required List<InvoicePayment> payments,

    /// The transfer details of a manual method.
    String? instructions,

    /// The page of the payment provider.
    String? paymentUrl,
  }) = _InvoiceDetail;

  const InvoiceDetail._();

  bool get _isOpen => invoice.status == InvoiceStatus.open;

  /// Where an open invoice can be paid online, or null.
  Uri? get paymentPage {
    final address = paymentUrl;
    return _isOpen && address != null && isHttpUrl(address) ? Uri.parse(address) : null;
  }

  bool get isAwaitingReview => payments.any((payment) => payment.status == PaymentStatus.pending);

  /// A receipt can be sent for an open invoice that is not paid online and has no payment waiting for review.
  bool get canSendReceipt => _isOpen && paymentUrl == null && !isAwaitingReview;

  /// The receipt has to say which manual method was used: the invoice names none.
  bool get receiptNeedsMethod => canSendReceipt && invoice.gatewayId == null;

  /// The transfer details, while there is something to transfer.
  String? get instructionsToShow => _isOpen && paymentUrl == null ? instructions : null;

  /// Whether it still can be paid as it was opened. The page of a provider is good for a day.
  bool isPayable(DateTime now) =>
      _isOpen && (paymentUrl == null || now.difference(invoice.createdAt) < const Duration(days: 1));
}
