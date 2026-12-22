import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/app_link.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:imei_hub/features/catalog/data/category_dto.dart';
import 'package:imei_hub/features/catalog/data/home_dto.dart';
import 'package:imei_hub/features/catalog/data/merchant_service_dto.dart';
import 'package:imei_hub/features/catalog/data/search_dto.dart';
import 'package:imei_hub/features/catalog/data/service_dto.dart';
import 'package:imei_hub/features/catalog/data/suggest_dto.dart';
import 'package:imei_hub/features/catalog/domain/catalog_category.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/catalog_repository.dart';
import 'package:imei_hub/features/catalog/domain/home.dart';
import 'package:imei_hub/features/catalog/domain/merchant_price_query.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/catalog/domain/overview.dart';
import 'package:imei_hub/features/catalog/domain/recent_searches.dart';
import 'package:imei_hub/features/catalog/domain/search_result.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/catalog/domain/suggestions.dart';

final class ApiCatalogRepository implements CatalogRepository {
  const ApiCatalogRepository(this._api, this._store, this._links, this._now, {required this._onCurrencyRefused});

  static const _recentKey = 'preference.recentSearches';

  /// How the whole list is read: pages of the most a page holds, up to a bound.
  static const _pageRows = 100;
  static const _mostRows = 1000;

  static const _searchRows = 24;

  final ApiClient _api;
  final JsonStore _store;
  final AppLinks _links;
  final DateTime Function() _now;

  /// The shop does not offer the currency any more that prices were asked in. It can go at any time, also by itself when its
  /// rate gets old.
  final void Function() _onCurrencyRefused;

  /// An answer with prices in the currency of the request.
  Future<T> _priced<T>(Future<T> answer) async {
    try {
      return await answer;
    } on ApiFailure catch (failure) {
      if (failure.field('currency') != null) _onCurrencyRefused();
      rethrow;
    }
  }

  @override
  Future<ServiceDetail> service(
    String slug, {
    required String currency,
    String? buyerCountry,
    String? region,
    RequestCancellation? cancellation,
  }) => _priced(
    _api.get(
      '/store/v1/services/${segment(slug)}',
      query: {'currency': currency, 'buyerCountry': buyerCountry, 'region': region},
      decode: (json) => object(ServiceDetailDto.fromJson)(json).toDomain(),
      cancellation: cancellation,
    ),
  );

  @override
  Future<MerchantServiceDetail> merchantService(int id, {RequestCancellation? cancellation}) => _api.get(
    '/client/services/${segment(id)}',
    decode: (json) => object(MerchantServiceDetailDto.fromJson)(json).toDomain(),
    cancellation: cancellation,
  );

  @override
  Future<Page<Service>> services(
    CatalogQuery query, {
    required String currency,
    required int start,
    required int limit,
    RequestCancellation? cancellation,
  }) => _priced(
    _api.list(
      '/store/v1/services',
      query: listQuery(
        start: start,
        limit: limit,
        sort: switch (query.sort) {
          ServiceSort.group => const [('group', SortOrder.asc)],
          ServiceSort.popular => const [('popular', SortOrder.desc)],
          ServiceSort.newest => const [('listedAt', SortOrder.desc)],
          ServiceSort.priceAsc => const [('price', SortOrder.asc)],
          ServiceSort.priceDesc => const [('price', SortOrder.desc)],
          ServiceSort.title => const [('title', SortOrder.asc)],
          // Only a search has a best match.
          ServiceSort.relevance => const [],
        },
        filters: {..._filters(query), 'currency': currency},
      ),
      decodeItem: (json) => object(ServiceDto.fromJson)(json).toDomain(),
      cancellation: cancellation,
    ),
  );

  @override
  Future<String?> slugOfService(int id, {RequestCancellation? cancellation}) async {
    await for (final page in _listed(cancellation: cancellation)) {
      for (final service in page.items) {
        if (service.id == id) return service.slug;
      }
    }
    return null;
  }

