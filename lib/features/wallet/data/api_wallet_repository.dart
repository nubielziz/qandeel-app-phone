import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/wallet/data/wallet_dto.dart';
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
}
