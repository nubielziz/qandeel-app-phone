import 'dart:math';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';

part 'conversation.freezed.dart';

/// The messages and state of an open ticket. Messages are kept in the order of their id, each once, whatever order they
/// arrive in; status and dates are never replaced by older ones, and the "seen" marks only move forward.
@freezed
sealed class Conversation with _$Conversation {
  const Conversation._();

  const factory Conversation({
    /// Oldest first.
    required List<TicketMessage> messages,
    required TicketStatus status,
    required DateTime updatedAt,
    required DateTime? resolvedAt,

    /// The newest message of support the person has seen; 0 when none.
    @Default(0) int seenByYou,

    /// The newest message of the person that support has seen; 0 when none.
    @Default(0) int seenBySupport,
  }) = _Conversation;

  /// The conversation as a first read gives it.
  factory Conversation.of(Ticket ticket) {
    var conversation = Conversation(
      messages: const [],
      status: ticket.status,
      updatedAt: ticket.updatedAt,
      resolvedAt: ticket.resolvedAt,
      seenByYou: ticket.seenByYou,
      seenBySupport: ticket.seenBySupport,
    );
    for (final message in ticket.messages) {
      conversation = conversation.withMessage(message);
    }
    return conversation;
  }

  /// With [message] in its place; unchanged when its id is already there.
  Conversation withMessage(TicketMessage message) {
    if (messages.any((known) => known.id == message.id)) return this;
    final after = messages.lastIndexWhere((known) => known.id < message.id) + 1;
    return copyWith(messages: [...messages.take(after), message, ...messages.skip(after)]);
  }

  /// With the person's own new message, from the answer to its sending: a ticket that waited for them is open again.
  Conversation sent(TicketMessage message) => withMessage(message).copyWith(
    status: status == TicketStatus.pending ? TicketStatus.open : status,
    updatedAt: message.createdAt.isBefore(updatedAt) ? updatedAt : message.createdAt,
  );

  /// After the API refused a message or a file because the ticket is resolved.
  Conversation closed() => copyWith(status: TicketStatus.resolved);

  /// With the status and dates of an event, unless they are older than what is known.
  Conversation updated({required TicketStatus status, required DateTime updatedAt, required DateTime? resolvedAt}) =>
      updatedAt.isBefore(this.updatedAt)
      ? this
      : copyWith(status: status, updatedAt: updatedAt, resolvedAt: resolvedAt);

  /// With one side's mark moved forward to [upToMessageId].
  Conversation read(MessageSender by, int upToMessageId) => switch (by) {
    MessageSender.you => copyWith(seenByYou: max(seenByYou, upToMessageId)),
    MessageSender.support => copyWith(seenBySupport: max(seenBySupport, upToMessageId)),
    MessageSender.unknown => this,
  };

  /// Merges a new read of the ticket: messages are added, never removed.
  Conversation snapshot(Ticket ticket) {
    var conversation = updated(
      status: ticket.status,
      updatedAt: ticket.updatedAt,
      resolvedAt: ticket.resolvedAt,
    ).read(MessageSender.you, ticket.seenByYou).read(MessageSender.support, ticket.seenBySupport);
    for (final message in ticket.messages) {
      conversation = conversation.withMessage(message);
    }
    return conversation;
  }

  /// What stands under the person's last message, and only there; null before they wrote one.
  ({int messageId, bool seen})? get receipt {
    final last = _lastFrom(MessageSender.you);
    return last == 0 ? null : (messageId: last, seen: seenBySupport >= last);
  }

  /// The message to mark read up to, or null. Only while the app is [active] and the end of the conversation is [onScreen],
  /// and only for a message of support that is newer than what was seen and than [markedUpTo], the last one asked for.
  int? nextReadMark({required int markedUpTo, required bool active, required bool onScreen}) {
    if (!active || !onScreen) return null;
    final last = _lastFrom(MessageSender.support);
    return last > max(seenByYou, markedUpTo) ? last : null;
  }

  int _lastFrom(MessageSender sender) =>
      messages.lastWhere((message) => message.from == sender, orElse: () => _noMessage).id;

  static final _noMessage = TicketMessage(id: 0, from: MessageSender.unknown, body: '', createdAt: DateTime.utc(0));
}
