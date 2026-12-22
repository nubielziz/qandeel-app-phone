import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/support/application/support_providers.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/presentation/ticket_reply.dart';

import '../support/local_backend.dart';
import '../support/purchase.dart';
import '../support/real_app.dart';
import '../support/real_phone.dart';

final LocalBackend _shop = LocalBackend.instance;

final String _noNetwork = failureText(const NetworkFailure());

/// The bar of an open ticket.
final RegExp _ticket = RegExp(r'^Ticket T-\d+$');

/// Long enough for an answer that is lost and for what is read again after it.
const _afterLostAnswer = 1500;

Finder _box(String label) => find.descendant(
  of: find.byWidgetPredicate((widget) => widget is AppField && widget.label == label),
  matching: find.byType(EditableText),
);

final Finder _reply = find.descendant(of: find.byType(TicketReplyBar), matching: find.byType(EditableText));

/// The button at the end of the reply box, while it does not send.
final Finder _send = find.byWidgetPredicate((widget) => widget is Pressable && widget.label == 'Send reply');

String _written(RealPhone phone) => phone.tester.widget<EditableText>(_reply).controller.text;

/// The tickets of [account] as the API lists them for [app].
Future<List<TicketRow>> _ticketsOf(RealApp app, TestAccount account) async {
  final family = account.isMerchant ? AccountFamily.client : AccountFamily.store;
  return (await app.container.read(supportRepositoryProvider).list(family, start: 0, limit: 10)).items;
}

/// The only ticket of [account] as the API gives it to [app].
Future<Ticket> _ticketOf(RealApp app, TestAccount account) async =>
    app.container.read(supportRepositoryProvider).read((await _ticketsOf(app, account)).single.access);

Future<List<String>> _bodiesOf(RealApp app, TestAccount account) async => [
  for (final message in (await _ticketOf(app, account)).messages) message.body,
];

/// Signs a new account in and writes 'Hello' in the form for a new ticket.
Future<TestAccount> _writeTicket(RealPhone phone, {bool isMerchant = false}) async {
  final account = await _shop.newAccount(isMerchant: isMerchant);
  await phone.signIn(account);
  await phone.sees('Home');
  await phone.follow(const AppDestination.newTicket());
  await phone.type(_box('Subject'), 'A question');
  await phone.type(_box('How can we help?'), 'Hello');
  return account;
}

Future<TestAccount> _openTicket(RealPhone phone, {bool isMerchant = false}) async {
  final account = await _writeTicket(phone, isMerchant: isMerchant);
  await phone.tap('Open ticket');
  await phone.sees(_ticket);
  return account;
}

