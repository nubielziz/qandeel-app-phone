import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/app_link.dart';
import 'package:imei_hub/features/shop/data/shop_config_dto.dart';

import '../support/contract.dart';

void main() {
  const links = AppLinks('https://shop.example');
  checkContract('GET', '/store/v1/config', (json) => object(ShopConfigDto.fromJson)(json).toDomain(links));
}
