import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';

/// Where "Open a new ticket" leads from a closed ticket. The public form takes no order number, so a visitor gets it
/// without one.
AppDestination newTicketDestination({required bool signedIn, required int? orderId}) {
  if (!signedIn) return const AppDestination.support();
  return AppDestination.newTicket(order: orderId != null && orderId > 0 ? orderId : null);
}

/// Where a ticket that was just opened is read: a retail account by its link [token], a merchant by its [id].
/// Null when the answer holds nothing to open.
AppDestination? createdTicketDestination(AccountFamily family, {required String? token, required int? id}) =>
    switch (family) {
      AccountFamily.store => token == null || token.isEmpty ? null : AppDestination.guestTicket(token),
      AccountFamily.client => id == null || id <= 0 ? null : AppDestination.ticket(id),
    };
