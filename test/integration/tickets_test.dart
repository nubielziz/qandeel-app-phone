import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/orders/application/order_form_controller.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/support/application/conversation_controller.dart';
import 'package:imei_hub/features/support/application/new_ticket_controllers.dart';
import 'package:imei_hub/features/support/application/support_providers.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_chat.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';

import 'support/local_backend.dart';
import 'support/real_app.dart';

const _imei = '490154203237518';
const _fiveMiB = 5 * 1024 * 1024;

/// A file that starts like a PDF; [text] makes two of them differ.
UploadFile _pdf(String name, {String text = '', int? size}) {
  final start = utf8.encode('%PDF-1.4\n%$text\n%%EOF\n');
  final bytes = Uint8List(size ?? start.length)..setAll(0, start);
  return UploadFile(name: name, mimeType: 'application/pdf', bytes: bytes);
}

/// `LocalBackend.newAccount` from an address of its own: its password step counts against the one address of this machine,
/// which every test run at the same time shares, and is soon refused.
Future<TestAccount> _newAccount({bool isMerchant = false}) async {
  final backend = LocalBackend.instance;
  final email = LocalBackend.freshEmail(isMerchant ? 'merchant' : 'retail');
  final id = await backend.staff('createAccount', [
    {'email': email, 'rank': isMerchant ? 'merchant' : 'retail'},
  ]);
  final link = await backend.mailedLink(email, path: '/set-password');
  const password = 'Integration-Test-4821';
  final address = [10, for (var i = 0; i < 3; i++) 1 + Random().nextInt(253)].join('.');
  await Dio(BaseOptions(headers: {'Origin': backend.environment.shopOrigin, 'x-forwarded-for': address})).postUri<void>(
    backend.environment.apiBaseUrl.resolve('/client/auth/password/reset'),
    data: {'token': Uri.parse(link).queryParameters['token'], 'password': password},
  );
  return (id: id! as int, email: email, password: password, isMerchant: isMerchant);
}

/// Waits until the open conversation passes [test].
Future<TicketChat> _chatWhen(RealApp app, TicketAccess access, [bool Function(TicketChat chat)? test]) async {
  final state = await app.waitFor(
    conversationProvider(access),
    (state) => switch (state) {
      ConversationReady(:final chat) => test == null || test(chat),
      _ => false,
    },
  );
  return (state as ConversationReady).chat;
}

TicketChat _chat(RealApp app, TicketAccess access) =>
    (app.container.read(conversationProvider(access)) as ConversationReady).chat;

/// Picks [files] for the reply and waits until every upload has ended well.
Future<void> _attach(RealApp app, TicketAccess access, List<UploadFile> files) async {
  app.container.read(conversationProvider(access).notifier).pick(files);
  final chat = await _chatWhen(app, access, (chat) => !chat.attachments.isUploading);
  expect(chat.attachments.chips.map((chip) => chip.status), everyElement(isA<AttachmentDone>()));
}

Future<bool> _send(RealApp app, TicketAccess access, String text) {
  final conversation = app.container.read(conversationProvider(access).notifier)..write(text);
  return conversation.send();
}

Future<Uint8List> _download(RealApp app, TicketAccess access, TicketAttachment file) async {
  final provider = ticketFileProvider((access: access, file: file));
  app.watch(provider);
  final downloaded = await app.container.read(provider.notifier).download();
  expect(app.container.read(provider).failure, isNull);
  expect(downloaded!.name, file.name);
  return downloaded.bytes;
}

/// The messages as the server has them now.
Future<List<TicketMessage>> _onServer(RealApp app, TicketAccess access) async =>
    (await app.container.read(supportRepositoryProvider).read(access)).messages;

/// Sends the form of an account's new ticket and gives where the new ticket is read.
Future<AppDestination> _openTicket(RealApp app, AccountTicketForm form) async {
  app.watch(newTicketProvider);
  final sent = await app.container.read(newTicketProvider.notifier).send(form);
  expect(app.container.read(newTicketProvider).failure, isNull);
  return sent!.page!;
}

