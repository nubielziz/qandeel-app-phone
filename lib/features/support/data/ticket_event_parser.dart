import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_event.dart';

/// The ticket event a stream sent, or null for another event and for one that cannot be read.
TicketEvent? ticketEventOf(LiveStreamEvent event) {
  final data = event.data;
  if (data is! Json) return null;
  final number = data['number'];
  final ticketId = data['ticketId'];
  if (number is! String || number.isEmpty) return null;
  if (ticketId != null && !_isId(ticketId)) return null;
  final id = ticketId as int?;

  switch (event.name) {
    case 'ticket.message.created':
      final message = _messageOf(data['message']);
      return message == null ? null : TicketMessageCreated(number: number, ticketId: id, message: message);
    case 'ticket.updated':
      final status = _known(TicketStatus.values, data['status'], TicketStatus.unknown);
      final updatedAt = _timeOf(data['updatedAt']);
      final resolvedAt = data['resolvedAt'];
      if (status == null || updatedAt == null || (resolvedAt != null && _timeOf(resolvedAt) == null)) return null;
      return TicketUpdated(
        number: number,
        ticketId: id,
        status: status,
        updatedAt: updatedAt,
        resolvedAt: _timeOf(resolvedAt),
        hasUnread: data['hasUnread'] == true,
      );
    case 'ticket.read':
      final by = _known(MessageSender.values, data['by'], MessageSender.unknown);
      final upTo = data['upToMessageId'];
      if (by == null || !_isId(upTo)) return null;
      return TicketRead(number: number, ticketId: id, by: by, upToMessageId: upTo as int);
    default:
      return null;
  }
}

/// A message of an event; a file of it that cannot be read is left out.
TicketMessage? _messageOf(Object? json) {
  if (json is! Json) return null;
  final id = json['id'];
  final from = _known(MessageSender.values, json['from'], MessageSender.unknown);
  final body = json['body'];
  final createdAt = _timeOf(json['createdAt']);
  if (!_isId(id) || from == null || body is! String || createdAt == null) return null;
  return TicketMessage(
    id: id as int,
    from: from,
    body: body,
    createdAt: createdAt,
    attachments: [
      if (json['attachments'] case final List<Object?> files)
        for (final file in files) ?_attachmentOf(file),
    ],
  );
}

TicketAttachment? _attachmentOf(Object? json) {
  if (json is! Json) return null;
  final id = json['id'];
  final name = json['filename'];
  if (!_isId(id) || name is! String) return null;
  final mime = json['mime'];
  final size = json['size'];
  return TicketAttachment(
    id: id as int,
    name: name,
    mimeType: mime is String ? mime : '',
    size: size is int ? size : 0,
  );
}

bool _isId(Object? value) => value is int && value > 0;

DateTime? _timeOf(Object? value) => value is String ? DateTime.tryParse(value)?.toUtc() : null;

T? _known<T extends WireEnum>(List<T> values, Object? word, T unknown) {
  if (word is! String) return null;
  final value = wireValue(values, word, unknown);
  return value == unknown ? null : value;
}
