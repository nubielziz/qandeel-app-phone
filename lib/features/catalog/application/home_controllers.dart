import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/domain/home.dart';
import 'package:imei_hub/features/catalog/domain/overview.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

/// The banners of the home page's slider.
final class HomeBannersController extends CachedNotifier<List<HomePicture>> {
  @override
  CachedResource<List<HomePicture>> resource() => ref.watch(catalogRepositoryProvider).banners();
}

final homeBannersProvider = AsyncNotifierProvider.autoDispose<HomeBannersController, List<HomePicture>>(
  HomeBannersController.new,
);

/// A public answer with prices in it: kept by currency, and read for the chosen one.
abstract class _PricedNotifier<T> extends CachedNotifier<T> {
  String? _currency;

  CachedResource<T> resourceIn(String currency);

  @override
  CachedResource<T> resource() => resourceIn(_currency!);

  @override
  Future<T> build() async {
    _currency = null;
    _currency = (await ref.watch(currencyProvider.future)).code;
    return super.build();
  }

  /// Without a currency there is nothing to read yet: the shop's settings are what failed or still loads.
  @override
  Future<Failure?> refresh() => _currency == null ? ref.read(shopConfigProvider.notifier).refresh() : super.refresh();
}

/// The sections of the home page that the staff arrange.
final class HomeSectionsController extends _PricedNotifier<List<HomeSection>> {
  @override
  CachedResource<List<HomeSection>> resourceIn(String currency) =>
      ref.watch(catalogRepositoryProvider).homeSections(currency: currency);
}

final homeSectionsProvider = AsyncNotifierProvider.autoDispose<HomeSectionsController, List<HomeSection>>(
  HomeSectionsController.new,
);

/// The catalog in numbers. It costs several reads, so a copy serves for ten minutes.
final class CatalogOverviewController extends _PricedNotifier<CatalogOverview> {
  @override
  Duration get maxAge => const Duration(minutes: 10);

  @override
  CachedResource<CatalogOverview> resourceIn(String currency) =>
      ref.watch(catalogRepositoryProvider).overview(currency: currency);
}

final catalogOverviewProvider = AsyncNotifierProvider.autoDispose<CatalogOverviewController, CatalogOverview>(
  CatalogOverviewController.new,
);
