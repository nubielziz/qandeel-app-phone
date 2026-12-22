import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/session/account_family.dart';

part 'order_choices.freezed.dart';

/// What the picker of a new ticket needs of an order, of either family.
typedef RecentOrder = ({int id, String service, DateTime createdAt});

/// An order a new ticket can be about. [service] and [date] are null for one that is known by its id alone.
@freezed
abstract class OrderChoice with _$OrderChoice {
  const factory OrderChoice({
    required int id,

    /// The order's name: `SF-12` for a customer, `#12` for a merchant.
    required String number,
    required String? service,
    required DateTime? date,
  }) = _OrderChoice;
}

/// The choices of the picker: the [recent] orders, and before them the [named] one when it is not among them.
List<OrderChoice> orderChoices(AccountFamily family, List<RecentOrder> recent, int? named) {
  String number(int id) => family.isMerchant ? '#$id' : 'SF-$id';
  return [
    if (named != null && !recent.any((order) => order.id == named))
      OrderChoice(id: named, number: number(named), service: null, date: null),
    for (final (:id, :service, :createdAt) in recent)
      OrderChoice(id: id, number: number(id), service: service, date: createdAt),
  ];
}
