import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_category.dart';
import 'package:imei_hub/features/catalog/domain/merchant_price_query.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/session/application/account_action.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The services and prices of the merchant's own catalog, 50 a page.
final class MerchantPriceListController extends PagedNotifier<MerchantService> {
  MerchantPriceListController(this.query);

  final MerchantPriceQuery query;

  @override
  int get pageSize => 50;

  @override
  ReadPage<MerchantService> source() {
    ref.watchFamily(AccountFamily.client);
    ref.refreshOnLive({'price'}, () => unawaited(reread()));
    final repository = ref.watch(catalogRepositoryProvider);
    return (start, limit, cancellation) =>
        repository.merchantServices(query, start: start, limit: limit, cancellation: cancellation);
  }

  @override
  Object idOf(MerchantService item) => item.id;
}

final merchantPriceListProvider = NotifierProvider.autoDispose
    .family<MerchantPriceListController, AsyncValue<PagedState<MerchantService>>, MerchantPriceQuery>(
      MerchantPriceListController.new,
    );

/// The categories the merchant's own price list can be narrowed to.
final class MerchantCategoriesController extends RefreshableNotifier<List<CatalogCategory>> {
  @override
  Read<List<CatalogCategory>> source() {
    ref.watchFamily(AccountFamily.client);
    final repository = ref.watch(catalogRepositoryProvider);
    return (cancellation) => repository.merchantCategories(cancellation: cancellation);
  }
}

final merchantCategoriesProvider =
    NotifierProvider.autoDispose<MerchantCategoriesController, AsyncValue<List<CatalogCategory>>>(
      MerchantCategoriesController.new,
    );

/// Downloads the merchant's prices as a CSV file.
final class PriceExportController extends AccountActionNotifier<DownloadedFile> {
  /// The file holds the type and category the list shows; the route takes no search text and no order.
  Future<DownloadedFile?> export(MerchantPriceQuery query) => perform(() {
    ref.requireFamily(AccountFamily.client);
    return ref.read(catalogRepositoryProvider).exportPrices(query);
  });
}

final priceExportProvider = NotifierProvider.autoDispose<PriceExportController, ActionState<DownloadedFile>>(
  PriceExportController.new,
);
