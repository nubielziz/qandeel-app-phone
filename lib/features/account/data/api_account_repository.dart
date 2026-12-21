import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/account/data/api_key_dto.dart';
import 'package:imei_hub/features/account/data/data_request_dto.dart';
import 'package:imei_hub/features/account/data/telegram_dto.dart';
import 'package:imei_hub/features/account/data/two_factor_setup_dto.dart';
import 'package:imei_hub/features/account/domain/account_repository.dart';
import 'package:imei_hub/features/account/domain/api_key.dart';
import 'package:imei_hub/features/account/domain/data_request.dart';
import 'package:imei_hub/features/account/domain/security.dart';
import 'package:imei_hub/features/account/domain/telegram.dart';

/// The families differ in where the password and two-step sign-in live; the other routes are one address for every account.
final class ApiAccountRepository implements AccountRepository {
  const ApiAccountRepository(this._api, this._family);

  static const _telegram = '/client/telegram/link';

  final ApiClient _api;
  final AccountFamily _family;

  String _path({required String store, required String client}) => _family.isMerchant ? client : store;

  @override
  Future<void> changePassword({required String current, required String next}) => _api.run(
    WriteMethod.post,
    _path(store: '/store/v1/me/password', client: '/client/security/password'),
    body: {'currentPassword': current, 'newPassword': next},
  );

  @override
  Future<TwoFactorSetup> setupTwoFactor() => _api.write(
    WriteMethod.post,
    _path(store: '/store/v1/me/2fa/setup', client: '/client/security/2fa/setup'),
    decode: (json) => object(TwoFactorSetupDto.fromJson)(json).toDomain(),
  );

  @override
  Future<void> enableTwoFactor(String code) => _api.run(
    WriteMethod.post,
    _path(store: '/store/v1/me/2fa/enable', client: '/client/security/2fa/enable'),
    body: {'code': code},
  );

  @override
  Future<void> disableTwoFactor(String code) => _api.run(
    WriteMethod.post,
    _path(store: '/store/v1/me/2fa/disable', client: '/client/security/2fa/disable'),
    body: {'code': code},
  );

  @override
  Future<TelegramStatus> telegramStatus({RequestCancellation? cancellation}) => _api.get(
    _telegram,
    decode: (json) => object(TelegramStatusDto.fromJson)(json).toDomain(),
    cancellation: cancellation,
  );

  @override
  Future<TelegramLink> createTelegramLink() async {
    final link = await _api.write(
      WriteMethod.post,
      _telegram,
      decode: (json) => object(TelegramLinkDto.fromJson)(json).toDomain(),
    );
    return link ?? (throw const InvalidResponseFailure(reason: 'url is not a Telegram link'));
  }

  @override
  Future<void> removeTelegramLink() => _api.run(WriteMethod.delete, _telegram);

  @override
  Future<Page<ApiKey>> apiKeys({required int start, required int limit, RequestCancellation? cancellation}) =>
      _api.list(
        '/client/api-keys',
        // No sort: the API's own order keeps the live keys before the revoked ones.
        query: listQuery(start: start, limit: limit),
        decodeItem: (json) => object(ApiKeyDto.fromJson)(json).toDomain(),
        cancellation: cancellation,
      );

  @override
  Future<DataRequest> requestDataExport() => _request('/store/v1/me/data-export');

  @override
  Future<DataRequest> requestErasure() => _request('/store/v1/me/data-delete');

  Future<DataRequest> _request(String path) =>
      _api.write(WriteMethod.post, path, decode: (json) => object(DataRequestDto.fromJson)(json).toDomain());
}
