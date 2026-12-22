import 'package:imei_hub/features/catalog/data/merchant_service_dto.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/orders/data/merchant_order_dto.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';

import '../../../support/contract.dart';

const imei = '490154203237518';
const otherImei = '490154203237526';

/// A row of the merchant's orders: the contract's example, open, changed by [changes].
Map<String, Object?> orderRow({int id = 7, String status = 'processing', Map<String, Object?> changes = const {}}) => {
  ...(contractRoute('GET', '/client/orders').example! as List<dynamic>).first as Map<String, dynamic>,
  'id': id,
  'status': status,
  'imei': imei,
  'completedAt': null,
  'cancelBlocked': null,
  'verifyBlocked': null,
  ...changes,
};

/// The answer of one order.
Map<String, Object?> orderAnswer({int id = 7, String status = 'processing', Map<String, Object?> changes = const {}}) =>
    {
      ...orderRow(id: id, status: status, changes: changes),
      'answers': [
        {'key': 'imei', 'label': 'IMEI', 'value': imei},
      ],
      'events': [
        {'id': 1, 'type': 'created', 'message': 'Order received', 'createdAt': '2026-11-07T12:00:00.000Z'},
      ],
    };

MerchantOrder order(Map<String, Object?> changes) => MerchantOrderDto.fromJson(orderRow(changes: changes)).toDomain();

Map<String, Object?> field(
  String key, {
  String type = 'text',
  bool required = true,
  bool main = false,
  List<String> options = const [],
}) => {
  'key': key,
  'label': 'Label of $key',
  'fieldType': type,
  'required': required,
  'options': options,
  'regex': '',
  'isMainInput': main,
};

final imeiField = field('imei', type: 'imei', main: true);

/// The answer of a service of the merchant's catalog: one per order with an IMEI, unless told otherwise.
Map<String, Object?> serviceAnswer({
  String type = 'imei',
  String price = '3.2000',
  int min = 1,
  int max = 1,
  List<int> packs = const [],
  List<Map<String, Object?>>? fields,
}) => {
  ...contractRoute('GET', '/client/services/{id}').example! as Map<String, dynamic>,
  'id': 42,
  'type': type,
  'price': price,
  'minQty': min,
  'maxQty': max,
  'qtyOptions': packs,
  'fields': fields ?? [imeiField],
};

MerchantServiceDetail service({
  String type = 'imei',
  int min = 1,
  int max = 1,
  List<int> packs = const [],
  List<Map<String, Object?>>? fields,
}) =>
    MerchantServiceDetailDto.fromJson(serviceAnswer(type: type, min: min, max: max, packs: packs, fields: fields))
        .toDomain();

Map<String, Object?> merchantWallet(String available) => {
  'balance': available,
  'reserved': '0.0000',
  'creditLimit': '0.0000',
  'available': available,
};
