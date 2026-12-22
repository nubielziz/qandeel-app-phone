import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/money_format.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

extension ChangedQuery on CatalogQuery {
  /// This list with other values for some of its filters. [price] holds both ends of the range.
  CatalogQuery changed({
    String? search,
    Iterable<ServiceType>? types,
    Iterable<String>? brands,
    Iterable<String>? networks,
    Iterable<String>? countries,
    Iterable<CategoryFilter>? categories,
    bool? inStockOnly,
    ({int? min, int? max})? price,
    ServiceSort? sort,
  }) => CatalogQuery(
    search: search ?? this.search,
    types: types ?? this.types,
    brands: brands ?? this.brands,
    networks: networks ?? this.networks,
    countries: countries ?? this.countries,
    categories: categories ?? this.categories,
    inStockOnly: inStockOnly ?? this.inStockOnly,
    minPrice: price == null ? minPrice : price.min,
    maxPrice: price == null ? maxPrice : price.max,
    sort: sort ?? this.sort,
  );
}

String nameOfSort(ServiceSort sort) => switch (sort) {
  ServiceSort.relevance => 'Best match',
  ServiceSort.group => 'By category',
  ServiceSort.popular => 'Best sellers',
  ServiceSort.newest => 'New arrivals',
  ServiceSort.priceAsc => 'Price: low to high',
  ServiceSort.priceDesc => 'Price: high to low',
  ServiceSort.title => 'Name (A to Z)',
};

/// A filter that is on: its words, and the list without it.
typedef ActiveFilter = ({String label, CatalogQuery without});

/// Everything that narrows or orders [query] beyond what [plain] does, each to be taken away alone. [currency] is that of the
/// price range, when it is known.
List<ActiveFilter> activeFilters(CatalogQuery query, {required CatalogQuery plain, String? currency}) {
  String price(int whole) =>
      currency == null ? formatNumber(whole) : formatMoney(Money.fromUnits(whole * Money.scale, currency), decimals: 0);
  List<ActiveFilter> each<T>(List<T> values, String Function(T) label, CatalogQuery Function(List<T> rest) without) => [
    for (final value in values)
      (
        label: label(value),
        without: without([
          for (final other in values)
            if (other != value) other,
        ]),
      ),
  ];
  return [
    ...each(query.categories, (category) => category.name, (rest) => query.changed(categories: rest)),
    // One type is what the buttons above the list show.
    if (query.types.length > 1 || (query.types.isNotEmpty && plain.types.isEmpty))
      ...each(query.types, nameOfType, (rest) => query.changed(types: rest)),
    if (query.inStockOnly) (label: 'In stock only', without: query.changed(inStockOnly: false)),
    ...each(query.brands, (brand) => brand, (rest) => query.changed(brands: rest)),
    ...each(query.networks, (network) => network, (rest) => query.changed(networks: rest)),
    ...each(query.countries, countryName, (rest) => query.changed(countries: rest)),
    if (query.minPrice != null || query.maxPrice != null)
      (
        label: switch ((query.minPrice, query.maxPrice)) {
          (final min?, final max?) => 'Price: ${price(min)} to ${price(max)}',
          (final min?, null) => 'Price: from ${price(min)}',
          (_, final max) => 'Price: up to ${price(max!)}',
        },
        without: query.changed(price: (min: null, max: null)),
      ),
    if (query.sort != plain.sort)
      (
        label: query.sort == ServiceSort.group ? 'Sorted by category' : 'Sorted by: ${nameOfSort(query.sort)}',
        without: query.changed(sort: plain.sort),
      ),
  ];
}

/// The filters that are on. A tap on one takes it away.
class ActiveFilterChips extends StatelessWidget {
  const ActiveFilterChips(this.filters, {required this.onChanged, required this.onClear, super.key});

  final List<ActiveFilter> filters;
  final ValueChanged<CatalogQuery> onChanged;

  /// Takes all of them away.
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: 'Active filters',
    child: Wrap(
      spacing: 8,
      // A target is higher than its pill, until the text is large.
      runSpacing: context.largeText ? 8 : 0,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final filter in filters)
          PillButton(
            filter.label,
            label: 'Remove filter: ${filter.label}',
            icon: LucideIcons.x,
            onTap: () => onChanged(filter.without),
          ),
        if (filters.length > 1) LinkButton('Clear all', onTap: onClear),
      ],
    ),
  );
}

/// A small round button for one word: a filter to take away, or a search to try.
class PillButton extends StatelessWidget {
  const PillButton(this.text, {required this.onTap, super.key, this.label, this.icon});

  final String text;

  /// What a tap does, for screen readers, when [text] does not say it.
  final String? label;
  final LucideIcon? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      onTap: onTap,
      label: label,
      radius: BorderRadius.circular(18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Container(
            constraints: const BoxConstraints(minHeight: 34),
            padding: EdgeInsets.fromLTRB(13, 6, icon == null ? 13 : 10, 6),
            decoration: BoxDecoration(color: colors.accentSoft, borderRadius: BorderRadius.circular(18)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(text, style: AppType.smallStrong.copyWith(color: colors.accentInk)),
                ),
                if (icon case final icon?) ...[
                  const SizedBox(width: 6),
                  AppIcon(icon, size: 15, stroke: 2.4, color: colors.accentInk),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
