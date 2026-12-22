import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_chat.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';
import 'package:intl/intl.dart';

/// Who answers in a ticket. The API never names a person of the team.
const supportName = 'IMEI-HUB Support';

/// Where a ticket stands and the colour of its badge; null for a status of a newer API.
(String, Tone)? statusWords(TicketStatus status) => switch (status) {
  TicketStatus.newTicket => ('New', Tone.accent),
  TicketStatus.open => ('In progress', Tone.warning),
  TicketStatus.pending => ('Awaiting reply', Tone.quiet),
  TicketStatus.resolved => ('Resolved', Tone.success),
  TicketStatus.unknown => null,
};

/// What a ticket is about, as its form names it; null for a topic of a newer API.
String? topicWords(TicketCategory category) => switch (category) {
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

/// The live link in words; null until there was one.
String? linkWords(LinkStatus link) => switch (link) {
  LinkStatus.idle => null,
  LinkStatus.live => 'Connected',
  LinkStatus.lost => 'Reconnecting…',
};

/// "07:31" for the line under a message, in UTC like every time of the app. Its day stands above the messages.
String clockOf(DateTime moment) => DateFormat('HH:mm', 'en_US').format(moment.toUtc());

/// The line above the first message of a day.
String dayOf(DateTime moment, {required DateTime now}) {
  final day = formatDate(moment);
  return day == formatDate(now) ? 'Today' : day;
}

/// The sentence for a wrong field of a ticket. A message that is too long says how much fits: that of a new ticket is called
/// `message` by the API, that of a reply `body`.
String ticketFieldText(FieldFailure wrong) => switch (wrong) {
  FieldFailure(field: 'message' || 'body', code: 'too_long') =>
    'A message can have up to ${formatNumber(ticketMessageMax)} characters.',
  _ => fieldText(wrong),
};

/// Why the last message was not sent, by its first wrong part when the failure names one; null when nothing is in its way.
String? sendingProblem(TicketChat chat) => switch (chat.sendFailure) {
  null => null,
  ValidationFailure(:final fields) || ApiFailure(:final fields) when fields.isNotEmpty => switch (fields.first) {
    // Said only as long as it is true: the files finish by themselves.
    FieldFailure(code: 'uploads_running') when !chat.attachments.isUploading => null,
    final field => ticketFieldText(field),
  },
  final failure => failureText(failure),
};
