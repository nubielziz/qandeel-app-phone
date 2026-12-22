import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

part 'catalog_category.freezed.dart';

/// A category of the public catalog, in the order the staff gave it, or of a merchant's price list.
@freezed
abstract class CatalogCategory with _$CatalogCategory {
  const factory CatalogCategory({
    required int id,

    /// Empty for a category of a merchant's price list, which can be one the shop does not show.
    required String slug,
    required String name,
    required ServiceType type,
    required int serviceCount,
  }) = _CatalogCategory;
}

/// One row of the Categories menu. [count] is null while a search has no numbers.
typedef CategoryRow = ({CatalogCategory category, int? count});

/// The rows of the menu: the categories that hold something of the chosen [types], and every [chosen] one so that the menu
/// can name it. While [searching] the numbers are the [matches] of the search, which only the search engine counts.
List<CategoryRow> menuCategories(
  List<CatalogCategory> listed, {
  required List<ServiceType> types,
  required Set<int> chosen,
  required bool searching,
  Map<int, int>? matches,
}) => [
  for (final category in listed)
    if (matches != null ? matches[category.id] ?? 0 : (searching ? null : category.serviceCount) case final count
        when chosen.contains(category.id) ||
            ((count ?? category.serviceCount) > 0 && (types.isEmpty || types.contains(category.type))))
      (category: category, count: count),
];
