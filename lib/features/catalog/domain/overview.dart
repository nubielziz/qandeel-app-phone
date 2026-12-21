import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';

part 'overview.freezed.dart';

/// A brand or a network and how many services it has.
typedef NameCount = ({String name, int count});

/// The catalog in numbers, for the tiles of the home page.
@freezed
abstract class CatalogOverview with _$CatalogOverview {
  const factory CatalogOverview({
    required int serviceCount,

    /// The most services first, then by name.
    required List<NameCount> brands,
    required List<NameCount> networks,

    /// The lowest public price, or null for an empty catalog. Never shown to a merchant as its own.
    required Money? lowestPrice,
  }) = _CatalogOverview;
}

/// The numbers of the listed services, of which there are [total] ([services] can be the first part of them).
CatalogOverview catalogOverview(List<Service> services, {required int total}) {
  Money? lowest;
  for (final service in services) {
    if (lowest == null || service.price.gross < lowest) lowest = service.price.gross;
  }
  return CatalogOverview(
    serviceCount: total,
    brands: _counts(services.map((service) => service.brand)),
    networks: _counts(services.map((service) => service.network)),
    lowestPrice: lowest,
  );
}

List<NameCount> _counts(Iterable<String> names) {
  final counts = <String, int>{};
  for (final name in names) {
    if (name.isNotEmpty) counts[name] = (counts[name] ?? 0) + 1;
  }
  return [for (final MapEntry(:key, :value) in counts.entries) (name: key, count: value)]..sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    return byCount != 0 ? byCount : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
}
