import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:json_annotation/json_annotation.dart';

part 'ticket_dto.g.dart';

@JsonSerializable(createToJson: false)
final class TicketAttachmentDto {
  const TicketAttachmentDto({required this.id, required this.filename, required this.mime, required this.size});

  factory TicketAttachmentDto.fromJson(Json json) => _$TicketAttachmentDtoFromJson(json);

  final int id;
  final String filename;
  final String mime;
  final int size;

  TicketAttachment toDomain() => TicketAttachment(id: id, name: filename, mimeType: mime, size: size);
}

@JsonSerializable(createToJson: false)
final class TicketMessageDto {
  const TicketMessageDto({
    required this.id,
    required this.from,
    required this.body,
    required this.createdAt,
    this.attachments = const [],
  });

  factory TicketMessageDto.fromJson(Json json) => _$TicketMessageDtoFromJson(json);

  final int id;
  final String from;
  final String body;
  final String createdAt;
  final List<TicketAttachmentDto> attachments;

  TicketMessage toDomain() => TicketMessage(
    id: id,
    from: wireValue(MessageSender.values, from, MessageSender.unknown),
    body: body,
    createdAt: parseTime(createdAt),
    attachments: [for (final attachment in attachments) attachment.toDomain()],
  );
}

/// A ticket with its conversation: what reading one and opening one answer.
@JsonSerializable(createToJson: false)
final class TicketDto {
  const TicketDto({
    required this.number,
    required this.subject,
    required this.category,
    required this.status,
    required this.orderId,
    required this.createdAt,
    required this.updatedAt,
    required this.resolvedAt,
    required this.messages,
    this.seenByYou,
    this.seenBySupport,
    this.id,
    this.token,
  });

  factory TicketDto.fromJson(Json json) => _$TicketDtoFromJson(json);

  final String number;
  final String subject;
  final String category;
  final String status;
  @JsonKey(required: true)
  final int? orderId;
  final String createdAt;
  final String updatedAt;
  @JsonKey(required: true)
  final String? resolvedAt;
  final List<TicketMessageDto> messages;
  final int? seenByYou;
  final int? seenBySupport;

  /// Portal tickets only.
  final int? id;

  /// Only the answer to opening a ticket of the shop has it.
  final String? token;

  Ticket toDomain() => Ticket(
    number: number,
    subject: subject,
    category: wireValue(TicketCategory.values, category, TicketCategory.unknown),
    status: wireValue(TicketStatus.values, status, TicketStatus.unknown),
    orderId: orderId,
    createdAt: parseTime(createdAt),
    updatedAt: parseTime(updatedAt),
    resolvedAt: parseTimeOrNull(resolvedAt),
    messages: [for (final message in messages) message.toDomain()],
    seenByYou: seenByYou ?? 0,
    seenBySupport: seenBySupport ?? 0,
  );

  CreatedTicket toCreated() {
    // The whole answer is decoded, so that one that does not fit the contract is refused here too.
    final ticket = toDomain();
    return CreatedTicket(number: ticket.number, access: _accessOf(token, id));
  }
}

@JsonSerializable(createToJson: false)
final class TicketRowDto {
  const TicketRowDto({
    required this.number,
    required this.subject,
    required this.category,
    required this.status,
    required this.orderId,
    required this.createdAt,
    required this.updatedAt,
    required this.lastMessageAt,
    required this.lastMessageFrom,
    required this.hasUnread,
    this.token,
    this.id,
  });

  factory TicketRowDto.fromJson(Json json) => _$TicketRowDtoFromJson(json);

  final String number;
  final String subject;
  final String category;
  final String status;
  @JsonKey(required: true)
  final int? orderId;
  final String createdAt;
  final String updatedAt;
  @JsonKey(required: true)
  final String? lastMessageAt;
  @JsonKey(required: true)
  final String? lastMessageFrom;
  final bool hasUnread;

  /// Shop rows open by it.
  final String? token;

  /// Portal rows open by it.
  final int? id;

  TicketRow toDomain() => TicketRow(
    access: _accessOf(token, id) ?? (throw const FormatException('A ticket row without a token or an id')),
    number: number,
    subject: subject,
    category: wireValue(TicketCategory.values, category, TicketCategory.unknown),
    status: wireValue(TicketStatus.values, status, TicketStatus.unknown),
    orderId: orderId,
    createdAt: parseTime(createdAt),
    updatedAt: parseTime(updatedAt),
    lastMessageAt: parseTimeOrNull(lastMessageAt),
    lastMessageFrom: wireValueOrNull(MessageSender.values, lastMessageFrom, MessageSender.unknown),
    hasUnread: hasUnread,
  );
}

TicketAccess? _accessOf(String? token, int? id) {
  if (token != null && token.isNotEmpty) return TicketByToken(token);
  return id == null ? null : TicketById(id);
}