/// An order of the signed-in customer, paid from its balance. The app has no checkout yet, so its API client sends the
/// calls of the website.
Future<({int id, String token})> _retailOrder(RealApp app, TestAccount account) async {
  await LocalBackend.instance.staff('creditAccount', [account.id, '100']);
  final detail = (await app.loaded(
    servicePageProvider((slug: 'blacklist-status-gsma', buyerCountry: null, region: null)),
  ))!;
  final api = app.container.read(apiClientProvider);
  final checkout = await api.write(
    WriteMethod.post,
    '/store/v1/checkout-sessions',
    decode: (json) => (json! as Map<String, dynamic>)['token'] as String,
    body: {
      'serviceId': detail.service.id,
      'email': account.email,
      'country': 'DE',
      'inputs': {
        for (final field in detail.fields)
          if (field.type == OrderFieldType.imei) field.key: _imei,
      },
    },
    options: const WriteOptions(humanToken: LocalBackend.humanToken, endsSession: false),
  );
  await api.run(
    WriteMethod.post,
    '/store/v1/checkout-sessions/$checkout/consents',
    body: {
      'consents': [
        for (final purpose in ['terms', 'privacy', 'withdrawal_waiver']) {'purpose': purpose, 'granted': true},
      ],
    },
    options: const WriteOptions(endsSession: false),
  );
  return api.write(
    WriteMethod.post,
    '/store/v1/checkout-sessions/$checkout/balance-payment',
    decode: (json) {
      final order = (json! as Map<String, dynamic>)['order'] as Map<String, dynamic>;
      return (id: order['id'] as int, token: order['trackingToken'] as String);
    },
    options: WriteOptions(idempotencyKey: 'tickets-test-${account.id}', endsSession: false),
  );
}

