import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';
import 'package:imei_hub/features/support/domain/conversation.dart';
import 'package:imei_hub/features/support/domain/reply_box.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';

part 'ticket_chat.freezed.dart';

/// Whether an open ticket is updated live: `idle` until it was live once, `lost` while a live link is down.
enum LinkStatus {
  idle,
  live,
  lost;

  LinkStatus after({required bool isLive}) {
    if (isLive) return live;
    return this == idle ? idle : lost;
  }
}

/// The order a ticket is about, as its account names it; [page] is null where the account has no page for it.
typedef TicketOrder = ({String reference, AppDestination? page});

/// A merchant's order is `#12` and has a page; a customer's is `SF-12`.
TicketOrder? ticketOrder(TicketAccess access, int? orderId) {
  if (orderId == null) return null;
  return switch (access) {
    TicketById() => (reference: '#$orderId', page: AppDestination.order('$orderId')),
    TicketByToken() => (reference: 'SF-$orderId', page: null),
  };
}

/// Everything an open conversation shows.
@freezed
sealed class TicketChat with _$TicketChat {
  const factory TicketChat({
    /// The newest read of the ticket: its number, subject, topic and first date. What changes while it is open is in
    /// [conversation].
    required Ticket ticket,
    required Conversation conversation,
    required ReplyBox reply,
    required LinkStatus link,
    required TicketOrder? order,

    /// Where "open a new ticket" of a closed ticket leads.
    required AppDestination newTicket,
    @Default(Attachments()) Attachments attachments,
    @Default(false) bool sending,

    /// Why the last message was not sent.
    Failure? sendFailure,
  }) = _TicketChat;
}

/// How an open conversation stands.
@immutable
sealed class ConversationState {
  const ConversationState();
}

final class ConversationLoading extends ConversationState {
  const ConversationLoading();
}

final class ConversationReady extends ConversationState {
  const ConversationReady(this.chat);

  final TicketChat chat;
}

/// The ticket could not be read; `refresh()` tries again. A portal ticket without a session says 401 and is read by itself
/// once a merchant signs in; for a customer it says `RANK_NOT_ALLOWED`.
final class ConversationFailed extends ConversationState {
  const ConversationFailed(this.failure);

  final Failure failure;
}

/// There is no such ticket: its link has ended (180 days after the ticket was resolved) or never worked, or the merchant has
/// no ticket with this id.
final class ConversationEnded extends ConversationState {
  const ConversationEnded();
}

/// Somebody signed in or out while a link ticket was open: nothing of the conversation is kept.
final class ConversationClosed extends ConversationState {
  const ConversationClosed();
}
