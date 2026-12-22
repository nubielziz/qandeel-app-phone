import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/session/account_family.dart';

part 'order_choices.freezed.dart';

/// An order a new ticket can be about. [service] and [date] are null for one that is known by its id alone.
@freezed
abstract class OrderChoice with _$OrderChoice {
  const factory OrderChoice({
    required int id,

    /// The order's name: `SF-12` for a customer, `#12` for a merchant.
    required String number,
    String? service,
    DateTime? date,
  }) = _OrderChoice;

  /// The order [id] of an account of this [family].
  factory OrderChoice.of(AccountFamily family, int id, {String? service, DateTime? date}) =>
      OrderChoice(id: id, number: family.isMerchant ? '#$id' : 'SF-$id', service: service, date: date);
}

/// What the order box of a new ticket has: the orders to choose from, and the id of the one the form was opened for.
typedef TicketOrders = ({List<OrderChoice> offered, int? asked});

/// The [newest] orders and the one the form was opened for, which stands first when it is not among them.
TicketOrders ticketOrders(List<OrderChoice> newest, {required OrderChoice? asked}) =>
    (offered: [if (asked != null && newest.every((order) => order.id != asked.id)) asked, ...newest], asked: asked?.id);
