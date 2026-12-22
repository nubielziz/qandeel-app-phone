import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/features/catalog/domain/catalog_category.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/home.dart';
import 'package:imei_hub/features/catalog/domain/merchant_price_query.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/catalog/domain/overview.dart';
import 'package:imei_hub/features/catalog/domain/search_result.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/catalog/domain/suggestions.dart';

/// The services the shop sells and, for a merchant, the services of its own catalog.
abstract interface class CatalogRepository {
  /// A public service page: prices in [currency], tax of [buyerCountry] and [region] when they are known.
  Future<ServiceDetail> service(
    String slug, {
    required String currency,
    String? buyerCountry,
    String? region,
    RequestCancellation? cancellation,
  });

  Future<MerchantServiceDetail> merchantService(int id, {RequestCancellation? cancellation});

  /// The rows from [start] of the plain list, for a [query] without a search text.
  Future<Page<Service>> services(
    CatalogQuery query, {
    required String currency,
    required int start,
    required int limit,
    RequestCancellation? cancellation,
  });

  /// The slug of the listed service [id], or null when it is not on sale. The API finds a service only by its slug, so this looks
  /// through the list.
  Future<String?> slugOfService(int id, {RequestCancellation? cancellation});

  /// Page [page] (from 1) of the text search of [query].
  Future<SearchPage> search(
    CatalogQuery query, {
    required String currency,
    required int page,
    RequestCancellation? cancellation,
  });

  /// What to offer for a typed [text]; the empty text gives the popular searches.
  Future<SuggestAnswer> suggest(String text, {String? currency, RequestCancellation? cancellation});

  CachedResource<List<CatalogCategory>> categories();

  CachedResource<List<HomePicture>> banners();

  CachedResource<List<HomeSection>> homeSections({required String currency});

  CachedResource<CatalogOverview> overview({required String currency});

  Future<Page<MerchantService>> merchantServices(
    MerchantPriceQuery query, {
    required int start,
    required int limit,
    RequestCancellation? cancellation,
  });

  /// The categories of the services the signed-in merchant may order, in the order of the price list, each with how many it holds
  /// there. The API has no list of them, so this reads all rows; it takes their prices as shown to the merchant.
  Future<List<CatalogCategory>> merchantCategories({RequestCancellation? cancellation});

  /// The merchant's price list as a CSV file, narrowed to the type and category of [query].
  Future<DownloadedFile> exportPrices(MerchantPriceQuery query);

  /// What the signed-in merchant pays for these services, at most 100. One that is missing cannot be bought.
  Future<Map<int, Money>> ownPrices(List<int> ids, {RequestCancellation? cancellation});

  /// The searches made on this device.
  Future<List<String>> recentSearches();

  Future<void> saveRecentSearches(List<String> searches);
}
