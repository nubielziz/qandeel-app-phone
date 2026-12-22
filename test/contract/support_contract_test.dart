import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/support/data/ticket_dto.dart';

import '../support/contract.dart';

/// The conversation says "Seen" without a time.
const _ticket = {'seenBySupportAt'};

/// The app has no use for the hash and the time of a file it just sent.
const _stored = {'sha256', 'createdAt'};

void main() {
  for (final path in ['/store/v1/me/tickets', '/client/tickets']) {
    checkContract('GET', path, (json) => [for (final row in listOf(TicketRowDto.fromJson)(json)) row.toDomain()]);
  }
  for (final path in ['/store/v1/tickets/{token}', '/client/tickets/{id}']) {
    checkContract('GET', path, (json) => object(TicketDto.fromJson)(json).toDomain(), ignored: _ticket);
  }
  for (final path in ['/store/v1/tickets', '/store/v1/me/tickets', '/client/tickets']) {
    checkContract('POST', path, (json) => object(TicketDto.fromJson)(json).toCreated(), ignored: _ticket);
  }
  for (final path in ['/store/v1/tickets/{token}/messages', '/client/tickets/{id}/messages']) {
    checkContract('POST', path, (json) => object(TicketMessageDto.fromJson)(json).toDomain());
  }
  checkContract(
    'POST',
    '/store/v1/tickets/{token}/files',
    (json) => object(TicketAttachmentDto.fromJson)(json).toDomain(),
    ignored: _stored,
  );
}
