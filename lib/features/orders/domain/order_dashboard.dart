import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

part 'order_dashboard.freezed.dart';

/// The front page of a merchant account.
@freezed
abstract class OrderDashboard with _$OrderDashboard {
  const factory OrderDashboard({
    required MerchantWallet wallet,
    required OrderCounts counts,
    required int openOrders,
    required List<MerchantOrder> latestOrders,
  }) = _OrderDashboard;
}

/// How many orders stand at each status.
@freezed
abstract class OrderCounts with _$OrderCounts {
  const OrderCounts._();

  const factory OrderCounts({
    required int pending,
    required int processing,
    required int completed,
    required int rejected,
  }) = _OrderCounts;

  int get total => pending + processing + completed + rejected;
}
