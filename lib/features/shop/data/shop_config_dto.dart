import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/media_path.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:json_annotation/json_annotation.dart';

part 'shop_config_dto.g.dart';

/// `GET /store/v1/config`.
@JsonSerializable(createToJson: false)
final class ShopConfigDto {
  const ShopConfigDto({
    required this.baseCurrency,
    required this.currencies,
    required this.taxRates,
    required this.paymentMethods,
    required this.policies,
    required this.legalDocuments,
    required this.helpCenter,
    required this.serviceTypes,
    required this.contact,
    required this.nav,
    required this.topCategories,
  });

  factory ShopConfigDto.fromJson(Json json) => _$ShopConfigDtoFromJson(json);

  final String baseCurrency;
  final List<CurrencyDto> currencies;
  final List<TaxRateDto> taxRates;
  final List<PaymentMethodDto> paymentMethods;
  final PoliciesDto policies;
  final List<LegalDocumentDto> legalDocuments;
  final bool helpCenter;
  final List<String> serviceTypes;
  final ContactDto contact;
  final List<NavItemDto>? nav;
  final List<TopCategoryDto> topCategories;

  ShopConfig toDomain() => ShopConfig(
    baseCurrency: baseCurrency,
    currencies: [for (final currency in currencies) currency.toDomain()],
    taxRates: [for (final rate in taxRates) rate.toDomain()],
    paymentMethods: [for (final method in paymentMethods) method.toDomain()],
    guestCheckout: policies.guestCheckout,
    withdrawalWaiver: policies.withdrawalWaiver,
    legalDocuments: [for (final document in legalDocuments) document.toDomain()],
    helpCenter: helpCenter,
    serviceTypes: [
      for (final type in serviceTypes)
        if (wireValue(ServiceType.values, type, ServiceType.unknown) case final known when known != ServiceType.unknown)
          known,
    ],
    contact: contact.toDomain(),
    navigation: nav == null ? null : [for (final item in nav!) item.toDomain()],
    topCategories: [for (final row in topCategories) row.toDomain()],
  );
}

@JsonSerializable(createToJson: false)
final class CurrencyDto {
  const CurrencyDto({required this.code, required this.name, required this.decimals, required this.fxRate});

  factory CurrencyDto.fromJson(Json json) => _$CurrencyDtoFromJson(json);

  final String code;
  final String name;
  final int decimals;
  final String fxRate;

  ShopCurrency toDomain() =>
      ShopCurrency(code: code, name: name, decimals: decimals, fxRate: DecimalValue.parse(fxRate));
}

@JsonSerializable(createToJson: false)
final class TaxRateDto {
  const TaxRateDto({
    required this.country,
    required this.region,
    required this.ratePercent,
    required this.taxType,
    required this.label,
  });

  factory TaxRateDto.fromJson(Json json) => _$TaxRateDtoFromJson(json);

  final String country;
  final String region;
  final String ratePercent;
  final String taxType;
  final String label;

  TaxRate toDomain() => TaxRate(
    country: country,
    region: region,
    percent: DecimalValue.parse(ratePercent),
    taxType: taxType,
    label: label,
  );
}

@JsonSerializable(createToJson: false)
final class PaymentMethodDto {
  const PaymentMethodDto({
    required this.code,
    required this.name,
    required this.supports3ds,
    required this.preset,
    required this.logoUrl,
  });

  factory PaymentMethodDto.fromJson(Json json) => _$PaymentMethodDtoFromJson(json);

  final String code;
  final String name;
  final bool supports3ds;
  final String? preset;
  final String? logoUrl;

  ShopPaymentMethod toDomain() =>
      ShopPaymentMethod(code: code, name: name, supports3ds: supports3ds, preset: preset, logoPath: mediaPath(logoUrl));
}

@JsonSerializable(createToJson: false)
final class PoliciesDto {
  const PoliciesDto({required this.guestCheckout, required this.withdrawalWaiver});

  factory PoliciesDto.fromJson(Json json) => _$PoliciesDtoFromJson(json);

  final bool guestCheckout;
  final bool withdrawalWaiver;
}

@JsonSerializable(createToJson: false)
final class LegalDocumentDto {
  const LegalDocumentDto({required this.type, required this.version, required this.effectiveFrom});

  factory LegalDocumentDto.fromJson(Json json) => _$LegalDocumentDtoFromJson(json);

  final String type;
  final String version;
  final String? effectiveFrom;

  LegalDocument toDomain() => LegalDocument(
    type: wireValue(LegalDocumentType.values, type, LegalDocumentType.unknown),
    version: version,
    effectiveFrom: parseTimeOrNull(effectiveFrom),
  );
}

@JsonSerializable(createToJson: false)
final class ContactDto {
  const ContactDto({required this.telegram, required this.email, required this.phone, required this.facebook});

  factory ContactDto.fromJson(Json json) => _$ContactDtoFromJson(json);

  final String? telegram;
  final String? email;
  final String? phone;
  final String? facebook;

  ShopContact toDomain() =>
      ShopContact(telegram: _https(telegram), email: email, phone: phone, facebook: _https(facebook));

  static Uri? _https(String? text) {
    final uri = text == null ? null : Uri.tryParse(text);
    return uri != null && uri.scheme == 'https' ? uri : null;
  }
}

@JsonSerializable(createToJson: false)
final class LabelDto {
  const LabelDto({required this.text, required this.color});

  factory LabelDto.fromJson(Json json) => _$LabelDtoFromJson(json);

  final String text;
  final String color;

  ShopLabel toDomain() => ShopLabel(text: text, color: color);
}

@JsonSerializable(createToJson: false)
final class NavItemDto {
  const NavItemDto({
    required this.kind,
    required this.serviceType,
    required this.text,
    required this.href,
    required this.label,
  });

  factory NavItemDto.fromJson(Json json) => _$NavItemDtoFromJson(json);

  final String kind;
  final String? serviceType;
  final String? text;
  final String? href;
  final LabelDto? label;

  NavItem toDomain() => NavItem(
    kind: wireValue(NavItemKind.values, kind, NavItemKind.unknown),
    serviceType: wireValueOrNull(ServiceType.values, serviceType, ServiceType.unknown),
    text: text,
    href: href,
    label: label?.toDomain(),
  );
}

@JsonSerializable(createToJson: false)
final class TopCategoryDto {
  const TopCategoryDto({required this.categoryId, required this.title, required this.label});

  factory TopCategoryDto.fromJson(Json json) => _$TopCategoryDtoFromJson(json);

  final int categoryId;
  final String? title;
  final LabelDto? label;

  TopCategory toDomain() => TopCategory(categoryId: categoryId, title: title, label: label?.toDomain());
}
