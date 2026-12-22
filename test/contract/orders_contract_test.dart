import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/orders/data/buyer_order_dto.dart';
import 'package:imei_hub/features/orders/data/merchant_order_dto.dart';

import '../support/contract.dart';

void main() {
  checkContract('GET', '/client/dashboard', (json) => object(OrderDashboardDto.fromJson)(json).toDomain());
  checkContract('GET', '/client/orders', (json) {
    return [for (final order in listOf(MerchantOrderDto.fromJson)(json)) order.toDomain()];
  });
  checkContract('GET', '/client/orders/{id}', (json) => object(MerchantOrderDetailDto.fromJson)(json).toDomain());
  checkContract('POST', '/client/orders', (json) {
    return [for (final order in listOf(MerchantOrderDto.fromJson)((json! as Json)['orders'])) order.toDomain()];
  });
  checkContract('GET', '/store/v1/me/orders', (json) {
    return [for (final order in listOf(RetailOrderDto.fromJson)(json)) order.toDomain()];
  });
  checkContract('GET', '/store/v1/orders/{token}', (json) => object(TrackedOrderDto.fromJson)(json).toDomain());
}
