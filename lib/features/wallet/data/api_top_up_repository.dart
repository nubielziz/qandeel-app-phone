import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/features/wallet/data/top_up_dto.dart';
import 'package:imei_hub/features/wallet/domain/top_up.dart';
import 'package:imei_hub/features/wallet/domain/top_up_repository.dart';

TopUp _decode(Object? json) => object(TopUpDto.fromJson)(json).toDomain();

final class ApiTopUpRepository implements TopUpRepository {
  const ApiTopUpRepository(this._api);

  final ApiClient _api;

  @override
  Future<Page<TopUp>> topUps({required int start, required int limit, RequestCancellation? cancellation}) => _api.list(
    '/store/v1/me/wallet/top-ups',
    decodeItem: _decode,
    query: listQuery(start: start, limit: limit),
    cancellation: cancellation,
  );

  @override
  Future<TopUp> topUp(int id, {RequestCancellation? cancellation}) =>
      _api.get('/store/v1/me/wallet/top-ups/${segment(id)}', decode: _decode, cancellation: cancellation);

  @override
  Future<TopUp> create({required Money amount, required int methodId, required String idempotencyKey}) => _api.write(
    WriteMethod.post,
    '/store/v1/me/wallet/top-ups',
    decode: _decode,
    body: {'amount': amount.amount, 'gatewayId': methodId},
    options: WriteOptions(idempotencyKey: idempotencyKey),
  );

  @override
  Future<TopUp> sendReceipt(int id, {required int fileId, required String reference, required String idempotencyKey}) =>
      _api.write(
        WriteMethod.post,
        '/store/v1/me/wallet/top-ups/${segment(id)}/receipt',
        decode: _decode,
        body: {'fileId': fileId, if (reference.isNotEmpty) 'reference': reference},
        options: WriteOptions(idempotencyKey: idempotencyKey),
      );

  @override
  Future<TopUp> cancel(int id, {required String idempotencyKey}) => _api.write(
    WriteMethod.post,
    '/store/v1/me/wallet/top-ups/${segment(id)}/cancel',
    decode: _decode,
    options: WriteOptions(idempotencyKey: idempotencyKey),
  );
}
