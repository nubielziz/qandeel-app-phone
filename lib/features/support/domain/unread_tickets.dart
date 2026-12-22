import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_event.dart';

/// How many of the most recently active tickets the unread dot looks at: the largest page of the list.
const unreadScan = 50;

/// The numbers of the tickets with a reply the person has not seen.
Set<String> unreadNumbers(Iterable<TicketRow> rows) => {
  for (final row in rows)
    if (row.hasUnread) row.number,
};

/// [unread] after a live event about one of the account's tickets.
Set<String> unreadAfter(Set<String> unread, TicketEvent event) {
  final isUnread = switch (event) {
    TicketUpdated(:final hasUnread) => hasUnread,
    TicketRead(by: MessageSender.you) => false,
    TicketRead() || TicketMessageCreated() => unread.contains(event.number),
  };
  if (isUnread == unread.contains(event.number)) return unread;
  return isUnread ? {...unread, event.number} : unread.difference({event.number});
}

/// Whether a list of tickets looks different after [event].
bool changesTicketList(TicketEvent event) => switch (event) {
  TicketMessageCreated() || TicketUpdated() => true,
  TicketRead(:final by) => by == MessageSender.you,
};
