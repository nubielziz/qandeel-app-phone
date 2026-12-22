import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';

part 'ticket.freezed.dart';

/// Where a ticket stands. `pending` means the team waits for the person; a `resolved` ticket takes no more messages.
enum TicketStatus implements WireEnum {
  newTicket('new'),
  open('open'),
  pending('pending'),
  resolved('resolved'),
  unknown('');

  const TicketStatus(this.wire);

  @override
  final String wire;
}

/// What a ticket is about.
enum TicketCategory implements WireEnum {
  refund('refund'),
  delay('delay'),
  failedUnlock('failed_unlock'),
  billing('billing'),
  wrongImei('wrong_imei'),
  howto('howto'),
  presale('presale'),
  other('other'),
  unknown('');

  const TicketCategory(this.wire);

  @override
  final String wire;
}

/// Who wrote a message: `you` is the person who opened the ticket, `support` is the team.
enum MessageSender implements WireEnum {
  you('you'),
  support('support'),
  unknown('');

  const MessageSender(this.wire);

  @override
  final String wire;
}

/// One file of a message.
@freezed
sealed class TicketAttachment with _$TicketAttachment {
  const factory TicketAttachment({required int id, required String name, required String mimeType, required int size}) =
      _TicketAttachment;
}

/// One message of a conversation; [body] is empty when the message is files only.
@freezed
sealed class TicketMessage with _$TicketMessage {
  const factory TicketMessage({
    required int id,
    required MessageSender from,
    required String body,
    required DateTime createdAt,
    @Default(<TicketAttachment>[]) List<TicketAttachment> attachments,
  }) = _TicketMessage;
}

/// A ticket with its conversation, as one read of the API gives it.
@freezed
sealed class Ticket with _$Ticket {
  const factory Ticket({
    /// The number to quote, like `T-1042`.
    required String number,
    required String subject,
    required TicketCategory category,
    required TicketStatus status,
    required int? orderId,
    required DateTime createdAt,
    required DateTime updatedAt,
    required DateTime? resolvedAt,
    required List<TicketMessage> messages,

    /// The newest message of support the person has seen; 0 when none.
    @Default(0) int seenByYou,

    /// The newest message of the person that support has seen; 0 when none.
    @Default(0) int seenBySupport,
  }) = _Ticket;
}

/// A ticket in the list of an account.
@freezed
sealed class TicketRow with _$TicketRow {
  const TicketRow._();

  const factory TicketRow({
    required TicketAccess access,
    required String number,
    required String subject,
    required TicketCategory category,
    required TicketStatus status,
    required int? orderId,
    required DateTime createdAt,
    required DateTime updatedAt,
    required DateTime? lastMessageAt,
    required MessageSender? lastMessageFrom,

    /// Support wrote something the person has not seen.
    required bool hasUnread,
  }) = _TicketRow;

  /// The time the list shows for the ticket.
  DateTime get activityAt => lastMessageAt ?? updatedAt;
}

/// A ticket that was just opened. [access] is null when the answer holds nothing to open it with: the person then has the
/// link of the email.
@freezed
sealed class CreatedTicket with _$CreatedTicket {
  const factory CreatedTicket({required String number, required TicketAccess? access}) = _CreatedTicket;
}
