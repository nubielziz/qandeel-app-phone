import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/wallet/data/payment_method_dto.dart';
import 'package:imei_hub/features/wallet/data/statement_dto.dart';
import 'package:imei_hub/features/wallet/data/wallet_dto.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/statement.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:imei_hub/features/wallet/domain/wallet_repository.dart';

final class ApiWalletRepository implements WalletRepository {
  const ApiWalletRepository(this._api);

  final ApiClient _api;

  @override
  Future<Wallet> wallet(AccountFamily family, {RequestCancellation? cancellation}) => switch (family) {
    AccountFamily.store => _api.get(
      '/store/v1/me/wallet',
      decode: (json) => object(RetailWalletDto.fromJson)(json).toDomain(),
      cancellation: cancellation,
    ),
    AccountFamily.client => _api.get(
      '/client/wallet',
      decode: (json) => object(MerchantWalletDto.fromJson)(json).toDomain(),
      cancellation: cancellation,
    ),
  };

  @override
  Future<Page<StatementLine>> statement(
    AccountFamily family, {
    required int start,
    required int limit,
    required StatementRange range,
    RequestCancellation? cancellation,
  }) {
    final query = listQuery(start: start, limit: limit, filters: range.filters);
    return switch (family) {
      AccountFamily.store => _api.list(
        '/store/v1/me/wallet/statement',
        decodeItem: (json) => object(RetailStatementLineDto.fromJson)(json).toDomain(),
        query: query,
        cancellation: cancellation,
      ),
      AccountFamily.client => _api.list(
        '/client/wallet/statement',
        decodeItem: (json) => object(MerchantStatementLineDto.fromJson)(json).toDomain(),
        query: query,
        cancellation: cancellation,
      ),
    };
  }

  @override
  Future<DownloadedFile> statementCsv() =>
      _api.download('/client/wallet/statement', fallbackName: 'statement.csv', query: const {'format': 'csv'});

  @override
  Future<List<PaymentMethod>> paymentMethods(AccountFamily family, {RequestCancellation? cancellation}) async {
    final page = await _api.list(
      switch (family) {
        AccountFamily.store => '/store/v1/me/wallet/top-up-methods',
        AccountFamily.client => '/client/payment-methods',
      },
      decodeItem: (json) => object(PaymentMethodDto.fromJson)(json).toDomain(),
      cancellation: cancellation,
    );
    return page.items;
  }
}
