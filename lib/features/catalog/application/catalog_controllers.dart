import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/catalog/data/api_catalog_repository.dart';
import 'package:imei_hub/features/catalog/domain/catalog_category.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/catalog_repository.dart';
import 'package:imei_hub/features/catalog/domain/search_result.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

final catalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => ApiCatalogRepository(
    ref.watch(apiClientProvider),
    ref.watch(jsonStoreProvider),
    ref.watch(appLinksProvider),
    ref.watch(clockProvider),
    // The settings then say which currencies are left, and prices show in the base one.
    onCurrencyRefused: () => unawaited(ref.read(shopConfigProvider.notifier).refresh()),
  ),
);

/// Changes only with the code, not each time the shop's settings are read again.
final _currencyCodeProvider = Provider<String?>((ref) => ref.watch(currencyProvider).value?.code);

/// For `source()`: the code to ask prices in. A list or a page starts again only for another currency.
Future<String> Function() _watchCurrency(Ref ref) {
  final code = ref.watch(_currencyCodeProvider);
  if (code != null) return () async => code;
  return () async {
    // Without the shop's settings there is no currency, so trying again reads them first.
    if (ref.read(currencyProvider).hasError) {
      final failure = await ref.read(shopConfigProvider.notifier).refresh();
      if (failure != null) throw failure;
      // Closed or started again meanwhile: this read is for nobody.
      if (!ref.mounted) throw const CancelledFailure();
    }
    return (await ref.read(currencyProvider.future)).code;
  };
}

/// The services of one query, 24 a page: the plain list, or the text search when the query has a text.
final class CatalogListController extends PagedNotifier<Service> {
  CatalogListController(this.query);

  final CatalogQuery query;

  SearchInfo? _searchInfo;

  /// What only a search has, of the list on screen.
  SearchInfo? get searchInfo => _searchInfo;

  @override
  int get pageSize => 24;

  @override
  ReadPage<Service> source() {
    _searchInfo = null;
    final repository = ref.watch(catalogRepositoryProvider);
    final currency = _watchCurrency(ref);
    if (!query.isSearch) {
      return (start, limit, cancellation) async => repository.services(
        query,
        currency: await currency(),
        start: start,
        limit: limit,
        cancellation: cancellation,
      );
    }
    return (start, limit, cancellation) async {
      final result = await repository.search(
        query,
        currency: await currency(),
        page: start ~/ limit + 1,
        cancellation: cancellation,
      );
      if (start == 0 && !cancellation.isCancelled) _searchInfo = result.info;
      return result.page;
    };
  }

  @override
  Object idOf(Service item) => item.id;
}

final catalogListProvider = NotifierProvider.autoDispose
    .family<CatalogListController, AsyncValue<PagedState<Service>>, CatalogQuery>(CatalogListController.new);

/// What the search of [catalogListProvider] found out besides its rows; null for the plain list and until it answered.
final catalogSearchInfoProvider = Provider.autoDispose.family<SearchInfo?, CatalogQuery>((ref, query) {
  ref.watch(catalogListProvider(query));
  return ref.read(catalogListProvider(query).notifier).searchInfo;
});

/// The categories of the public catalog.
final class CatalogCategoriesController extends CachedNotifier<List<CatalogCategory>> with FollowsSettings {
  @override
  CachedResource<List<CatalogCategory>> resource() {
    followSettings();
    return ref.watch(catalogRepositoryProvider).categories();
  }
}

/// What could not be read is read again as soon as the shop's settings can be.
mixin FollowsSettings<T> on CachedNotifier<T> {
  void followSettings() => ref.listen(shopConfigProvider, (before, now) {
    if ((before?.hasError ?? false) && now.hasValue && !state.hasValue) unawaited(refresh());
  });
}

final catalogCategoriesProvider = AsyncNotifierProvider.autoDispose<CatalogCategoriesController, List<CatalogCategory>>(
  CatalogCategoriesController.new,
);

/// The query of a link to the list. A link names its categories by their address, so one with a category waits for them, and
/// fails when they cannot be read.
final linkedQueryProvider = FutureProvider.autoDispose.family<CatalogQuery, ServicesDestination>((ref, link) async {
  final listed = link.categories.isEmpty
      ? const <CatalogCategory>[]
      : await ref.watch(catalogCategoriesProvider.future);
  return CatalogQuery.fromDestination(link, listed);
});

/// The Categories menu of one list.
final categoryMenuProvider = Provider.autoDispose.family<AsyncValue<List<CategoryRow>>, CatalogQuery>((ref, query) {
  final matches = query.isSearch ? ref.watch(catalogSearchInfoProvider(query))?.categoryMatches : null;
  return ref
      .watch(catalogCategoriesProvider)
      .whenData(
        (listed) => menuCategories(
          listed,
          types: query.types,
          chosen: {for (final category in query.categories) ?category.id},
          searching: query.isSearch,
          matches: matches,
        ),
      );
});

/// A service page, with the buyer's country and region when they are known, for the tax.
typedef ServicePageKey = ({String slug, String? buyerCountry, String? region});

/// One public service page. The value null says that the service is not on sale.
final class ServicePageController extends RefreshableNotifier<ServiceDetail?> {
  ServicePageController(this.page);

  final ServicePageKey page;

  @override
  Read<ServiceDetail?> source() {
    final repository = ref.watch(catalogRepositoryProvider);
    final currency = _watchCurrency(ref);
    return (cancellation) async {
      try {
        return await repository.service(
          page.slug,
          currency: await currency(),
          buyerCountry: page.buyerCountry,
          region: page.region,
          cancellation: cancellation,
        );
      } on ApiFailure catch (failure) {
        if (failure.code != ApiCodes.notFound) rethrow;
        return null;
      }
    };
  }
}

final servicePageProvider = NotifierProvider.autoDispose
    .family<ServicePageController, AsyncValue<ServiceDetail?>, ServicePageKey>(ServicePageController.new);
