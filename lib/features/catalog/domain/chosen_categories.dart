import 'package:imei_hub/features/catalog/domain/catalog_category.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:imei_hub/features/shop/domain/shop_label.dart';

/// A row that opens a category, with the name and the label staff gave it, else its own name.
typedef CategoryEntry = ({CatalogCategory category, String name, ShopLabel? label});

const _mostChosen = 10;
const _automaticRows = 9;

/// The rows of the home page's category card: staff's choices, or the categories with the most services when none of those is
/// [listed].
List<CategoryEntry> topCategories(List<CatalogCategory> listed, List<ChosenCategory> chosen) {
  final rows = _chosenRows(listed, chosen);
  if (rows.isNotEmpty) return rows;
  final biggest = [...listed]
    ..sort((a, b) {
      final byCount = b.serviceCount.compareTo(a.serviceCount);
      if (byCount != 0) return byCount;
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });
  return biggest.take(_automaticRows).map(_own).toList();
}

/// Every category for a menu: staff's choices first, then the others in the shop's order.
List<CategoryEntry> categoriesChosenFirst(List<CatalogCategory> listed, List<ChosenCategory> chosen) {
  final rows = _chosenRows(listed, chosen);
  final shown = {for (final row in rows) row.category.id};
  return [...rows, ...listed.where((category) => !shown.contains(category.id)).map(_own)];
}

/// A category that is not listed (deleted, or without a service) has no row, and a repeated one only its first.
List<CategoryEntry> _chosenRows(List<CatalogCategory> listed, List<ChosenCategory> chosen) {
  final byId = {for (final category in listed) category.id: category};
  return [
    for (final choice in chosen)
      if (byId.remove(choice.categoryId) case final category?)
        (category: category, name: choice.title ?? category.name, label: choice.label),
  ].take(_mostChosen).toList();
}

CategoryEntry _own(CatalogCategory category) => (category: category, name: category.name, label: null);
