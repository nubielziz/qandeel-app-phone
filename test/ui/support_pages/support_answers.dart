import 'dart:async';
import 'dart:typed_data';

import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';

/// A token no screen may show.
const secretToken = 'Zk3b0jY8mQe1xVn7hT2cLw';

Map<String, Object?> exampleOf(String method, String path) {
  final example = contractRoute(method, path).example;
  return Map.of((example is List ? example.first : example) as Map<String, dynamic>);
}

String ticketsOf(AccountFamily family) => family == AccountFamily.client ? '/client/tickets' : '/store/v1/me/tickets';

/// A ticket of the merchant's list.
Map<String, Object?> ticketRow(
  int number,
  String subject, {
  String status = 'open',
  String? from = 'support',
  bool unread = false,
  String at = '2026-11-09T09:15:00.000Z',
}) => {
  ...exampleOf('GET', '/client/tickets'),
  'id': number,
  'number': 'T-$number',
  'subject': subject,
  'status': status,
  'lastMessageFrom': from,
  'lastMessageAt': from == null ? null : at,
  'updatedAt': at,
  'hasUnread': unread,
};

final List<Map<String, Object?>> boardTickets = [
  ticketRow(1318, 'Payment not in wallet', unread: true),
  ticketRow(1305, 'iPhone 12 unlock, order #1021', status: 'pending', from: 'you', at: '2026-11-08T18:20:00.000Z'),
  ticketRow(1291, 'Refund for order #0977', status: 'resolved', at: '2026-10-20T11:48:00.000Z'),
  ticketRow(1290, 'Prices for 200 codes a month', status: 'new', from: null, at: '2025-02-03T08:00:00.000Z'),
];

extension SupportAnswers on LiveScreen {
  /// What the pages around Support always ask for.
  void answerShop({bool contacts = true}) {
    final shop = exampleOf('GET', '/store/v1/config');
    api.reply('GET', '/store/v1/config', {
      ...shop,
      if (!contacts) 'contact': {'telegram': null, 'email': null, 'phone': null, 'facebook': null},
    });
    for (final stream in ['/client/stream', '/store/v1/me/stream']) {
      api.on('GET', stream, (_) => FakeReply.stream(StreamController<String>().stream));
    }
  }

  void answerTickets(List<Map<String, Object?>> rows, {AccountFamily family = AccountFamily.client, int? total}) =>
      api.reply('GET', ticketsOf(family), rows, headers: {'x-total-count': '${total ?? rows.length}'});

  void answerOrders() {
    api.example('GET', '/client/orders');
    api.example('GET', '/store/v1/me/orders');
  }

  Future<void> signOut() async {
    api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    await tester.runAsync(container.read(sessionControllerProvider.notifier).signOut);
    await pass();
  }

  /// Nobody is signed in, and this phone knows [tickets] and [orders] by their names.
  Future<void> visit({
    Map<String, String> tickets = const {},
    Map<String, String> orders = const {},
    bool contacts = true,
  }) async {
    answerShop(contacts: contacts);
    container.read(sessionControllerProvider);
    await tester.pump();
    await tester.runAsync(() async {
      await container.read(sessionControllerProvider.notifier).restore();
      for (final MapEntry(key: token, value: label) in tickets.entries) {
        await container.read(guestTicketsProvider).remember(token, label: label);
      }
      for (final MapEntry(key: token, value: label) in orders.entries) {
        await container.read(guestOrdersProvider).remember(token, label: label);
      }
    });
  }
}

/// A picture the shop takes.
UploadFile picture(String name, {int size = 48 * 1024}) =>
    UploadFile(name: name, mimeType: 'image/png', bytes: Uint8List(size));
