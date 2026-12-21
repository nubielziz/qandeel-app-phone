import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/features/shop/domain/contact_link.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_label.dart';
import 'package:imei_hub/features/shop/domain/shop_menu.dart';

part 'shop_config.freezed.dart';

/// The shop's public settings.
@freezed
abstract class ShopConfig with _$ShopConfig {
  const factory ShopConfig({
    required String baseCurrency,
    required List<ShopCurrency> currencies,
    required List<TaxRate> taxRates,

    /// The gateways a checkout can be paid with. Empty while the shop has none.
    required List<ShopPaymentMethod> paymentMethods,

    /// Whether the API takes a checkout without an account.
    required bool guestCheckout,

    /// Whether the checkout must ask for the waiver of the right of withdrawal.
    required bool withdrawalWaiver,

    /// The documents a checkout must accept, with the version that is in force.
    required List<LegalDocument> legalDocuments,

    /// Whether the shop shows its help centre.
    required bool helpCenter,

    /// The service types on show, in their order; never empty.
    required List<ServiceType> serviceTypes,

    /// The ways to reach the shop, in their order.
    required List<ContactLink> contact,

    /// The items of the menu, in their order: staff's, or the shop's own row.
    required List<ShopMenuItem> menu,

    /// The categories staff put first, in their order; empty means automatic.
    required List<ChosenCategory> chosenCategories,
  }) = _ShopConfig;

  const ShopConfig._();

  /// The currency with this code, or the base currency.
  ShopCurrency currency(String? code) => currencies.firstWhere(
    (currency) => currency.code == code?.toUpperCase(),
    orElse: () => currencies.firstWhere(
      (currency) => currency.code == baseCurrency,
      orElse: () => ShopCurrency(code: baseCurrency, name: baseCurrency, decimals: 2, fxRate: DecimalValue.parse('1')),
    ),
  );
}

@freezed
abstract class ShopCurrency with _$ShopCurrency {
  const factory ShopCurrency({
    required String code,
    required String name,
    required int decimals,

    /// Units for one unit of the base currency.
    required DecimalValue fxRate,
  }) = _ShopCurrency;
}

@freezed
abstract class TaxRate with _$TaxRate {
  const factory TaxRate({
    required String country,

    /// Empty for the whole country.
    required String region,
    required DecimalValue percent,
    required String taxType,
    required String label,
  }) = _TaxRate;
}

@freezed
abstract class ShopPaymentMethod with _$ShopPaymentMethod {
  const factory ShopPaymentMethod({
    required String code,
    required String name,
    required bool supports3ds,

    /// The ready-made method it was made from (it names a bundled logo), or null.
    required String? preset,

    /// The public path of an uploaded logo, or null.
    required String? logoPath,
  }) = _ShopPaymentMethod;
}

enum LegalDocumentType implements WireEnum {
  terms('terms'),
  privacy('privacy'),
  refund('refund'),
  cookies('cookies'),
  unknown('');

  const LegalDocumentType(this.wire);

  @override
  final String wire;
}

@freezed
abstract class LegalDocument with _$LegalDocument {
  const factory LegalDocument({
    required LegalDocumentType type,
    required String version,
    required DateTime? effectiveFrom,
  }) = _LegalDocument;
}

/// A category staff chose to put first.
@freezed
abstract class ChosenCategory with _$ChosenCategory {
  const factory ChosenCategory({
    required int categoryId,

    /// Staff's name for it, or null for the category's own.
    required String? title,
    required ShopLabel? label,
  }) = _ChosenCategory;
}
