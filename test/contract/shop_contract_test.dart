import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/shop/data/shop_config_dto.dart';

import '../support/contract.dart';

void main() {
  checkContract('GET', '/store/v1/config', (json) => object(ShopConfigDto.fromJson)(json).toDomain());
}
