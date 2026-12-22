import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/format/text.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';

part 'top_up.freezed.dart';

enum TopUpStatus implements WireEnum {
  awaitingPayment('awaiting_payment'),
  inReview('in_review'),
  credited('credited'),
  rejected('rejected'),
  cancelled('cancelled'),
  unknown('');

  const TopUpStatus(this.wire);

  @override
  final String wire;
}

/// The method a top-up was made with.
@freezed
abstract class TopUpMethod with _$TopUpMethod {
  const factory TopUpMethod({
    required int id,
    required String code,
    required String name,
    required MethodKind kind,
    required MethodType type,
  }) = _TopUpMethod;
}

/// Money a retail account adds to its balance.
@freezed
abstract class TopUp with _$TopUp {
  const factory TopUp({
    required int id,
    required String number,
    required TopUpStatus status,
    required Money amount,
    required Money fee,

    /// What the balance receives.
    required Money netAmount,
    required TopUpMethod method,
    required String? reference,
    required bool hasReceipt,

    /// Written by staff: shown as plain text.
    required String? rejectionReason,
    required DateTime createdAt,
    required DateTime? creditedAt,

    /// The transfer details; a list row does not carry them.
    String? instructions,

    /// The page of the payment provider; a list row does not carry it.
    String? paymentUrl,
  }) = _TopUp;

  const TopUp._();

  /// A receipt can be sent, or the top-up cancelled: a manual one that waits for the money and has no receipt yet.
  bool get awaitsReceipt => method.kind == MethodKind.manual && status == TopUpStatus.awaitingPayment && !hasReceipt;

  /// The transfer details while they are still of use: as long as a receipt is possible.
  String? get instructionsToShow => awaitsReceipt ? instructions : null;

  /// Where an online top-up that still waits can be paid, or null.
  Uri? get paymentPage {
    final address = paymentUrl;
    final payable = method.kind == MethodKind.automatic && status == TopUpStatus.awaitingPayment;
    return payable && address != null && isHttpUrl(address) ? Uri.parse(address) : null;
  }

  /// Whether it still can be paid as it was opened. The page of a provider is good for a day.
  bool isPayable(DateTime now) =>
      status == TopUpStatus.awaitingPayment &&
      (method.kind != MethodKind.automatic || now.difference(createdAt) < const Duration(days: 1));
}
