import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:meta/meta.dart';

/// An order a new ticket can be about.
@immutable
final class TicketOrder {
  const TicketOrder(this.id, this.label, {this.token});

  final int id;
  final String label;

  /// The tracking token of a customer's order: it recognises the order of a link, and is never shown.
  final String? token;

  /// How each family names its orders.
  static String numberOf(AccountFamily family, int id) => switch (family) {
    AccountFamily.client => '#$id',
    AccountFamily.store => 'SF-$id',
  };
}

/// The newest orders of the account, for the order box of a new ticket.
///
/// They are read here and not taken from the lists of the Orders tab, because those show what was last filtered there.
final class TicketOrdersController extends RefreshableNotifier<List<TicketOrder>> {
  static const _offered = 50;

  @override
  Read<List<TicketOrder>> source() {
    final family = ref.watchAccountScope().family;
    final orders = ref.watch(ordersRepositoryProvider);
    TicketOrder offer(int id, String service, DateTime createdAt, {String? token}) =>
        TicketOrder(id, '${TicketOrder.numberOf(family, id)} · $service · ${formatDate(createdAt)}', token: token);
    return (cancellation) async => switch (family) {
      AccountFamily.client => [
        for (final order in (await orders.merchantOrders(
          const MerchantOrderFilter(),
          start: 0,
          limit: _offered,
          cancellation: cancellation,
        )).items)
          offer(order.id, order.serviceName, order.createdAt),
      ],
      AccountFamily.store => [
        for (final order in (await orders.retailOrders(
          const {},
          start: 0,
          limit: _offered,
          cancellation: cancellation,
        )).items)
          offer(order.id, order.serviceName, order.createdAt, token: order.trackingToken),
      ],
    };
  }
}

final ticketOrdersProvider = NotifierProvider.autoDispose<TicketOrdersController, AsyncValue<List<TicketOrder>>>(
  TicketOrdersController.new,
);
