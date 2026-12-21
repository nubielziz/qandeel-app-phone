import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_label.dart';

part 'shop_menu.freezed.dart';

enum ShopMenuKind implements WireEnum {
  /// The services of one type.
  serviceType('type'),
  orders('orders'),
  help('help'),
  support('support'),

  /// Any other link of the staff.
  link('link'),
  unknown('');

  const ShopMenuKind(this.wire);

  @override
  final String wire;
}

/// An item of the shop's menu.
@freezed
abstract class ShopMenuItem with _$ShopMenuItem {
  const factory ShopMenuItem({
    required ShopMenuKind kind,

    /// The type of a [ShopMenuKind.serviceType] item, else null.
    required ServiceType? serviceType,

    /// Staff's own words, or null for the app's. A [ShopMenuKind.link] always has them.
    required String? text,
    required AppDestination destination,
    required ShopLabel? label,
  }) = _ShopMenuItem;
}

/// The item as the app shows it, or null for one it cannot: a kind or a service type it does not know, or a link without words
/// or without a safe address ([link]).
ShopMenuItem? shopMenuItem(
  ShopMenuKind kind, {
  ServiceType? serviceType,
  String? text,
  AppDestination? link,
  ShopLabel? label,
}) {
  final words = text == null || text.trim().isEmpty ? null : text.trim();
  final type = kind == ShopMenuKind.serviceType && serviceType != ServiceType.unknown ? serviceType : null;
  final destination = switch (kind) {
    ShopMenuKind.serviceType when type != null => AppDestination.services(types: [type.wire]),
    ShopMenuKind.orders => const AppDestination.orders(),
    ShopMenuKind.help => const AppDestination.helpCentre(),
    ShopMenuKind.support => const AppDestination.support(),
    ShopMenuKind.link when words != null => link,
    _ => null,
  };
  if (destination == null) return null;
  return ShopMenuItem(kind: kind, serviceType: type, text: words, destination: destination, label: label);
}

/// The menu of a shop whose staff arranged none.
List<ShopMenuItem> ownShopMenu({required List<ServiceType> serviceTypes, required bool helpCenter}) => [
  for (final type in serviceTypes) ?shopMenuItem(ShopMenuKind.serviceType, serviceType: type),
  ?shopMenuItem(ShopMenuKind.orders),
  if (helpCenter) ?shopMenuItem(ShopMenuKind.help),
  ?shopMenuItem(ShopMenuKind.support),
];

/// The types that are on show when the shop does not say which.
const defaultServiceTypes = [ServiceType.imei, ServiceType.server, ServiceType.file, ServiceType.remote];

/// Of the types the shop [sent], those the app knows, each once and in their order.
List<ServiceType> typesOnShow(Iterable<ServiceType> sent) {
  final known = [
    for (final type in ServiceType.values)
      if (type != ServiceType.unknown && sent.contains(type)) type,
  ];
  return known.isEmpty ? defaultServiceTypes : known;
}
