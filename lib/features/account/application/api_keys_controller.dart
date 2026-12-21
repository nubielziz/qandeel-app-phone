import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/features/account/application/account_providers.dart';
import 'package:imei_hub/features/account/domain/api_key.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The API keys of a merchant account, page by page. Any other account gets the refusal without a request.
final class ApiKeysController extends PagedNotifier<ApiKey> {
  @override
  ReadPage<ApiKey> source() {
    final family = ref.watchAccountScope().family;
    if (!ref.watch(accountProvider.select((account) => account?.canSeeApiKeys ?? false))) {
      throw const ApiFailure(status: 403, code: ApiCodes.rankNotAllowed);
    }
    final repository = ref.watch(accountRepositoryProvider(family));
    return (start, limit, cancellation) => repository.apiKeys(start: start, limit: limit, cancellation: cancellation);
  }

  @override
  Object idOf(ApiKey item) => item.id;
}

final apiKeysProvider = NotifierProvider.autoDispose<ApiKeysController, AsyncValue<PagedState<ApiKey>>>(
  ApiKeysController.new,
);