/// The ticket link in the mail to [email]. Its token is not known before, so `mailedLink` cannot name its path.
Future<String> _mailedTicketLink(String email) async {
  final mail = Dio(BaseOptions(baseUrl: 'http://localhost:8025'));
  final origin = RegExp.escape(LocalBackend.instance.environment.shopOrigin);
  final link = RegExp('$origin(?:/en)?/support/tickets/[A-Za-z0-9_-]+');
  for (var i = 0; i < 100; i++) {
    final found = await mail.get<Map<String, dynamic>>('/api/v1/search', queryParameters: {'query': 'to:"$email"'});
    for (final message in (found.data!['messages'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      final full = await mail.get<Map<String, dynamic>>('/api/v1/message/${message['ID']}');
      final match = link.firstMatch('${full.data!['Text']}\n${full.data!['HTML']}');
      if (match != null) return match[0]!;
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  throw StateError('No mail with a ticket link to $email');
}

void main() {
  late final backend = LocalBackend.instance;

  group('against the local backend', skip: LocalBackend.skip, () {
    test('a merchant opens a ticket about an order with a file and talks in it', () async {
      final account = await _newAccount(isMerchant: true);
      final app = RealApp();
      await app.signIn(account);

      await backend.staff('creditAccount', [account.id, '100']);
      final serviceId = (await backend.staff('serviceIdByCode', ['SRV-Z3X-10']))! as int;
      await backend.staff('ensureStock', [serviceId, 5]);
      final form = orderFormProvider(serviceId);
      app.watch(form);
      await app.waitFor(form, (state) => state is OrderFormOpen);
      final order = app.container.read(form.notifier);
      for (final field in (app.container.read(form) as OrderFormOpen).draft.detail.fields) {
        order.setField(field.key, 'ticket-test');
      }
      expect(order.proceed(), isNull);
      await order.place();
      final orderId = (app.container.read(form) as OrderFormOpen).placedOrderId!;

      app.watch(ticketListProvider);
      expect((await app.waitFor(ticketListProvider, (list) => list.value != null)).requireValue.items, isEmpty);

      final attached = _pdf('invoice.pdf', text: 'first');
      app.watch(newTicketFilesProvider);
      app.container.read(newTicketFilesProvider.notifier).pick([attached]);
      final picked = await app.waitFor(newTicketFilesProvider, (files) => !files.isUploading);
      expect(picked.fileIds, hasLength(1));

      final page = await _openTicket(
        app,
        AccountTicketForm(
          subject: 'Question about my order',
          message: 'The result of this order looks wrong.',
          category: TicketCategory.failedUnlock,
          orderId: orderId,
          orderChoices: {orderId},
        ),
      );
      final access = TicketById((page as TicketDestination).id);
      expect(app.container.read(newTicketFilesProvider).chips, isEmpty);

      final row = (await app.waitFor(
        ticketListProvider,
        (list) => list.value?.items.isNotEmpty ?? false,
      )).requireValue.items.single;
      expect(
        (row.access, row.subject, row.category, row.status, row.orderId, row.hasUnread),
        (access, 'Question about my order', TicketCategory.failedUnlock, TicketStatus.newTicket, orderId, false),
      );

      app.watch(conversationProvider(access));
      final opened = await _chatWhen(app, access);
      expect(opened.ticket.number, row.number);
      expect(opened.order, (reference: '#$orderId', page: AppDestination.order('$orderId')));
      final first = opened.conversation.messages.single;
      expect((first.from, first.body), (MessageSender.you, 'The result of this order looks wrong.'));
      expect(await _download(app, access, first.attachments.single), attached.bytes);

      expect(await _send(app, access, '  Here is more detail.  '), isTrue);
      expect(_chat(app, access).reply.draft, isEmpty);

      final second = _pdf('screenshot.pdf', text: 'second');
      await _attach(app, access, [second]);
      expect(await _send(app, access, ''), isTrue);
      final sent = _chat(app, access);
      expect(sent.sendFailure, isNull);
      expect(sent.attachments.chips, isEmpty);
      expect(sent.conversation.receipt, (messageId: sent.conversation.messages.last.id, seen: false));

      final stored = await _onServer(app, access);
      expect(stored.map((message) => message.body), [
        'The result of this order looks wrong.',
        'Here is more detail.',
        '',
      ]);
      expect(sent.conversation.messages, stored);
      final file = stored.last.attachments.single;
      expect((file.name, file.mimeType, file.size), ('screenshot.pdf', 'application/pdf', second.size));
      expect(await _download(app, access, file), second.bytes);
    });

    test('a customer opens a ticket about an order, and a visitor another with the link of that order', () async {
      final account = await _newAccount();
      final app = RealApp();
      await app.signIn(account);
      final order = await _retailOrder(app, account);

      final attached = _pdf('receipt.pdf', text: 'mine');
      app
        ..watch(ticketListProvider)
        ..watch(newTicketFilesProvider);
      app.container.read(newTicketFilesProvider.notifier).pick([attached]);
      await app.waitFor(newTicketFilesProvider, (files) => files.fileIds.length == 1);
      final page = await _openTicket(
        app,
        AccountTicketForm(
          subject: 'Signed in question',
          message: 'Opened from my account.',
          category: TicketCategory.delay,
          orderId: order.id,
          orderChoices: {order.id},
        ),
      );
      final own = TicketByToken((page as GuestTicketDestination).token);
      final row = (await app.waitFor(
        ticketListProvider,
        (list) => list.value?.items.isNotEmpty ?? false,
      )).requireValue.items.single;
      expect((row.access, row.orderId), (own, order.id));

      app.watch(conversationProvider(own));
      final opened = await _chatWhen(app, own);
      expect(opened.order, (reference: 'SF-${order.id}', page: null));
      expect(await _download(app, own, opened.conversation.messages.single.attachments.single), attached.bytes);
      expect(await _send(app, own, 'Any news?'), isTrue);
      expect((await _onServer(app, own)).map((message) => message.body), ['Opened from my account.', 'Any news?']);

      final visitor = RealApp();
      visitor
        ..watch(guestTicketProvider)
        ..watch(guestTicketListProvider);
      final sent = await visitor.container
          .read(guestTicketProvider.notifier)
          .send(
            GuestTicketForm(
              subject: 'Question without signing in',
              message: 'I only have the link of my order.',
              order: '${backend.environment.shopOrigin}/en/account/orders/${order.token}',
            ),
          );
      expect(visitor.container.read(guestTicketProvider).failure, isNull);
      final token = (sent!.page! as GuestTicketDestination).token;
      final remembered = (await visitor.waitFor(
        guestTicketListProvider,
        (list) => list.value?.isNotEmpty ?? false,
      )).requireValue.single;
      expect((remembered.token, remembered.label), (token, sent.number));

      final access = TicketByToken(remembered.token);
      visitor.watch(conversationProvider(access));
      final chat = await _chatWhen(visitor, access);
      expect(chat.ticket.number, sent.number);
      expect(chat.conversation.messages.single.body, 'I only have the link of my order.');
      expect(chat.newTicket, const AppDestination.support());

      final file = _pdf('proof.pdf', text: 'visitor');
      await _attach(visitor, access, [file]);
      expect(await _send(visitor, access, 'With my proof.'), isTrue);
      final reply = (await _onServer(visitor, access)).last;
      expect(reply.body, 'With my proof.');
      expect(await _download(visitor, access, reply.attachments.single), file.bytes);

      // The receipt of the visitor's ticket goes to the account of the order, and its link is the way in elsewhere.
      final link = await backend.mailedLink(account.email, path: '/support/tickets/$token');
      final other = RealApp();
      final destination = other.container.read(appLinksProvider).fromPath(link)! as GuestTicketDestination;
      final there = TicketByToken(destination.token);
      other.watch(conversationProvider(there));
      expect((await _chatWhen(other, there)).conversation.messages.map((message) => message.id), [
        for (final message in _chat(visitor, access).conversation.messages) message.id,
      ]);
    });

    test('a visitor without an order gets the ticket by mail and opens it from there', () async {
      final email = LocalBackend.freshEmail('visitor');
      final app = RealApp();
      app
        ..watch(guestTicketProvider)
        ..watch(guestTicketListProvider);
      final sent = await app.container
          .read(guestTicketProvider.notifier)
          .send(GuestTicketForm(email: ' $email ', subject: 'Before I buy', message: 'Which service do I need?'));
      expect(app.container.read(guestTicketProvider).failure, isNull);
      expect((sent!.page, sent.email), (null, email));
      expect(await app.container.read(guestTicketsProvider).all(), isEmpty);

      final link = await _mailedTicketLink(email);
      final other = RealApp();
      final destination = other.container.read(appLinksProvider).fromPath(link)! as GuestTicketDestination;
      final access = TicketByToken(destination.token);
      other.watch(conversationProvider(access));
      final chat = await _chatWhen(other, access);
      expect((chat.ticket.number, chat.ticket.subject, chat.order), (sent.number, 'Before I buy', null));
      expect(await _send(other, access, 'I found it by mail.'), isTrue);
      expect((await _onServer(other, access)).map((message) => message.body), [
        'Which service do I need?',
        'I found it by mail.',
      ]);

      const unknown = TicketByToken('this-token-does-not-exist-1234');
      other.watch(conversationProvider(unknown));
      expect(
        await other.waitFor(conversationProvider(unknown), (state) => state is! ConversationLoading),
        isA<ConversationEnded>(),
      );
    });

    for (final isMerchant in [false, true]) {
      test('${isMerchant ? 'a merchant' : 'a customer'} talks on two devices and both stay up to date', () async {
        final account = await _newAccount(isMerchant: isMerchant);
        final phone = RealApp();
        final tablet = RealApp();
        for (final app in [phone, tablet]) {
          await app.signIn(account);
          app.watch(ticketListProvider);
          await app.waitFor(ticketListProvider, (list) => list.value != null);
        }

        final page = await _openTicket(
          phone,
          const AccountTicketForm(subject: 'Two devices', message: 'Started on the phone.'),
        );
        final access = switch (page) {
          GuestTicketDestination(:final token) => TicketByToken(token),
          TicketDestination(:final id) => TicketById(id),
          _ => throw StateError('No ticket page: $page'),
        };
        // The list of the tablet hears of it by itself.
        await tablet.waitFor(ticketListProvider, (list) => list.value?.items.isNotEmpty ?? false);

        for (final app in [phone, tablet]) {
          app.watch(conversationProvider(access));
          await _chatWhen(app, access, (chat) => chat.link == LinkStatus.live);
        }

        // Faster than the 30 seconds of the poll: what arrives below came over the live stream.
        expect(await _send(phone, access, 'One from the phone.'), isTrue);
        await _chatWhen(tablet, access, (chat) => chat.conversation.messages.length == 2);
        expect(await _send(tablet, access, 'Two from the tablet.'), isTrue);
        await _chatWhen(phone, access, (chat) => chat.conversation.messages.length == 3);
        final file = _pdf('photo.pdf', text: 'live');
        await _attach(phone, access, [file]);
        expect(await _send(phone, access, 'Three with a file.'), isTrue);
        final there = await _chatWhen(tablet, access, (chat) => chat.conversation.messages.length == 4);
        expect(await _download(tablet, access, there.conversation.messages.last.attachments.single), file.bytes);

        final stored = await _onServer(phone, access);
        expect(stored.map((message) => message.body), [
          'Started on the phone.',
          'One from the phone.',
          'Two from the tablet.',
          'Three with a file.',
        ]);
        for (final app in [phone, tablet]) {
          final conversation = _chat(app, access).conversation;
          expect(conversation.messages, stored);
          expect(conversation.receipt, (messageId: stored.last.id, seen: false));
        }
      });
    }

    test('a customer loses an answer and picks files that cannot be sent', () async {
      final account = await _newAccount();
      final app = RealApp();
      await app.signIn(account);
      final page = await _openTicket(app, const AccountTicketForm(subject: 'Bad line', message: 'First.'));
      final access = TicketByToken((page as GuestTicketDestination).token);
      app.watch(conversationProvider(access));
      await _chatWhen(app, access);

      app.network.loseNextAnswer('POST', '/messages');
      expect(await _send(app, access, 'Did this arrive?'), isFalse);
      final lost = _chat(app, access);
      expect(lost.sendFailure, isA<NetworkFailure>());
      expect((lost.sending, lost.reply.draft), (false, 'Did this arrive?'));
      expect(lost.conversation.messages.map((message) => message.body), ['First.', 'Did this arrive?']);
      expect(await _onServer(app, access), lost.conversation.messages);

      // The API takes no key for a message: that the person sees it is all that protects, a second press writes it again.
      expect(await app.container.read(conversationProvider(access).notifier).send(), isTrue);
      expect((await _onServer(app, access)).map((message) => message.body), [
        'First.',
        'Did this arrive?',
        'Did this arrive?',
      ]);
      expect(_chat(app, access).conversation.messages, hasLength(3));

      // Judged in the app: refused at once, while the good file beside them is only now on its way.
      final conversation = app.container.read(conversationProvider(access).notifier)
        ..pick([
          UploadFile(name: 'run.exe', mimeType: 'application/x-msdownload', bytes: utf8.encode('MZ')),
          _pdf('huge.pdf', size: _fiveMiB + 1),
          _pdf('fine.pdf'),
        ]);
      final chips = _chat(app, access).attachments.chips;
      expect(chips.map((chip) => chip.status), [
        const AttachmentStatus.refused(FieldIssue('type')),
        const AttachmentStatus.refused(FieldIssue('too_large')),
        const AttachmentStatus.uploading(),
      ]);
      for (final chip in chips) {
        conversation.removeFile(chip.key);
      }

      // The server judges the content: what only calls itself a PDF is refused, and exactly 5 MiB is taken.
      final largest = _pdf('largest.pdf', size: _fiveMiB);
      conversation.pick([
        UploadFile(name: 'fake.pdf', mimeType: 'application/pdf', bytes: utf8.encode('MZ not a PDF')),
        largest,
      ]);
      final judged = (await _chatWhen(app, access, (chat) => !chat.attachments.isUploading)).attachments.chips;
      expect(judged.first.status, const AttachmentStatus.refused(FieldIssue('type')));
      expect(judged.last.status, isA<AttachmentDone>());
      expect(await _send(app, access, 'The largest file.'), isTrue);
      final file = (await _onServer(app, access)).last.attachments.single;
      expect(file.size, _fiveMiB);
      expect(await _download(app, access, file), largest.bytes);
    });
  });
}
