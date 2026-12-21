import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/money/money.dart';

part 'price_change.freezed.dart';

/// Which way a price moved: [down] is cheaper for the reader.
enum PriceDirection { down, up, same }

final _plainSlug = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

/// One service of a price notice, with its price before and after the change.
@freezed
abstract class PriceLine with _$PriceLine {
  const factory PriceLine({
    required int serviceId,
    required String name,
    required String? slug,
    required Money previousPrice,
    required Money price,
  }) = _PriceLine;

  const PriceLine._();

  PriceDirection get direction {
    if (price < previousPrice) return PriceDirection.down;
    return price > previousPrice ? PriceDirection.up : PriceDirection.same;
  }

  /// The change as a whole percent of the old price, without a sign and rounded half away from zero; `<1` for a change
  /// under half a percent, null when the old price is zero.
  String? get changePercent {
    final before = BigInt.from(previousPrice.units);
    if (before == BigInt.zero) return null;
    final change = BigInt.from(price.units - previousPrice.units).abs();
    final percent = (change * BigInt.from(200) + before) ~/ (before * BigInt.two);
    return percent == BigInt.zero && change > BigInt.zero ? '<1' : '$percent';
  }

  /// The site path of the service for `AppLinks.fromPath`, or null without a plain slug.
  String? get link => switch (slug) {
    final slug? when slug.length <= 200 && _plainSlug.hasMatch(slug) => '/services/$slug',
    _ => null,
  };
}
