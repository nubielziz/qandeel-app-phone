import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/domain/merchant_price_query.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The services and prices of the merchant's own catalog, 50 a page.
final class MerchantPriceListController extends PagedNotifier<MerchantService> {
  MerchantPriceListController(this.query);

  final MerchantPriceQuery query;

  @override
  int get pageSize => 50;

  @override
  ReadPage<MerchantService> source() {
    if (!ref.watchAccountScope().isMerchant) {
      throw const ApiFailure(status: 403, code: ApiCodes.rankNotAllowed);
    }
    ref.refreshOnLive({'price'}, () => unawaited(refresh()));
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

/// Downloads the merchant's prices as a CSV file.
final class PriceExportController extends ActionNotifier<DownloadedFile> {
  @override
  ActionState<DownloadedFile> build() {
    ref.watch(accountScopeOrNullProvider);
    return const ActionIdle();
  }

  /// The file holds the type and category the list shows; the route takes no search text and no order.
  Future<DownloadedFile?> export(MerchantPriceQuery query) =>
      perform(() => ref.read(catalogRepositoryProvider).exportPrices(query));
}

final priceExportProvider = NotifierProvider.autoDispose<PriceExportController, ActionState<DownloadedFile>>(
  PriceExportController.new,
);