void main() {
  usePhones();

  phoneTest('a customer asks about an order from its page, with a file', (phone) async {
    final account = await _shop.newAccount();
    await _shop.credit(account, '50');
    await phone.signIn(account);
    await phone.sees('Home');
    final order = await buyFromBalance(phone.app);
    await phone.follow(AppDestination.order(order.trackingToken!));
    await phone.tap(RegExp('Contact.support'));
    await phone.tap('Order delay');
    await phone.sees(RegExp('^SF-${order.id} '));
    phone.files.files = [
      UploadFile(
        name: 'invoice.pdf',
        mimeType: 'application/pdf',
        bytes: Uint8List.fromList(utf8.encode('%PDF-1.4\n%%EOF\n')),
      ),
    ];
    await phone.tap('Add a file');
    await phone.tap('Choose a file');
    await phone.type(_box('Subject'), 'Where is my order?');
    await phone.type(_box('How can we help?'), 'أين طلبي؟ 🙂');
    await phone.tap('Open ticket');
    await phone.sees(_ticket);
    await phone.sees('أين طلبي؟ 🙂');
    await phone.sees('invoice.pdf');

    final ticket = await _ticketOf(phone.app, account);
    expect((ticket.subject, ticket.category, ticket.orderId), ('Where is my order?', TicketCategory.delay, order.id));
    expect(ticket.messages.single.body, 'أين طلبي؟ 🙂');
    expect(ticket.messages.single.attachments.single.name, 'invoice.pdf');
  });

  phoneTest('an impatient finger and a try without a network send nothing twice', (phone) async {
    final account = await _writeTicket(phone, isMerchant: true);
    phone.app.network.delay = const Duration(milliseconds: 600);
    await phone.tapTwice('Open ticket');
    await phone.sees(_ticket);
    await phone.type(_reply, 'Are you there?');
    phone.app.network.offline = true;
    await phone.tap(_send);
    await phone.sees(_noNetwork);
    expect(_written(phone), 'Are you there?');
    phone.app.network.offline = false;
    await phone.tapTwice(_send);
    await phone.seesNoMore(_noNetwork);
    await phone.sees(_send);
    expect(_written(phone), isEmpty);
    phone.app.network.delay = Duration.zero;
    expect(await _bodiesOf(phone.app, account), ['Hello', 'Are you there?']);
  });

  phoneTest('what is added while a message is on its way stays, without the message', (phone) async {
    await _openTicket(phone);
    phone.app.network.delay = const Duration(milliseconds: 1500);
    await phone.type(_reply, 'My first question');
    await phone.tap(_send);
    await phone.type(_reply, 'My first question and a second one');
    await phone.sees(_send);
    expect(_written(phone).trim(), 'and a second one');
  });

  phoneTest('a message whose answer is lost is not written twice', (phone) async {
    final account = await _openTicket(phone);
    phone.app.network.loseNextAnswer('POST', '/messages');
    await phone.type(_reply, 'Did this arrive?');
    await phone.tap(_send);
    await phone.look(_afterLostAnswer);
    // Whoever still sees the text in the box sends it again.
    if (_written(phone).isNotEmpty) await phone.tap(_send);
    await phone.look(_afterLostAnswer);
    expect(await _bodiesOf(phone.app, account), ['Hello', 'Did this arrive?']);
  });

  phoneTest('a ticket whose answer is lost is not opened twice', (phone) async {
    final account = await _writeTicket(phone, isMerchant: true);
    phone.app.network.loseNextAnswer('POST', '/tickets');
    await phone.tap('Open ticket');
    await phone.look(_afterLostAnswer);
    // Whoever still sees the form sends it again.
    if (find.text('Open ticket').hitTestable().evaluate().isNotEmpty) await phone.tap('Open ticket');
    await phone.sees(_ticket);
    expect(await _ticketsOf(phone.app, account), hasLength(1));
  });

  phoneTest('a visitor asks about an order by its link and finds the ticket at the next start', (phone) async {
    final account = await _shop.newAccount();
    await _shop.credit(account, '50');
    final buyer = RealApp();
    await buyer.signIn(account);
    final order = await buyFromBalance(buyer);
    final orders = '${_shop.environment.shopOrigin}/en/account/orders';
    await phone.follow(const AppDestination.home());
    await phone.follow(const AppDestination.support());
    await phone.tap('Order delay');
    await phone.type(_box('Email'), LocalBackend.freshEmail('visitor'));
    await phone.type(_box('Subject'), 'Where is my order?');
    await phone.type(_box('How can we help?'), 'I have the link of my order');
    await phone.type(_box('Order link or tracking code'), '$orders/NoOrderHasThisToken1234');
    await phone.tap('Send ticket');
    await phone.sees('We could not find an order for this link. Check it or leave it empty.');
    await phone.type(_box('Order link or tracking code'), '$orders/${order.trackingToken}');
    await phone.tap('Send ticket');
    await phone.sees(_ticket);

    await phone.open();
    await phone.app.settled();
    await phone.follow(const AppDestination.home());
    await phone.follow(const AppDestination.support());
    await phone.tap(_ticket);
    await phone.sees('I have the link of my order');
    expect((await _ticketOf(buyer, account)).orderId, order.id);
  });

  phoneTest('a message from another phone comes up while somebody writes', (phone) async {
    final account = await _openTicket(phone, isMerchant: true);
    final other = RealApp();
    await other.signIn(account);
    final ticket = (await _ticketsOf(other, account)).single.access;
    await phone.type(_reply, 'Half a sentence');
    await other.container.read(supportRepositoryProvider).send(ticket, body: 'From my other phone', fileIds: const []);
    await phone.sees('From my other phone');
    expect(_written(phone), 'Half a sentence');
  });

  phoneTest('the way back from a ticket that is gone does not lead to it again', (phone) async {
    await phone.signIn(await _shop.newAccount(isMerchant: true));
    await phone.sees('Home');
    await phone.follow(const AppDestination.tickets());
    await phone.sees('What happened?');
    await phone.follow(const AppDestination.ticket(999999999));
    await phone.tap('Back to support');
    await phone.sees('What happened?');
    await phone.back();
    expect(phone.words, isNot(contains('We could not find this ticket')));
  });
}
