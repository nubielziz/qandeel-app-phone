import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/storage/access_tokens.dart';
import 'package:imei_hub/core/storage/secure_store.dart';
import 'package:imei_hub/features/support/domain/support_repository.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

const token = 'ticket-token-0123456789';

const ready = 'event: ready\ndata: {"resumed":false}\n\n';
const heartbeat = 'event: hb\ndata: 1\n\n';

String frame(String name, Map<String, Object?> data) => 'event: $name\ndata: ${jsonEncode(data)}\n\n';

/// A time of the day of the tickets here, [minute] minutes after ten.
String at(int minute) => DateTime.utc(2026, 11, 15, 10, minute).toIso8601String();

Map<String, Object?> messageJson(int id, {String from = 'support', String? body}) => {
  'id': id,
  'from': from,
  'body': body ?? 'message $id',
  'createdAt': at(id),
  'attachments': <Object>[],
};

Map<String, Object?> ticketJson({
  String status = 'open',
  int updated = 2,
  List<Map<String, Object?>>? messages,
  int? orderId,
  int? seenByYou,
  int? seenBySupport,
}) => {
  'number': 'T-1042',
  'subject': 'A question',
  'category': 'other',
  'status': status,
  'orderId': orderId,
  'createdAt': at(0),
  'updatedAt': at(updated),
  'resolvedAt': status == 'resolved' ? at(updated) : null,
  'messages': messages ?? [messageJson(1, from: 'you'), messageJson(2)],
  'seenByYou': seenByYou,
  'seenBySupport': seenBySupport,
};

/// A new message of the ticket, as a stream says it; a portal ticket has an [ticketId].
String messageFrame(Map<String, Object?> message, {int? ticketId, String number = 'T-1042'}) =>
    frame('ticket.message.created', {'ticketId': ticketId, 'number': number, 'message': message});

String updatedFrame(String status, int updated, {int? ticketId, String number = 'T-1042', bool hasUnread = false}) =>
    frame('ticket.updated', {
      'ticketId': ticketId,
      'number': number,
      'status': status,
      'updatedAt': at(updated),
      'resolvedAt': status == 'resolved' ? at(updated) : null,
      'hasUnread': hasUnread,
    });

String readFrame(String by, int upTo, {int? ticketId, String number = 'T-1042'}) =>
    frame('ticket.read', {'ticketId': ticketId, 'number': number, 'by': by, 'upToMessageId': upTo, 'at': at(upTo)});

Map<String, Object?> storedFile(int id) => {
  'id': id,
  'filename': 'scan.pdf',
  'size': 100,
  'mime': 'application/pdf',
  'sha256': 'x',
  'createdAt': at(0),
};

UploadFile pdf([String name = 'scan.pdf', int size = 100]) =>
    UploadFile(name: name, mimeType: 'application/pdf', bytes: Uint8List(size));

/// The guest tickets of a device whose secure store cannot be written.
final unwritableGuestTickets = guestTicketsProvider.overrideWithValue(
  AccessTokens(_UnwritableStore(), 'guest.tickets', () => DateTime.utc(2026, 11, 15)),
);

final class _UnwritableStore implements SecureStore {
  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async => throw PlatformException(code: 'keystore');

  @override
  Future<void> delete(String key) async => throw PlatformException(code: 'keystore');

  @override
  Future<void> clear() async => throw PlatformException(code: 'keystore');
}

/// A repository whose answers the test gives itself, so that one can arrive in exactly the turn it chooses. It serves one
/// open conversation: reading, sending and a stream that says nothing.
final class HeldAnswers implements SupportRepository {
  final reading = Completer<Ticket>();
  final sending = Completer<TicketMessage>();

  @override
  Future<Ticket> read(TicketAccess access, {RequestCancellation? cancellation}) => reading.future;

  @override
  Future<TicketMessage> send(TicketAccess access, {required String body, required List<int> fileIds}) => sending.future;

  @override
  Stream<ServerEvent> stream(String token, {String? cursor, RequestCancellation? cancellation}) =>
      Stream.fromFuture(Completer<ServerEvent>().future);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The ticket routes of one ticket, as the API serves them. [ticket] is what a read answers now.
final class SupportServer {
  SupportServer(this.app) {
    for (final path in ['/store/v1/tickets/{token}/stream', '/store/v1/me/stream', '/client/stream']) {
      app.api.on('GET', path, (request) {
        final refused = onStream?.call(request);
        if (refused != null) return refused;
        final body = StreamController<String>();
        streams.add(body);
        return FakeReply.stream(body.stream);
      });
    }
    app.api
      ..on('GET', '/store/v1/tickets/{token}', _read)
      ..on('GET', '/client/tickets/{id}', _read);
  }

  final TestApp app;
  Map<String, Object?> ticket = ticketJson();

  /// Answers a read instead of [ticket] while it returns something.
  FutureOr<FakeReply>? Function(SentRequest request)? onRead;

  /// Refuses the stream while it returns something.
  FakeReply? Function(SentRequest request)? onStream;

  /// The streams that were opened, oldest first.
  final List<StreamController<String>> streams = [];

  FutureOr<FakeReply> _read(SentRequest request) =>
      onRead?.call(request) ??
      FakeReply(200, request.path.startsWith('/client') ? {...ticket, 'id': 7, 'seenBySupportAt': null} : ticket);

  void send(String frames) => streams.last.add(frames);

  int get reads =>
      app.api.sent('GET', '/store/v1/tickets/{token}').length + app.api.sent('GET', '/client/tickets/{id}').length;
}
