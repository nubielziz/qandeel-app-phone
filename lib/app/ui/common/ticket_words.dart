import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';

/// Who answers in a ticket. The API never names a person of the team.
const supportName = 'IMEI-HUB Support';

/// Where a ticket stands and the colour of its badge; null for a status of a newer API.
(String, Tone)? ticketStatusWords(TicketStatus status) => switch (status) {
  TicketStatus.newTicket => ('New', Tone.accent),
  TicketStatus.open => ('In progress', Tone.warning),
  TicketStatus.pending => ('Awaiting reply', Tone.quiet),
  TicketStatus.resolved => ('Resolved', Tone.success),
  TicketStatus.unknown => null,
};

/// Where a ticket stands, as a badge; null for a status of a newer API.
StateBadge? ticketBadge(TicketStatus status) => switch (ticketStatusWords(status)) {
  (final words, final tone) => StateBadge(words, tone: tone),
  null => null,
};

/// What a ticket is about; null for a topic of a newer API, which no new ticket can have.
String? ticketTopicText(TicketCategory topic) => switch (topic) {
  TicketCategory.refund => 'Refund',
  TicketCategory.delay => 'Order delay',
  TicketCategory.failedUnlock => 'Failed unlock',
  TicketCategory.billing => 'Billing or payment',
  TicketCategory.wrongImei => 'Wrong IMEI entered',
  TicketCategory.howto => 'How do I…?',
  TicketCategory.presale => 'A question before I buy',
  TicketCategory.other => 'Something else',
  TicketCategory.unknown => null,
};

/// The sentence for a wrong field of a ticket. A text that is too long says how much fits: the message of a new ticket is called
/// `message` by the API, that of a reply `body`.
String ticketFieldText(FieldFailure wrong) => switch (wrong) {
  FieldFailure(field: 'message' || 'body', code: 'too_long') =>
    'A message can have up to ${formatNumber(ticketMessageMax)} characters.',
  // The box stops there, but it counts an emoji as one and the API as two or more.
  FieldFailure(field: 'subject', code: 'too_long') => 'A subject can have up to $ticketSubjectMax characters.',
  _ => fieldText(wrong),
};
