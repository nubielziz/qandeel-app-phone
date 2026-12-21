import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/wallet/data/wallet_dto.dart';

import '../support/contract.dart';

void main() {
  checkContract('GET', '/store/v1/me/wallet', (json) => object(RetailWalletDto.fromJson)(json).toDomain());
  checkContract('GET', '/client/wallet', (json) => object(MerchantWalletDto.fromJson)(json).toDomain());
}
