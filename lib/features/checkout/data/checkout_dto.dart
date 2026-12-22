import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/media_path.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/checkout/domain/checkout.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:json_annotation/json_annotation.dart';

part 'checkout_dto.g.dart';

/// `POST /store/v1/checkout-sessions` and `GET /store/v1/checkout-sessions/{token}`.
@JsonSerializable(createToJson: false)
final class CheckoutDto {
  const CheckoutDto({
    required this.token,
    required this.status,
    required this.expiresAt,
    required this.service,
    required this.quantity,
    required this.imei,
    required this.email,
    required this.country,
    required this.currency,
    required this.fxRate,
    required this.taxRate,
    required this.amounts,
    required this.consent,
    required this.paymentMethods,
    required this.balancePayable,
    required this.trackingToken,
  });

  factory CheckoutDto.fromJson(Json json) => _$CheckoutDtoFromJson(json);

  final String token;
  final String status;
  final String expiresAt;
  final CheckoutServiceDto service;
  final int quantity;
  final String? imei;
  final String email;
  final String? country;
  final String currency;
  final String fxRate;
  final String taxRate;
  final CheckoutAmountsDto amounts;
  final CheckoutConsentDto consent;
  final List<CheckoutMethodDto> paymentMethods;
  final bool balancePayable;
  final String? trackingToken;

  Checkout toDomain() => Checkout(
    token: token,
    status: wireValue(CheckoutStatus.values, status, CheckoutStatus.unknown),
    expiresAt: parseTime(expiresAt),
    service: service.toDomain(),
    quantity: quantity,
    imei: imei,
    email: email,
    country: country,
    currency: currency,
    fxRate: DecimalValue.parse(fxRate),
    taxRate: DecimalValue.parse(taxRate),
    usd: amounts.usd.toDomain(accountCurrency),
    display: amounts.display.toDomain(currency),
    consent: consent.toDomain(),
    paymentMethods: [for (final method in paymentMethods) method.toDomain()],
    balancePayable: balancePayable,
    trackingToken: trackingToken,
  );
}

@JsonSerializable(createToJson: false)
final class CheckoutServiceDto {
  const CheckoutServiceDto({required this.id, required this.name, required this.type, required this.deliveryTime});

  factory CheckoutServiceDto.fromJson(Json json) => _$CheckoutServiceDtoFromJson(json);

  final int id;
  final String name;
  final String type;
  final String deliveryTime;

  CheckoutService toDomain() => CheckoutService(
    id: id,
    name: name,
    type: wireValue(ServiceType.values, type, ServiceType.unknown),
    deliveryTime: deliveryTime,
  );
}

/// The same amounts in USD and in the checkout's currency.
@JsonSerializable(createToJson: false)
final class CheckoutAmountsDto {
  const CheckoutAmountsDto({required this.usd, required this.display});

  factory CheckoutAmountsDto.fromJson(Json json) => _$CheckoutAmountsDtoFromJson(json);

  final CheckoutSumsDto usd;
  final CheckoutSumsDto display;
}

@JsonSerializable(createToJson: false)
final class CheckoutSumsDto {
  const CheckoutSumsDto({required this.net, required this.tax, required this.gross});

  factory CheckoutSumsDto.fromJson(Json json) => _$CheckoutSumsDtoFromJson(json);

  final String net;
  final String tax;
  final String gross;

  CheckoutAmounts toDomain(String currency) => CheckoutAmounts(
    net: Money.parse(net, currency),
    tax: Money.parse(tax, currency),
    gross: Money.parse(gross, currency),
  );
}

@JsonSerializable(createToJson: false)
final class CheckoutConsentDto {
  const CheckoutConsentDto({required this.requiredPurposes, required this.granted, required this.complete});

  factory CheckoutConsentDto.fromJson(Json json) => _$CheckoutConsentDtoFromJson(json);

  @JsonKey(name: 'required')
  final List<String> requiredPurposes;
  final List<String> granted;
  final bool complete;

  CheckoutConsent toDomain() =>
      CheckoutConsent(requiredPurposes: _purposes(requiredPurposes), granted: _purposes(granted), complete: complete);

  static List<ConsentPurpose> _purposes(List<String> words) => [
    for (final word in words) wireValue(ConsentPurpose.values, word, ConsentPurpose.unknown),
  ];
}

@JsonSerializable(createToJson: false)
final class CheckoutMethodDto {
  const CheckoutMethodDto({
    required this.code,
    required this.name,
    required this.supports3ds,
    required this.preset,
    required this.logoUrl,
  });

  factory CheckoutMethodDto.fromJson(Json json) => _$CheckoutMethodDtoFromJson(json);

  final String code;
  final String name;
  final bool supports3ds;
  final String? preset;
  final String? logoUrl;

  ShopPaymentMethod toDomain() =>
      ShopPaymentMethod(code: code, name: name, supports3ds: supports3ds, preset: preset, logoPath: mediaPath(logoUrl));
}

/// `POST …/{token}/consents`. Only the state is used: nothing shows the records.
@JsonSerializable(createToJson: false)
final class ConsentAnswerDto {
  const ConsentAnswerDto({required this.consent});

  factory ConsentAnswerDto.fromJson(Json json) => _$ConsentAnswerDtoFromJson(json);

  final CheckoutConsentDto consent;

  CheckoutConsent toDomain() => consent.toDomain();
}

/// `POST …/{token}/pay`. Only the payment page is used: the checkout itself is read for the rest.
@JsonSerializable(createToJson: false)
final class GatewayPaymentDto {
  const GatewayPaymentDto({required this.paymentUrl});

  factory GatewayPaymentDto.fromJson(Json json) => _$GatewayPaymentDtoFromJson(json);

  final String paymentUrl;

  String toDomain() => paymentUrl;
}

/// `POST …/{token}/balance-payment`. Only the order's token is used: the wallet is read again.
@JsonSerializable(createToJson: false)
final class BalancePaymentDto {
  const BalancePaymentDto({required this.order});

  factory BalancePaymentDto.fromJson(Json json) => _$BalancePaymentDtoFromJson(json);

  final PaidOrderDto order;

  String toDomain() => order.trackingToken;
}

@JsonSerializable(createToJson: false)
final class PaidOrderDto {
  const PaidOrderDto({required this.trackingToken});

  factory PaidOrderDto.fromJson(Json json) => _$PaidOrderDtoFromJson(json);

  final String trackingToken;
}
