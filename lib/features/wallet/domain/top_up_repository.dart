import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/features/wallet/domain/top_up.dart';

/// The top-ups of a retail account.
abstract interface class TopUpRepository {
  /// Newest first.
  Future<Page<TopUp>> topUps({required int start, required int limit, RequestCancellation? cancellation});

  Future<TopUp> topUp(int id, {RequestCancellation? cancellation});

  Future<TopUp> create({required Money amount, required int methodId, required String idempotencyKey});

  /// An empty [reference] is not sent.
  Future<TopUp> sendReceipt(int id, {required int fileId, required String reference, required String idempotencyKey});

  Future<TopUp> cancel(int id, {required String idempotencyKey});
}
