import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:meta/meta.dart';

/// What a live stream says about one ticket. It never names a token: a ticket is known by [number] and, for a merchant, by
/// [ticketId].
@immutable
sealed class TicketEvent {
  const TicketEvent({required this.number, this.ticketId});

  final String number;
  final int? ticketId;

  /// Whether this is about the ticket with that [id] or [number]. Ids decide when both sides have one.
  bool isAbout({int? id, String? number}) => id != null && ticketId != null ? ticketId == id : this.number == number;
}

/// A message was written.
final class TicketMessageCreated extends TicketEvent {
  const TicketMessageCreated({required super.number, required this.message, super.ticketId});

  final TicketMessage message;
}

/// The status or the dates changed.
final class TicketUpdated extends TicketEvent {
  const TicketUpdated({
    required super.number,
    required this.status,
    required this.updatedAt,
    required this.resolvedAt,
    required this.hasUnread,
    super.ticketId,
  });

  final TicketStatus status;
  final DateTime updatedAt;
  final DateTime? resolvedAt;
  final bool hasUnread;
}

/// One side has seen the other side's messages up to [upToMessageId].
final class TicketRead extends TicketEvent {
  const TicketRead({required super.number, required this.by, required this.upToMessageId, super.ticketId});

  final MessageSender by;
  final int upToMessageId;
}
