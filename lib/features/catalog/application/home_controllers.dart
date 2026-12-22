import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_category.dart';
import 'package:imei_hub/features/catalog/domain/catalog_repository.dart';
import 'package:imei_hub/features/catalog/domain/chosen_categories.dart';
import 'package:imei_hub/features/catalog/domain/home.dart';
import 'package:imei_hub/features/catalog/domain/overview.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';

/// The banners of the home page's slider.
final class HomeBannersController extends CachedNotifier<List<HomePicture>> with FollowsSettings {
  @override
  CachedResource<List<HomePicture>> resource() {
    followSettings();
    return ref.watch(catalogRepositoryProvider).banners();
  }
}

final homeBannersProvider = AsyncNotifierProvider.autoDispose<HomeBannersController, List<HomePicture>>(
  HomeBannersController.new,
);

/// A public answer with prices in it: kept by currency, and read for the chosen one.
abstract class _PricedNotifier<T> extends CachedNotifier<T> {
  CachedResource<T> read(CatalogRepository repository, String currency);

  @override
  Future<CachedResource<T>> resource() async {
    final repository = ref.watch(catalogRepositoryProvider);
    try {
      // Another one only with another code, not each time the shop's settings are read again.
      return read(repository, await ref.watch(currencyProvider.selectAsync((currency) => currency.code)));
    } on ProviderException catch (error) {
      Error.throwWithStackTrace(error.exception, error.stackTrace);
    }
  }

  /// Without a currency there is nothing to read yet: the shop's settings are what failed or still loads.
  @override
  Future<Failure?> refresh() =>
      ref.read(currencyProvider).value == null ? ref.read(shopConfigProvider.notifier).refresh() : super.refresh();
}

/// The sections of the home page that the staff arrange.
final class HomeSectionsController extends _PricedNotifier<List<HomeSection>> {
  @override
  CachedResource<List<HomeSection>> read(CatalogRepository repository, String currency) =>
      repository.homeSections(currency: currency);
}

final homeSectionsProvider = AsyncNotifierProvider.autoDispose<HomeSectionsController, List<HomeSection>>(
  HomeSectionsController.new,
);

/// The categories and staff's choices of them; no choices while the shop's settings cannot be read.
Future<(List<CatalogCategory>, List<ChosenCategory>)> _watchCategories(Ref ref) async {
  final listed = ref.watch(catalogCategoriesProvider.future);
  final settings = ref.watch(shopConfigProvider.future);
  var chosen = const <ChosenCategory>[];
  try {
    chosen = (await settings).chosenCategories;
  } on Failure {
    // The automatic rows show.
  }
  return (await listed, chosen);
}

/// The rows of the home page's category card.
final topCategoriesProvider = FutureProvider.autoDispose<List<CategoryEntry>>((ref) async {
  final (listed, chosen) = await _watchCategories(ref);
  return topCategories(listed, chosen);
});

/// Every category for the menu of the app.
final categoriesChosenFirstProvider = FutureProvider.autoDispose<List<CategoryEntry>>((ref) async {
  final (listed, chosen) = await _watchCategories(ref);
  return categoriesChosenFirst(listed, chosen);
});

/// The catalog in numbers. It costs several reads, so a copy serves for ten minutes.
final class CatalogOverviewController extends _PricedNotifier<CatalogOverview> {
  @override
  Duration get maxAge => const Duration(minutes: 10);

  @override
  CachedResource<CatalogOverview> read(CatalogRepository repository, String currency) =>
      repository.overview(currency: currency);
}

final catalogOverviewProvider = AsyncNotifierProvider.autoDispose<CatalogOverviewController, CatalogOverview>(
  CatalogOverviewController.new,
);
