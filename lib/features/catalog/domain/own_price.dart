import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/money/money.dart';

part 'own_price.freezed.dart';

/// What stands where the price of a service goes.
@freezed
sealed class OwnPriceState with _$OwnPriceState {
  const OwnPriceState._();

  /// The public price: a guest and a retail account.
  const factory OwnPriceState.public() = PublicPrice;

  /// No price yet, and never the public one in the meantime.
  const factory OwnPriceState.pending() = PendingPrice;

  /// What this merchant account pays, without tax.
  const factory OwnPriceState.own(Money price) = OwnPrice;

  /// The account may not buy this service.
  const factory OwnPriceState.unavailable() = UnavailablePrice;

  /// The price cannot be read: none is shown, and the order form reads it again.
  const factory OwnPriceState.failed() = FailedPrice;

  bool get allowsBuying => this is! UnavailablePrice;
}
