import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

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

    /// The service types on show, in their order.
    required List<ServiceType> serviceTypes,
    required ShopContact contact,

    /// The navigation row staff arranged, or null for the shop's own.
    required List<NavItem>? navigation,

    /// The rows of the home page's category card; empty means automatic.
    required List<TopCategory> topCategories,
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

@freezed
abstract class ShopContact with _$ShopContact {
  const factory ShopContact({
    required Uri? telegram,
    required String? email,
    required String? phone,
    required Uri? facebook,
  }) = _ShopContact;
}

enum NavItemKind implements WireEnum {
  serviceType('type'),
  orders('orders'),
  help('help'),
  support('support'),
  link('link'),
  unknown('');

  const NavItemKind(this.wire);

  @override
  final String wire;
}

/// A small coloured word next to a row (`HOT`).
@freezed
abstract class ShopLabel with _$ShopLabel {
  const factory ShopLabel({
    required String text,

    /// `#rrggbb`.
    required String color,
  }) = _ShopLabel;
}

@freezed
abstract class NavItem with _$NavItem {
  const factory NavItem({
    required NavItemKind kind,
    required ServiceType? serviceType,

    /// Staff's own words, or null for the app's.
    required String? text,

    /// Where a [NavItemKind.link] leads: a site path or an https address.
    required String? href,
    required ShopLabel? label,
  }) = _NavItem;
}

@freezed
abstract class TopCategory with _$TopCategory {
  const factory TopCategory({
    required int categoryId,

    /// Null for the category's own name.
    required String? title,
    required ShopLabel? label,
  }) = _TopCategory;
}
