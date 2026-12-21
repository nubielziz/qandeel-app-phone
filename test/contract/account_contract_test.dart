import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/account/data/api_key_dto.dart';
import 'package:imei_hub/features/account/data/data_request_dto.dart';
import 'package:imei_hub/features/account/data/telegram_dto.dart';
import 'package:imei_hub/features/account/data/two_factor_setup_dto.dart';

import '../support/contract.dart';

void main() {
  for (final path in ['/store/v1/me/2fa/setup', '/client/security/2fa/setup']) {
    checkContract('POST', path, (json) => object(TwoFactorSetupDto.fromJson)(json).toDomain());
  }

  checkContract('GET', '/client/telegram/link', (json) => object(TelegramStatusDto.fromJson)(json).toDomain());
  checkContract('POST', '/client/telegram/link', (json) => object(TelegramLinkDto.fromJson)(json).toDomain());

  checkContract(
    'GET',
    '/client/api-keys',
    (json) => [for (final row in listOf(ApiKeyDto.fromJson)(json)) row.toDomain()],
    // `clientId` is always the signed-in account. `createdByStaff` changes nothing: the team manages every key.
    ignored: {'clientId', 'createdByStaff'},
  );

  for (final path in ['/store/v1/me/data-export', '/store/v1/me/data-delete']) {
    // No route takes the number of a request.
    checkContract('POST', path, (json) => object(DataRequestDto.fromJson)(json).toDomain(), ignored: {'id'});
  }
}