  /// Every listed service, a page at a time.
  Stream<Page<Service>> _listed({String? currency, RequestCancellation? cancellation}) async* {
    var read = 0;
    for (var start = 0; start < _mostRows; start += _pageRows) {
      final page = await _priced(
        _api.list(
          '/store/v1/services',
          query: listQuery(start: start, limit: _pageRows, filters: {'currency': currency}),
          decodeItem: (json) => object(ServiceDto.fromJson)(json).toDomain(),
          cancellation: cancellation,
        ),
      );
      yield page;
      read += page.items.length;
      if (page.items.isEmpty || read >= page.total) return;
    }
  }

  @override
  Future<SearchPage> search(
    CatalogQuery query, {
    required String currency,
    required int page,
    RequestCancellation? cancellation,
  }) => _priced(
    _api.get(
      '/store/v1/search',
      query: {
        'q': query.search,
        'page': page,
        'perPage': _searchRows,
        'currency': currency,
        ..._filters(query),
        // Best match and best sellers have one direction, so the route takes none for them.
        ...switch (query.sort) {
          ServiceSort.popular => const {'sort': 'popular'},
          ServiceSort.newest => const {'sort': 'listedAt', 'order': 'desc'},
          ServiceSort.priceAsc => const {'sort': 'price', 'order': 'asc'},
          ServiceSort.priceDesc => const {'sort': 'price', 'order': 'desc'},
          ServiceSort.title => const {'sort': 'title', 'order': 'asc'},
          ServiceSort.relevance || ServiceSort.group => const <String, Object>{},
        },
      },
      decode: (json) => object(SearchDto.fromJson)(json).toDomain(),
      cancellation: cancellation,
    ),
  );

  /// The filters both lists take.
  Query _filters(CatalogQuery query) => {
    'type': [for (final type in query.types) type.wire],
    'categoryId': [for (final category in query.categories) ?category.id],
    'brand': query.brands,
    'network': query.networks,
    'country': query.countries,
    if (query.inStockOnly) 'availability': 'in_stock',
    'minPrice': query.minPrice,
    'maxPrice': query.maxPrice,
  };

  @override
  Future<SuggestAnswer> suggest(String text, {String? currency, RequestCancellation? cancellation}) => _priced(
    _api.get(
      // The route requires `q` also when it is empty, and a query leaves empty values out.
      text.isEmpty ? '/store/v1/search/suggest?q=' : '/store/v1/search/suggest',
      query: {'q': text, 'currency': currency},
      decode: (json) => object(SuggestDto.fromJson)(json).toDomain(),
      cancellation: cancellation,
    ),
  );

  @override
  CachedResource<List<CatalogCategory>> categories() => CachedResource(
    store: _store,
    key: 'catalog.categories',
    load: () => _api.get('/store/v1/categories', decode: (json) => json),
    decode: (json) => object(CategoriesDto.fromJson)(json).toDomain(),
    now: _now,
  );

  @override
  CachedResource<List<HomePicture>> banners() => CachedResource(
    store: _store,
    key: 'catalog.banners',
    load: () => _api.get('/store/v1/home-banners', decode: (json) => json),
    decode: (json) => object(HomeBannersDto.fromJson)(json).toDomain(_links),
    now: _now,
  );

  @override
  CachedResource<List<HomeSection>> homeSections({required String currency}) => CachedResource(
    store: _store,
    key: 'catalog.home.$currency',
    load: () => _priced(_api.get('/store/v1/home-sections', query: {'currency': currency}, decode: (json) => json)),
    decode: (json) => object(HomeSectionsDto.fromJson)(json).toDomain(_links),
    now: _now,
  );

  @override
  CachedResource<CatalogOverview> overview({required String currency}) => CachedResource(
    store: _store,
    key: 'catalog.overview.$currency',
    load: () => _countCatalog(currency),
    decode: _decodeOverview,
    now: _now,
  );

