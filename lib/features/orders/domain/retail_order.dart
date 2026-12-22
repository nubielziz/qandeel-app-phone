import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';

part 'retail_order.freezed.dart';

/// A row of the orders of a retail account. It holds the order's tracking token, so its `toString` shows none of its values.
@Freezed(toStringOverride: false)
abstract class RetailOrder with _$RetailOrder {
  const RetailOrder._();

  const factory RetailOrder({
    required int id,
    required OrderStatus status,
    required int serviceId,
    required String serviceName,

    /// Null when the order has none.
    required String? imei,
    required int quantity,

    /// The amount before tax, in the currency of the accounts.
    required Money totalPrice,

    /// The tax of the order, which comes on top of [totalPrice] when it is above zero.
    required Money taxAmount,

    /// The currency the buyer saw when ordering.
    required String currency,

    /// Opens the order's page; null when the order has no page.
    required String? trackingToken,
    required DateTime createdAt,
    required DateTime? completedAt,
  }) = _RetailOrder;

  /// The name of the order.
  String get number => 'SF-$id';

  /// The currency to name beside the amounts when the buyer saw another one than theirs.
  String? get paidIn => currency == accountCurrency ? null : currency;
}
