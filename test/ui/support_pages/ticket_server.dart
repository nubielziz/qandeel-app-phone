import 'package:flutter/services.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/support/presentation/ticket_page.dart';

import '../../support/fake_api.dart';
import '../../unit/features/orders/orders_fixtures.dart';
import '../../unit/features/support/support_server.dart';
import '../support/live.dart';

/// The id every ticket of a merchant has here: [SupportServer] says so.
const ticketId = 7;

String clock(String time, {int day = 9}) => '2026-11-${'$day'.padLeft(2, '0')}T$time:00.000Z';

Map<String, Object?> message(
  int id,
  String time,
  String body, {
  bool mine = false,
  int day = 9,
  List<Map<String, Object?>> files = const [],
}) => {
  'id': id,
  'from': mine ? 'you' : 'support',
  'body': body,
  'createdAt': clock(time, day: day),
  'attachments': files,
};

Map<String, Object?> attachment(int id, String name, String mime, int size) => {
  'id': id,
  'filename': name,
  'mime': mime,
  'size': size,
};

/// The conversation of the design.
final designMessages = [
  message(1, '07:31', 'The order was rejected but the phone is on the supported list. Can you check it?', mine: true),
  message(2, '07:45', 'Thank you. The supplier answered that the IMEI is not in their database yet.'),
  message(
    3,
    '07:52',
    r'We asked the supplier to check it again and we will write here as soon as they answer. Your $20.55 is already back in '
        'your wallet.',
  ),
  message(4, '08:10', 'Great, I will wait for your reply.', mine: true),
];

/// Forty messages, one minute apart: far more than a phone shows.
final manyMessages = [
  for (var id = 1; id <= 40; id++) message(id, '08:${'$id'.padLeft(2, '0')}', 'Message number $id', mine: id.isOdd),
];

Map<String, Object?> ticket({
  List<Map<String, Object?>>? messages,
  String status = 'open',
  int? orderId,
  int? seenBySupport,
}) => {
  ...ticketJson(status: status, messages: messages ?? designMessages, orderId: orderId, seenBySupport: seenBySupport),
  'number': 'T-318',
  'subject': 'Order rejected, the phone is supported',
  'category': 'failed_unlock',
  'createdAt': clock('07:31'),
  'updatedAt': clock('08:10'),
  'resolvedAt': status == 'resolved' ? clock('16:20') : null,
};

final _designOrder = orderAnswer(
  id: 2478,
  status: 'rejected',
  changes: {
    'service': {
      'id': 42,
      'name': 'Samsung FRP Worldwide (VIP) - IMEI/SN Service / Android 11-14 / High Models',
      'type': 'imei',
    },
  },
);

/// The routes of one ticket and what a screen of it calls beside them.
SupportServer serveTicket(LiveScreen screen, [Map<String, Object?>? answer, ReplyWith? order]) {
  final server = SupportServer(screen.app)..ticket = answer ?? ticket();
  screen.api
    ..reply('POST', '/store/v1/tickets/{token}/read', null)
    ..reply('POST', '/client/tickets/{id}/read', null)
    ..on('GET', '/client/orders/{id}', order ?? (_) => FakeReply(200, _designOrder));
  return server;
}

/// Opens a visitor's ticket, connected.
Future<SupportServer> openGuest(LiveScreen screen, [Map<String, Object?>? answer]) async {
  final server = serveTicket(screen, answer);
  await screen.show(const TicketPage.guest(token));
  server.send(ready);
  await screen.pass();
  return server;
}

/// Opens a merchant's ticket, connected.
Future<SupportServer> openMerchant(LiveScreen screen, [Map<String, Object?>? answer]) async {
  final server = serveTicket(screen, answer);
  await screen.signIn(AccountFamily.client);
  await screen.show(const TicketPage.account(ticketId));
  server.send(ready);
  await screen.pass();
  return server;
}

/// The bytes of a real photo.
Future<Uint8List> pictureBytes() async {
  final data = await rootBundle.load('assets/images/welcome.jpg');
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

FakeReply fileReply(Uint8List bytes, String name, String mime) =>
    FakeReply(200, bytes, {'content-type': mime, 'content-disposition': 'attachment; filename="$name"'});