  /// Reads the list and keeps only its numbers, so the rows are never stored.
  Future<Json> _countCatalog(String currency) async {
    final rows = <Service>[];
    var total = 0;
    await for (final page in _listed(currency: currency)) {
      rows.addAll(page.items);
      total = page.total;
    }
    final overview = catalogOverview(rows, total: total);
    List<List<Object>> pairs(List<NameCount> counts) => [
      for (final entry in counts) [entry.name, entry.count],
    ];
    return {
      'serviceCount': overview.serviceCount,
      'brands': pairs(overview.brands),
      'networks': pairs(overview.networks),
      if (overview.lowestPrice case final price?) 'lowestPrice': [price.amount, price.currency],
    };
  }

  static CatalogOverview _decodeOverview(Object? json) {
    final map = json! as Json;
    List<NameCount> counts(String key) => [
      for (final pair in (map[key] as List<dynamic>).cast<List<dynamic>>())
        (name: pair[0] as String, count: pair[1] as int),
    ];
    final price = map['lowestPrice'] as List<dynamic>?;
    return CatalogOverview(
      serviceCount: map['serviceCount'] as int,
      brands: counts('brands'),
      networks: counts('networks'),
      lowestPrice: price == null ? null : Money.parse(price[0] as String, price[1] as String),
    );
  }

  @override
  Future<Page<MerchantService>> merchantServices(
    MerchantPriceQuery query, {
    required int start,
    required int limit,
    RequestCancellation? cancellation,
  }) => _api.list(
    '/client/services',
    query: listQuery(
      start: start,
      limit: limit,
      sort: switch (query.sort) {
        PriceListSort.category => const [('category', SortOrder.asc), ('name', SortOrder.asc)],
        PriceListSort.name => const [('name', SortOrder.asc)],
        PriceListSort.type => const [('type', SortOrder.asc), ('name', SortOrder.asc)],
      },
      search: query.search,
      filters: {'type': query.type?.wire, 'categoryId': query.categoryId},
    ),
    decodeItem: (json) => object(MerchantServiceDto.fromJson)(json).toDomain(),
    cancellation: cancellation,
  );

  @override
  Future<List<CatalogCategory>> merchantCategories({RequestCancellation? cancellation}) async {
    final categories = <int, CatalogCategory>{};
    var read = 0;
    while (true) {
      final page = await merchantServices(
        MerchantPriceQuery(),
        start: read,
        limit: _mostRows,
        cancellation: cancellation,
      );
      for (final MerchantService(:category, :type) in page.items) {
        final known = categories[category.id];
        categories[category.id] = known == null
            ? CatalogCategory(id: category.id, slug: '', name: category.name, type: type, serviceCount: 1)
            : known.copyWith(serviceCount: known.serviceCount + 1);
      }
      read += page.items.length;
      if (page.items.isEmpty || read >= page.total) return categories.values.toList();
    }
  }

  @override
  Future<DownloadedFile> exportPrices(MerchantPriceQuery query) => _api.download(
    '/client/prices/export',
    fallbackName: 'prices.csv',
    query: {'type': query.type?.wire, 'categoryId': query.categoryId},
  );

  @override
  Future<Map<int, Money>> ownPrices(List<int> ids, {RequestCancellation? cancellation}) async {
    final page = await _api.list(
      '/client/services',
      query: listQuery(start: 0, limit: ids.length, filters: {'ids': ids.join(',')}),
      decodeItem: _ownPrice,
      cancellation: cancellation,
    );
    return {for (final (:id, :price) in page.items) id: ?price};
  }

  /// A row without a usable price is a service this account cannot buy.
  static ({int id, Money? price}) _ownPrice(Object? json) {
    final row = object(MerchantServiceDto.fromJson)(json);
    final price = row.currency.isEmpty ? null : Money.tryParse(row.price, row.currency);
    return (id: row.id, price: price == null || price.isNegative ? null : price);
  }

  @override
  Future<List<String>> recentSearches() async => readRecentSearches(await _store.read(_recentKey));

  @override
  Future<void> saveRecentSearches(List<String> searches) =>
      searches.isEmpty ? _store.delete(_recentKey) : _store.write(_recentKey, searches);
}
