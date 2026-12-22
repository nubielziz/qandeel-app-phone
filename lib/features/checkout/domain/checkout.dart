import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';

part 'checkout.freezed.dart';

enum CheckoutStatus implements WireEnum {
  open('open'),
  paid('paid'),
  expired('expired'),
  unknown('');

  const CheckoutStatus(this.wire);

  @override
  final String wire;
}

/// What a buyer is asked to agree to. Marketing is never required.
enum ConsentPurpose implements WireEnum {
  terms('terms'),
  privacy('privacy'),
  refundPolicy('refund_policy'),
  withdrawalWaiver('withdrawal_waiver'),
  marketing('marketing'),
  unknown('');

  const ConsentPurpose(this.wire);

  @override
  final String wire;
}

/// One open purchase of the retail shop. Its price is locked until [expiresAt].
@freezed
abstract class Checkout with _$Checkout {
  const factory Checkout({
    /// Whoever holds it can see and pay the checkout: it is never logged.
    required String token,
    required CheckoutStatus status,
    required DateTime expiresAt,
    required CheckoutService service,
    required int quantity,

    /// Masked by the API, like [email].
    required String? imei,
    required String email,
    required String? country,

    /// The currency the buyer chose.
    required String currency,
    required DecimalValue fxRate,

    /// In percent.
    required DecimalValue taxRate,
    required CheckoutAmounts usd,

    /// The amounts in [currency].
    required CheckoutAmounts display,
    required CheckoutConsent consent,

    /// The gateways that can take this payment. Empty while the shop has none.
    required List<ShopPaymentMethod> paymentMethods,

    /// Whether the account that opened it can pay from its store balance.
    required bool balancePayable,

    /// What opens the order, once there is one.
    required String? trackingToken,
  }) = _Checkout;
}

/// The service a checkout buys, as it was when the checkout was opened.
@freezed
abstract class CheckoutService with _$CheckoutService {
  const factory CheckoutService({
    required int id,
    required String name,
    required ServiceType type,
    required String deliveryTime,
  }) = _CheckoutService;
}

@freezed
abstract class CheckoutAmounts with _$CheckoutAmounts {
  const factory CheckoutAmounts({required Money net, required Money tax, required Money gross}) = _CheckoutAmounts;
}

/// The agreements a checkout asks for and has.
@freezed
abstract class CheckoutConsent with _$CheckoutConsent {
  const factory CheckoutConsent({
    required List<ConsentPurpose> requiredPurposes,
    required List<ConsentPurpose> granted,

    /// Whether the API has all it asks for.
    required bool complete,
  }) = _CheckoutConsent;

  const CheckoutConsent._();

  /// The required agreements not given yet. A purpose this app does not know cannot be shown, so it is never sent.
  List<ConsentPurpose> get missing => [
    for (final purpose in requiredPurposes)
      if (purpose != ConsentPurpose.unknown && !granted.contains(purpose)) purpose,
  ];
}
