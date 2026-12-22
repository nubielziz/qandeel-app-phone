import 'dart:convert';

import 'package:imei_hub/core/format/text.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/catalog/domain/catalog_category.dart';
import 'package:imei_hub/features/catalog/domain/search_text.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:meta/meta.dart';

/// The order of a list of services.
enum ServiceSort {
  /// Best match first, only with a search text.
  relevance,

  /// Category by category, only without a search text.
  group,
  popular,
  newest,
  priceAsc,
  priceDesc,
  title;

  /// The sorts a list offers, its default first.
  static List<ServiceSort> offered({required bool search}) => [
    search ? relevance : group,
    popular,
    newest,
    priceAsc,
    priceDesc,
    title,
  ];
}

/// A category a list is narrowed to. Without an [id] the API does not list it: it is not sent, only shown so that it can
/// be removed.
typedef CategoryFilter = ({int? id, String name});

/// The sort words of a link to the list.
const _sortWords = {
  'relevance': ServiceSort.relevance,
  'group': ServiceSort.group,
  'popular': ServiceSort.popular,
  'newest': ServiceSort.newest,
  'price_asc': ServiceSort.priceAsc,
  'price_desc': ServiceSort.priceDesc,
  'title': ServiceSort.title,
};

/// What a list of services shows. Every spelling of one filter is the same value, so it is one query.
@immutable
final class CatalogQuery {
  factory CatalogQuery({
    String search = '',
    Iterable<ServiceType> types = const [],
    Iterable<String> brands = const [],
    Iterable<String> networks = const [],
    Iterable<String> countries = const [],
    Iterable<CategoryFilter> categories = const [],
    bool inStockOnly = false,
    int? minPrice,
    int? maxPrice,
    ServiceSort? sort,
  }) {
    final text = _searchFor(search);
    final offered = ServiceSort.offered(search: text.isNotEmpty);
    var low = _bound(minPrice);
    var high = _bound(maxPrice);
    if (low != null && high != null && low > high) (low, high) = (high, low);
    return CatalogQuery._(
      search: text,
      types: List.unmodifiable(
        ({...types}..remove(ServiceType.unknown)).toList()..sort((a, b) => a.wire.compareTo(b.wire)),
      ),
      brands: _values(brands),
      networks: _values(networks),
      countries: _values(countries),
      categories: _categories(categories),
      inStockOnly: inStockOnly,
      // A lowest price of nothing bounds nothing.
      minPrice: low == 0 ? null : low,
      maxPrice: high,
      sort: offered.contains(sort) ? sort! : offered.first,
    );
  }

  /// The list a link leads to. A category is named by its slug there, and only one that is [listed] can be asked for.
  factory CatalogQuery.fromDestination(ServicesDestination link, List<CatalogCategory> listed) => CatalogQuery(
    search: link.search ?? '',
    types: link.types.map((word) => wireValue(ServiceType.values, word, ServiceType.unknown)),
    brands: link.brands,
    networks: link.networks,
    countries: link.countries,
    categories: link.categories.map((slug) => _categoryOf(slug, listed)),
    inStockOnly: link.inStockOnly,
    minPrice: link.minPrice,
    maxPrice: link.maxPrice,
    sort: _sortWords[link.sort],
  );

  const CatalogQuery._({
    required this.search,
    required this.types,
    required this.brands,
    required this.networks,
    required this.countries,
    required this.categories,
    required this.inStockOnly,
    required this.minPrice,
    required this.maxPrice,
    required this.sort,
  });

  /// The text searched for, or empty for the plain list.
  final String search;
  final List<ServiceType> types;
  final List<String> brands;
  final List<String> networks;
  final List<String> countries;
  final List<CategoryFilter> categories;
  final bool inStockOnly;

  /// Whole units of the shown currency.
  final int? minPrice;
  final int? maxPrice;
  final ServiceSort sort;

  bool get isSearch => search.isNotEmpty;

  String get _identity => jsonEncode([
    search,
    [for (final type in types) type.wire],
    brands,
    networks,
    countries,
    [
      for (final category in categories) [category.id, category.name],
    ],
    inStockOnly,
    minPrice,
    maxPrice,
    sort.name,
  ]);

  @override
  bool operator ==(Object other) => other is CatalogQuery && other._identity == _identity;

  @override
  int get hashCode => _identity.hashCode;
}

/// The API accepts 100 characters. A text with nothing to search for is no search.
String _searchFor(String typed) {
  final text = cutText(cleanText(latinDigits(typed)), 100).trim();
  return searchText(text).isEmpty ? '' : text;
}

int? _bound(int? price) => price != null && price >= 0 && price <= 999999999999 ? price : null;

List<String> _values(Iterable<String> raw) =>
    List.unmodifiable(({for (final value in raw) cleanText(value)}..remove('')).toList()..sort());

List<CategoryFilter> _categories(Iterable<CategoryFilter> chosen) {
  final unique = <Object, CategoryFilter>{};
  for (final category in chosen) {
    unique[category.id ?? category.name.toLowerCase()] ??= category;
  }
  const last = 1 << 52;
  return List.unmodifiable(
    unique.values.toList()..sort((a, b) {
      final byId = (a.id ?? last).compareTo(b.id ?? last);
      return byId != 0 ? byId : a.name.compareTo(b.name);
    }),
  );
}

/// A slug is `<id>-<words>`: only the number counts, and the words name a category that is not listed.
CategoryFilter _categoryOf(String slug, List<CatalogCategory> listed) {
  final id = int.tryParse(RegExp(r'^(\d{1,9})(?:-|$)').firstMatch(slug.trim())?.group(1) ?? '');
  for (final category in listed) {
    if (category.id == id) return (id: category.id, name: category.name);
  }
  final words = slug.replaceFirst(RegExp(r'^\d+-?'), '').replaceAll('-', ' ').trim();
  return (id: null, name: words.isEmpty ? slug : words);
}
