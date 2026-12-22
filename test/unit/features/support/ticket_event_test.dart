import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/features/support/data/ticket_event_parser.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_event.dart';

const _message = {
  'id': 41,
  'from': 'support',
  'body': 'Hello',
  'createdAt': '2026-11-15T10:00:00.000Z',
  'attachments': <Object>[],
};
const _time = '2026-11-15T10:00:00.000Z';

TicketEvent? _parse(String name, Object? data) => ticketEventOf(LiveStreamEvent(name: name, data: data));

TicketMessage _messageOf(Map<String, Object?> message) =>
    (_parse('ticket.message.created', {'number': 'T-1', 'message': message})! as TicketMessageCreated).message;

void main() {
  group('a new message', () {
    test('of a link ticket has no id and is known by its number', () {
      final event = _parse('ticket.message.created', {
        'ticketId': null,
        'number': 'T-1042',
        'message': _message,
        'live': true,
      });
      expect(event, isA<TicketMessageCreated>());
      expect((event!.number, event.ticketId), ('T-1042', null));
      final message = (event as TicketMessageCreated).message;
      expect((message.id, message.from, message.body), (41, MessageSender.support, 'Hello'));
      expect(message.createdAt, DateTime.utc(2026, 11, 15, 10));
    });

    test('of a portal ticket has its id', () {
      expect(_parse('ticket.message.created', {'ticketId': 7, 'number': 'T-7', 'message': _message})!.ticketId, 7);
    });

    test('without files has none, and a file that cannot be read is left out', () {
      expect(_messageOf({..._message}..remove('attachments')).attachments, isEmpty);
      final message = _messageOf({
        ..._message,
        'attachments': [
          {'id': 3, 'filename': 'a.pdf', 'mime': 'application/pdf', 'size': 10},
          {'id': 'x'},
          null,
          {'id': 4, 'filename': 'b.png'},
        ],
      });
      expect(message.attachments, const [
        TicketAttachment(id: 3, name: 'a.pdf', mimeType: 'application/pdf', size: 10),
        TicketAttachment(id: 4, name: 'b.png', mimeType: '', size: 0),
      ]);
    });

    test('may have an empty body', () {
      expect(_messageOf({..._message, 'body': ''}).body, '');
    });

    test('that cannot be read is dropped', () {
      for (final data in [
        'not an object',
        {'number': 'T-1'},
        {'number': '', 'message': _message},
        {'number': 'T-1', 'ticketId': '7', 'message': _message},
        {'number': 'T-1', 'ticketId': 0, 'message': _message},
        {
          'number': 'T-1',
          'message': {..._message, 'from': 'staff'},
        },
        {
          'number': 'T-1',
          'message': {..._message, 'id': 0},
        },
        {
          'number': 'T-1',
          'message': {..._message, 'createdAt': 'soon'},
        },
      ]) {
        expect(_parse('ticket.message.created', data), isNull, reason: '$data');
      }
    });
  });

  group('the state events', () {
    test('an update, whatever else it carries', () {
      final event =
          _parse('ticket.updated', {
                'ticketId': null,
                'number': 'T-9',
                'status': 'resolved',
                'updatedAt': _time,
                'resolvedAt': _time,
                'hasUnread': true,
                'canRate': true,
              })!
              as TicketUpdated;
      expect(
        (event.status, event.updatedAt, event.resolvedAt, event.hasUnread),
        (TicketStatus.resolved, DateTime.utc(2026, 11, 15, 10), DateTime.utc(2026, 11, 15, 10), true),
      );
    });

    test('an update with a status or a time the app does not know is dropped', () {
      expect(_parse('ticket.updated', {'number': 'T-9', 'status': 'closed', 'updatedAt': _time}), isNull);
      expect(_parse('ticket.updated', {'number': 'T-9', 'status': 'open'}), isNull);
      expect(
        _parse('ticket.updated', {'number': 'T-9', 'status': 'open', 'updatedAt': _time, 'resolvedAt': 5}),
        isNull,
      );
    });

    test('a read mark', () {
      final event =
          _parse('ticket.read', {'ticketId': 3, 'number': 'T-3', 'by': 'support', 'upToMessageId': 12, 'at': _time})!
              as TicketRead;
      expect((event.by, event.upToMessageId, event.ticketId), (MessageSender.support, 12, 3));
      expect(_parse('ticket.read', {'number': 'T-3', 'by': 'staff', 'upToMessageId': 12}), isNull);
      expect(_parse('ticket.read', {'number': 'T-3', 'by': 'you', 'upToMessageId': 0}), isNull);
    });

    test('any other event is not a ticket event', () {
      expect(_parse('ticket.typing', {'ticketId': 3, 'number': 'T-3'}), isNull);
      expect(_parse('notification.created', {'number': 'T-3'}), isNull);
    });
  });

  test('an event is about a ticket by id, and by number when one side has no id', () {
    TicketEvent event(int? id, String number) =>
        TicketRead(number: number, ticketId: id, by: MessageSender.you, upToMessageId: 1);
    expect(event(7, 'T-7').isAbout(id: 7, number: 'T-7'), isTrue);
    expect(event(8, 'T-8').isAbout(id: 7, number: 'T-7'), isFalse);
    expect(event(null, 'T-1042').isAbout(number: 'T-1042'), isTrue);
    expect(event(null, 'T-1043').isAbout(number: 'T-1042'), isFalse);
    expect(event(null, 'T-7').isAbout(id: 7, number: 'T-7'), isTrue);
    expect(event(7, 'T-7').isAbout(number: 'T-7'), isTrue);
  });
}
